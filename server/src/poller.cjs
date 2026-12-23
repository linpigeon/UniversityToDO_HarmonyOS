const { collectReminders, buildCourseLiveViewPush } = require('./reminders.cjs');

const SOURCES = ['ykt', 'chaoxing', 'pigai'];
const SENT_TTL_MS = 45 * 86400000;
const SENT_LIMIT = 5000;

function pruneSent(sent, now) {
  const entries = Object.entries(sent || {})
    .filter(([, time]) => typeof time === 'number' && Number.isFinite(time) && now - time <= SENT_TTL_MS)
    .sort((left, right) => right[1] - left[1])
    .slice(0, SENT_LIMIT);
  const result = {};
  for (const [key, time] of entries) result[key] = time;
  return result;
}

function uniqueItems(items) {
  const result = new Map();
  for (const item of items) {
    if (item && typeof item.id === 'string' && item.id && typeof item.title === 'string' && item.title && !result.has(item.id)) {
      result.set(item.id, item);
    }
  }
  return Array.from(result.values());
}

function safeErrorMessage(error) {
  const message = String(error && error.message ? error.message : error);
  if (/Request constructor|header value|invalid header/i.test(message)) {
    return '平台会话或响应包含不支持的字符，已阻止错误信息泄露';
  }
  return message.slice(0, 300);
}

function isSessionExpired(error) {
  return (error && error.code === 'SESSION_EXPIRED') || /登录态已失效/.test(String(error && error.message ? error.message : error));
}

function sourceLabel(source) {
  if (source === 'ykt') return '雨课堂';
  if (source === 'chaoxing') return '学习通';
  if (source === 'pigai') return '批改网';
  return '统一认证';
}

const INVALID_TOKEN_THROTTLED_MESSAGE = 'Push Token 已失效（80300007），等待客户端更新 Token';

function addPushError(pushErrors, message) {
  if (message && !pushErrors.includes(message)) {
    pushErrors.push(message);
  }
}

class Poller {
  constructor(store, platforms, pushClient, options = {}) {
    this.store = store;
    this.platforms = platforms;
    this.pushClient = pushClient;
    this.concurrency = Math.max(1, Number(options.concurrency) || 4);
    this.invalidTokenCooldownMs = Number.isFinite(options.invalidTokenCooldownMs)
      ? Math.max(0, options.invalidTokenCooldownMs)
      : 6 * 3600000;
    this.locks = new Set();
    this.timer = null;
    this.running = false;
    this.stopped = false;
    this.activeRun = null;
  }

  usesBatchedStore() {
    return typeof this.store.mutateDevice === 'function' && typeof this.store.flush === 'function';
  }

  async applyDeviceUpdate(id, updater) {
    if (this.usesBatchedStore()) {
      this.store.mutateDevice(id, updater);
      return;
    }
    await this.store.updateDevice(id, updater);
  }

  async flushDevice() {
    if (this.usesBatchedStore()) {
      await this.store.flush();
    }
  }

  isTokenThrottled(device, now = Date.now()) {
    return Boolean(device && device.tokenInvalidatedAt > 0 && now - device.tokenInvalidatedAt < this.invalidTokenCooldownMs);
  }

  async pollDevice(id) {
    if (this.locks.has(id)) return { skipped: true };
    const initial = this.store.getDevice(id);
    if (!initial) throw Object.assign(new Error('设备不存在'), { statusCode: 404 });
    this.locks.add(id);
    const pending = [];
    const pushErrors = [];
    try {
      for (const source of SOURCES) {
        const device = this.store.getDevice(id);
        if (!device) return { removed: true };
        const cookie = device.sessions[source];
        if (!cookie) {
          await this.applyDeviceUpdate(id, (current) => {
            if (current.sessions[source]) return;
            current.sources[source] = {
              ...current.sources[source],
              initialized: false,
              knownIds: [],
              itemCount: 0,
              lastError: '',
              sessionExpired: false,
              sessionExpiryNotifiedAt: 0
            };
          });
          continue;
        }
        try {
          const items = uniqueItems(await this.platforms.fetch(source, cookie, device));
          const latest = this.store.getDevice(id);
          if (!latest) return { removed: true };
          if (latest.sessions[source] !== cookie) continue;
          const previous = latest.sources[source];
          const fresh = previous.initialized ? items.filter((item) => !previous.knownIds.includes(item.id)) : [];
          const notifyNew = !(latest.reminders && latest.reminders.notifyOnNewHomework === false);
          let knownIds = items.map((item) => item.id);
          if (previous.initialized && notifyNew) {
            knownIds = items.filter((item) => previous.knownIds.includes(item.id)).map((item) => item.id);
          }
          await this.applyDeviceUpdate(id, (current) => {
            if (current.sessions[source] !== cookie) return;
            current.sources[source] = {
              ...current.sources[source],
              initialized: true,
              knownIds,
              lastAttemptAt: Date.now(),
              lastSuccessAt: Date.now(),
              lastError: '',
              itemCount: items.length,
              sessionExpired: false,
              sessionExpiryNotifiedAt: 0
            };
          });
          if (fresh.length > 0 && notifyNew) pending.push({ source, items: fresh });
        } catch (error) {
          await this.applyDeviceUpdate(id, (current) => {
            if (current.sessions[source] !== cookie) return;
            current.sources[source] = {
              ...current.sources[source],
              lastAttemptAt: Date.now(),
              lastError: safeErrorMessage(error),
              sessionExpired: isSessionExpired(error) || current.sources[source].sessionExpired
            };
          });
        }
      }
      if (pending.length > 0) {
        const currentForPush = this.store.getDevice(id);
        if (!currentForPush) return { removed: true };
        if (this.isTokenThrottled(currentForPush)) {
          addPushError(pushErrors, INVALID_TOKEN_THROTTLED_MESSAGE);
        } else {
          const items = pending.flatMap((entry) => entry.items);
          try {
            const delivery = await this.pushClient.sendNewHomework(currentForPush.pushToken, items);
            if (delivery.failedIds.length > 0) {
              addPushError(pushErrors, safeErrorMessage(delivery.error));
            }
            await this.applyDeviceUpdate(id, (current) => {
              for (const entry of pending) {
                const ids = entry.items.filter((item) => delivery.sentIds.includes(item.id)).map((item) => item.id);
                current.sources[entry.source].knownIds = Array.from(new Set(current.sources[entry.source].knownIds.concat(ids)));
              }
              if (delivery && delivery.invalidToken === true) {
                current.tokenInvalidatedAt = Date.now();
              }
            });
          } catch (error) {
            addPushError(pushErrors, safeErrorMessage(error));
            if (error && error.invalidToken === true) {
              await this.applyDeviceUpdate(id, (current) => {
                current.tokenInvalidatedAt = Date.now();
              });
            }
          }
        }
      }
      const utilityPending = await this.pollUtilities(id);
      if (utilityPending.length > 0) {
        const currentForUtility = this.store.getDevice(id);
        if (!currentForUtility) return { removed: true };
        if (this.isTokenThrottled(currentForUtility)) {
          addPushError(pushErrors, INVALID_TOKEN_THROTTLED_MESSAGE);
        } else {
          const items = utilityPending.flatMap((entry) => entry.items);
          try {
            const delivery = await this.pushClient.sendNewHomework(currentForUtility.pushToken, items);
            if (delivery.failedIds.length > 0) {
              addPushError(pushErrors, safeErrorMessage(delivery.error));
            }
            await this.applyDeviceUpdate(id, (current) => {
              for (const entry of utilityPending) {
                const ids = entry.items.filter((item) => delivery.sentIds.includes(item.id)).map((item) => item.id);
                current.sources[entry.source].knownIds = Array.from(new Set(current.sources[entry.source].knownIds.concat(ids)));
              }
              if (delivery && delivery.invalidToken === true) {
                current.tokenInvalidatedAt = Date.now();
              }
            });
          } catch (error) {
            addPushError(pushErrors, safeErrorMessage(error));
            if (error && error.invalidToken === true) {
              await this.applyDeviceUpdate(id, (current) => {
                current.tokenInvalidatedAt = Date.now();
              });
            }
          }
        }
      }
      const expiryError = await this.deliverSessionExpiry(id);
      addPushError(pushErrors, expiryError);
      const reminderError = await this.deliverReminders(id);
      addPushError(pushErrors, reminderError);
      const liveViewError = await this.deliverCourseLiveView(id);
      addPushError(pushErrors, liveViewError);
      await this.applyDeviceUpdate(id, (current) => {
        current.lastPollAt = Date.now();
        current.pushError = pushErrors.join('；');
      });
      await this.flushDevice();
      return this.store.status(id);
    } finally {
      this.locks.delete(id);
    }
  }

  async deliverSessionExpiry(id) {
    const latest = this.store.getDevice(id);
    if (!latest) return '';
    const items = ['ykt', 'chaoxing', 'pigai', 'water'].filter((source) =>
      latest.sessions[source] && latest.sources[source].sessionExpired &&
      !latest.sources[source].sessionExpiryNotifiedAt
    ).map((source) => ({
      id: `session-expired:${source}`,
      kind: 'sessionExpired',
      source,
      title: sourceLabel(source),
      body: `${sourceLabel(source)} Cookie 已过期，请打开应用，在“设置 → 账号”中重新登录。`
    }));
    if (items.length === 0) return '';
    if (this.isTokenThrottled(latest)) {
      return INVALID_TOKEN_THROTTLED_MESSAGE;
    }
    try {
      const delivery = await this.pushClient.sendNewHomework(latest.pushToken, items);
      const sentIds = new Set(Array.isArray(delivery.sentIds) ? delivery.sentIds : []);
      const failedIds = Array.isArray(delivery.failedIds) ? delivery.failedIds : [];
      const errorMessage = failedIds.length > 0 ? safeErrorMessage(delivery.error) : '';
      await this.applyDeviceUpdate(id, (current) => {
        for (const item of items) {
          if (sentIds.has(item.id)) current.sources[item.source].sessionExpiryNotifiedAt = Date.now();
        }
        if (delivery && delivery.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
        current.pushError = errorMessage;
      });
      return errorMessage;
    } catch (error) {
      const errorMessage = safeErrorMessage(error);
      await this.applyDeviceUpdate(id, (current) => {
        if (error && error.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
        current.pushError = errorMessage;
      });
      return errorMessage;
    }
  }

  async deliverCourseLiveView(id) {
    if (!this.pushClient || typeof this.pushClient.sendLiveView !== 'function') return '';
    const latest = this.store.getDevice(id);
    if (!latest || !latest.pushToken || !latest.reminders || latest.reminders.courseLiveViewEnabled !== true) {
      return '';
    }
    const now = Date.now();
    const built = buildCourseLiveViewPush(latest, now);
    if (!built) return '';
    const prevKey = latest.liveViewState && latest.liveViewState.lastStateKey ? latest.liveViewState.lastStateKey : '';
    if (prevKey === built.stateKey) return '';
    if (this.isTokenThrottled(latest, now)) {
      return INVALID_TOKEN_THROTTLED_MESSAGE;
    }
    try {
      await this.pushClient.sendLiveView(latest.pushToken, built.payload);
      await this.applyDeviceUpdate(id, (current) => {
        current.liveViewState = {
          lastStateKey: built.stateKey,
          lastVersion: built.payload.version,
          updatedAt: now
        };
      });
      return '';
    } catch (error) {
      const errorMessage = safeErrorMessage(error);
      await this.applyDeviceUpdate(id, (current) => {
        if (error && error.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
      });
      return errorMessage;
    }
  }

  async deliverReminders(id) {
    const latest = this.store.getDevice(id);
    if (!latest) return '';
    const now = Date.now();
    try {
      const reminders = collectReminders(latest, now);
      if (reminders.length === 0) return '';
      if (this.isTokenThrottled(latest, now)) {
        return INVALID_TOKEN_THROTTLED_MESSAGE;
      }
      const delivery = await this.pushClient.sendNewHomework(latest.pushToken, reminders);
      const sentIds = new Set(Array.isArray(delivery.sentIds) ? delivery.sentIds : []);
      const failedIds = Array.isArray(delivery.failedIds) ? delivery.failedIds : [];
      const errorMessage = failedIds.length > 0 ? safeErrorMessage(delivery.error) : '';
      await this.applyDeviceUpdate(id, (current) => {
        const sent = current.reminderState && current.reminderState.sent ? current.reminderState.sent : {};
        for (const item of reminders) {
          if (sentIds.has(item.id)) sent[item.id] = now;
        }
        current.reminderState = { sent: pruneSent(sent, now) };
        if (delivery && delivery.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
        current.pushError = errorMessage;
      });
      return errorMessage;
    } catch (error) {
      const errorMessage = safeErrorMessage(error);
      await this.applyDeviceUpdate(id, (current) => {
        if (error && error.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
        current.pushError = errorMessage;
      });
      return errorMessage;
    }
  }

  async deliverCourseLiveView(id) {
    if (!this.pushClient || typeof this.pushClient.sendLiveView !== 'function') return '';
    const latest = this.store.getDevice(id);
    if (!latest || !latest.pushToken || !latest.reminders || latest.reminders.courseLiveViewEnabled !== true) {
      return '';
    }
    const now = Date.now();
    const built = buildCourseLiveViewPush(latest, now);
    if (!built) return '';
    const prevKey = latest.liveViewState && latest.liveViewState.lastStateKey ? latest.liveViewState.lastStateKey : '';
    if (prevKey === built.stateKey) return '';
    if (this.isTokenThrottled(latest, now)) {
      return INVALID_TOKEN_THROTTLED_MESSAGE;
    }
    try {
      await this.pushClient.sendLiveView(latest.pushToken, built.payload);
      await this.applyDeviceUpdate(id, (current) => {
        current.liveViewState = {
          lastStateKey: built.stateKey,
          lastVersion: built.payload.version,
          updatedAt: now
        };
      });
      return '';
    } catch (error) {
      const errorMessage = safeErrorMessage(error);
      await this.applyDeviceUpdate(id, (current) => {
        if (error && error.invalidToken === true) {
          current.tokenInvalidatedAt = Date.now();
        }
      });
      return errorMessage;
    }
  }

  async pollUtilities(id) {
    const pending = [];
    for (const source of ['electricity', 'water']) {
      const device = this.store.getDevice(id);
      if (!device) return pending;
      const waterCookie = device.sessions.water;
      const enabled = source === 'electricity'
        ? device.utility.electricityAccount && device.utility.notifyElectricityLowBalance
        : waterCookie && device.utility.notifyWaterBill;
      if (!enabled) {
        await this.applyDeviceUpdate(id, (current) => {
          current.sources[source] = {
            ...current.sources[source],
            initialized: false,
            knownIds: [],
            itemCount: 0,
            lastError: '',
            sessionExpired: false,
            sessionExpiryNotifiedAt: 0
          };
        });
        continue;
      }
      try {
        let items;
        if (source === 'electricity') {
          const rooms = await this.platforms.fetchElectricity(device.utility.electricityAccount);
          items = rooms.filter((room) => room.odd < device.utility.electricityLowThreshold).map((room) => ({
            ...room,
            kind: 'electricity',
            id: `electricity:${room.roomVerify}`,
            threshold: device.utility.electricityLowThreshold
          }));
        } else {
          const bills = await this.platforms.fetchWaterBills(waterCookie);
          items = bills.map((bill) => ({
            ...bill,
            kind: 'water',
            id: `water:${bill.sequence}|${bill.waterType}|${bill.startDate}|${bill.endDate}`
          }));
        }
        const deviceNow = this.store.getDevice(id);
        if (!deviceNow) return pending;
        if (source === 'water' && deviceNow.sessions.water !== waterCookie) continue;
        const previous = deviceNow.sources[source];
        const fresh = previous.initialized ? items.filter((item) => !previous.knownIds.includes(item.id)) : [];
        const knownIds = previous.initialized
          ? items.filter((item) => previous.knownIds.includes(item.id)).map((item) => item.id)
          : items.map((item) => item.id);
        await this.applyDeviceUpdate(id, (current) => {
          if (source === 'water' && current.sessions.water !== waterCookie) return;
          current.sources[source] = {
            ...current.sources[source],
            initialized: true,
            knownIds,
            lastAttemptAt: Date.now(),
            lastSuccessAt: Date.now(),
            lastError: '',
            itemCount: items.length,
            sessionExpired: false,
            sessionExpiryNotifiedAt: 0
          };
        });
        if (fresh.length > 0) pending.push({ source, items: fresh });
      } catch (error) {
        await this.applyDeviceUpdate(id, (current) => {
          if (source === 'water' && current.sessions.water !== waterCookie) return;
          current.sources[source] = {
            ...current.sources[source],
            lastAttemptAt: Date.now(),
            lastError: safeErrorMessage(error),
            sessionExpired: source === 'water' &&
              (isSessionExpired(error) || current.sources[source].sessionExpired)
          };
        });
      }
    }
    return pending;
  }

  async pollAll() {
    if (this.running || this.stopped) return;
    this.running = true;
    const runPromise = (async () => {
      try {
        const ids = this.store.listDeviceIds();
        let cursor = 0;
        const workerCount = Math.min(this.concurrency, ids.length);
        const workers = [];
        for (let index = 0; index < workerCount; index++) {
          workers.push((async () => {
            while (!this.stopped) {
              const nextIndex = cursor++;
              if (nextIndex >= ids.length) break;
              const id = ids[nextIndex];
              try {
                await this.pollDevice(id);
              } catch (error) {
                console.error(`[poller] 设备轮询失败：${safeErrorMessage(error)}`);
              }
            }
          })());
        }
        await Promise.all(workers);
      } finally {
        this.running = false;
        this.activeRun = null;
      }
    })();
    this.activeRun = runPromise;
    return runPromise;
  }

  start(intervalMs) {
    this.stopped = false;
    const run = async () => {
      await this.pollAll();
      if (!this.stopped) {
        this.timer = setTimeout(run, intervalMs);
        this.timer.unref();
      }
    };
    run().catch((error) => console.error(`[poller] ${error.message}`));
  }

  stop() {
    this.stopped = true;
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
    return this.activeRun ? this.activeRun.catch(() => {}) : Promise.resolve();
  }
}

module.exports = { Poller, uniqueItems, isSessionExpired };
