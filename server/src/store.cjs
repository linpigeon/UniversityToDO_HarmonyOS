const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

function emptySource() {
  return {
    initialized: false,
    knownIds: [],
    lastAttemptAt: 0,
    lastSuccessAt: 0,
    lastError: '',
    itemCount: 0,
    sessionExpired: false,
    sessionExpiryNotifiedAt: 0
  };
}

function emptyUtility() {
  return {
    electricityAccount: '',
    electricityLowThreshold: 20,
    notifyElectricityLowBalance: true,
    notifyWaterBill: true
  };
}

function emptyReminders() {
  return {
    notifyOnNewHomework: true,
    notifyDueSoon: true,
    dueSoonMinutes: 60,
    notifyOverdue: true,
    overdueDigestTime: '08:00',
    classReminderMinutes: 15,
    courseLiveViewEnabled: true
  };
}

function emptySchedule() {
  return { schemaVersion: 1, items: [], periods: [] };
}

function emptyLocalState() {
  return { done: [], readAnnouncements: [], starred: [], inMyDay: [] };
}

function emptyReminderState() {
  return { sent: {} };
}

function emptyLiveViewState() {
  return { lastStateKey: '', lastVersion: 0, updatedAt: 0 };
}

function hydrateLiveViewState(value) {
  const result = emptyLiveViewState();
  if (!value || typeof value !== 'object' || Array.isArray(value)) return result;
  if (typeof value.lastStateKey === 'string') result.lastStateKey = value.lastStateKey.slice(0, 256);
  if (typeof value.lastVersion === 'number' && Number.isFinite(value.lastVersion) && value.lastVersion >= 0) {
    result.lastVersion = Math.floor(value.lastVersion);
  }
  if (typeof value.updatedAt === 'number' && Number.isFinite(value.updatedAt) && value.updatedAt >= 0) {
    result.updatedAt = value.updatedAt;
  }
  return result;
}

const REMINDER_STATE_KEY_LIMIT = 1024;

function hydrateReminderState(value) {
  const result = emptyReminderState();
  if (!value || typeof value !== 'object' || Array.isArray(value) ||
    !value.sent || typeof value.sent !== 'object' || Array.isArray(value.sent)) {
    return result;
  }
  for (const [key, time] of Object.entries(value.sent)) {
    if (typeof key !== 'string' || key.length === 0 || key.length > REMINDER_STATE_KEY_LIMIT) continue;
    if (typeof time !== 'number' || !Number.isFinite(time) || time < 0) continue;
    result.sent[key] = time;
  }
  return result;
}

function hydrateLocalState(value) {
  const result = emptyLocalState();
  if (!value || typeof value !== 'object' || Array.isArray(value)) return result;
  for (const key of Object.keys(result)) {
    if (Array.isArray(value[key])) {
      result[key] = value[key].filter((id) => typeof id === 'string');
    }
  }
  return result;
}

function hydrateSchedule(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return emptySchedule();
  return {
    schemaVersion: Number.isInteger(value.schemaVersion) ? value.schemaVersion : 1,
    items: Array.isArray(value.items) ? value.items : [],
    periods: Array.isArray(value.periods) ? value.periods : []
  };
}

class DeviceStore {
  constructor(file, encryptionKey) {
    this.file = file;
    this.encryptionKey = encryptionKey;
    this.devices = new Map();
    this.writeChain = Promise.resolve();
  }

  async initialize() {
    try {
      await this.loadFromFile(this.file);
      return;
    } catch (primaryError) {
      if (primaryError.code === 'ENOENT') {
        try {
          await this.loadFromFile(`${this.file}.bak`);
          return;
        } catch (bakError) {
          if (bakError.code === 'ENOENT') return;
          throw bakError;
        }
      }
      try {
        await this.loadFromFile(`${this.file}.bak`);
        console.warn(`[store] 主数据文件损坏（${primaryError.message}），已从备份恢复`);
      } catch (_) {
        throw primaryError;
      }
    }
  }

  async loadFromFile(filePath) {
    const raw = await fs.promises.readFile(filePath, 'utf8');
    const data = JSON.parse(raw);
    if (!data || data.version !== 1 || !data.devices || typeof data.devices !== 'object' || Array.isArray(data.devices)) {
      throw new Error('设备数据文件格式无效');
    }
    const loaded = new Map();
    for (const [id, record] of Object.entries(data.devices)) {
      const credentials = JSON.parse(this.decrypt(record.credentials, id));
      loaded.set(id, {
        id,
        pushToken: credentials.pushToken,
        sessions: credentials.sessions,
        utility: { ...emptyUtility(), ...(credentials.utility || {}) },
        term: record.term,
        universityId: record.universityId,
        termStartDate: typeof credentials.termStartDate === 'string' ? credentials.termStartDate : '',
        reminders: { ...emptyReminders(), ...(credentials.reminders || {}) },
        todos: Array.isArray(credentials.todos) ? credentials.todos : [],
        schedule: hydrateSchedule(credentials.schedule),
        localState: hydrateLocalState(credentials.localState),
        reminderState: hydrateReminderState(record.reminderState),
        liveViewState: hydrateLiveViewState(record.liveViewState),
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
        lastPollAt: record.lastPollAt || 0,
        pushError: record.pushError || '',
        tokenInvalidatedAt: typeof record.tokenInvalidatedAt === 'number' ? record.tokenInvalidatedAt : 0,
        sources: this.hydrateSources(record.sources)
      });
    }
    this.devices = loaded;
  }

  hydrateSources(sources = {}) {
    const result = {};
    for (const source of ['ykt', 'chaoxing', 'pigai', 'electricity', 'water']) {
      const value = sources[source] || {};
      result[source] = {
        ...emptySource(),
        ...value,
        knownIds: Array.isArray(value.knownIds) ? value.knownIds.filter((id) => typeof id === 'string') : []
      };
    }
    return result;
  }

  getDevice(id) {
    const device = this.devices.get(id);
    return device ? structuredClone(device) : null;
  }

  listDeviceIds() {
    return Array.from(this.devices.keys());
  }

  async upsertDevice(id, input) {
    const now = Date.now();
    const previous = this.devices.get(id);
    const rollbackSnapshot = previous ? structuredClone(previous) : null;
    const sessions = { ...input.sessions };
    if ((!input.contractVersion || input.contractVersion < 2) && input.utility === undefined &&
      previous && previous.sessions.water && sessions.water === undefined) {
      sessions.water = previous.sessions.water;
    }
    const sources = previous ? this.hydrateSources(previous.sources) : this.hydrateSources();
    for (const source of ['ykt', 'chaoxing', 'pigai', 'water']) {
      if (!previous || previous.sessions[source] !== sessions[source]) {
        sources[source].sessionExpired = false;
        sources[source].sessionExpiryNotifiedAt = 0;
      }
    }
    this.devices.set(id, {
      id,
      pushToken: input.pushToken,
      sessions,
      utility: input.utility !== undefined ? input.utility : (previous ? previous.utility : emptyUtility()),
      term: input.term,
      universityId: input.universityId,
      termStartDate: input.termStartDate !== undefined
        ? input.termStartDate
        : (previous ? previous.termStartDate : ''),
      reminders: input.reminders !== undefined
        ? { ...emptyReminders(), ...input.reminders }
        : (previous ? previous.reminders : emptyReminders()),
      todos: input.todos !== undefined ? input.todos : (previous ? previous.todos : []),
      schedule: input.schedule !== undefined
        ? hydrateSchedule(input.schedule)
        : (previous ? previous.schedule : emptySchedule()),
      localState: input.localState !== undefined
        ? { ...emptyLocalState(), ...input.localState }
        : (previous ? previous.localState : emptyLocalState()),
      reminderState: previous ? previous.reminderState : emptyReminderState(),
      liveViewState: previous ? previous.liveViewState : emptyLiveViewState(),
      createdAt: previous ? previous.createdAt : now,
      updatedAt: now,
      lastPollAt: previous ? previous.lastPollAt : 0,
      pushError: previous ? previous.pushError : '',
      tokenInvalidatedAt: previous && previous.pushToken === input.pushToken ? (previous.tokenInvalidatedAt || 0) : 0,
      sources
    });
    try {
      await this.persist();
    } catch (error) {
      if (rollbackSnapshot) this.devices.set(id, rollbackSnapshot);
      else this.devices.delete(id);
      throw error;
    }
  }

  async removeDevice(id) {
    const previous = this.devices.get(id);
    if (!previous) return false;
    const rollbackSnapshot = structuredClone(previous);
    const removed = this.devices.delete(id);
    if (removed) {
      try {
        await this.persist();
      } catch (error) {
        this.devices.set(id, rollbackSnapshot);
        throw error;
      }
    }
    return removed;
  }

  async updateDevice(id, update) {
    const device = this.devices.get(id);
    if (!device) return;
    const rollbackSnapshot = structuredClone(device);
    update(device);
    device.updatedAt = Date.now();
    try {
      await this.persist();
    } catch (error) {
      this.devices.set(id, rollbackSnapshot);
      throw error;
    }
  }

  mutateDevice(id, update) {
    const device = this.devices.get(id);
    if (!device) return false;
    update(device);
    device.updatedAt = Date.now();
    return true;
  }

  flush() {
    return this.persist();
  }

  status(id) {
    const device = this.devices.get(id);
    if (!device) return null;
    return {
      id,
      updatedAt: device.updatedAt,
      lastPollAt: device.lastPollAt,
      pushError: device.pushError,
      tokenInvalidatedAt: device.tokenInvalidatedAt || 0,
      sources: structuredClone(device.sources)
    };
  }

  encrypt(value, aad = '') {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', this.encryptionKey, iv);
    const hasAad = typeof aad === 'string' && aad.length > 0;
    if (hasAad) {
      cipher.setAAD(Buffer.from(aad, 'utf8'));
    }
    const encrypted = Buffer.concat([cipher.update(value, 'utf8'), cipher.final()]);
    const payload = {
      iv: iv.toString('base64'),
      tag: cipher.getAuthTag().toString('base64'),
      data: encrypted.toString('base64')
    };
    return JSON.stringify(hasAad ? { v: 2, ...payload } : payload);
  }

  decrypt(value, aad = '') {
    const payload = JSON.parse(value);
    if (!payload || typeof payload !== 'object' ||
      typeof payload.iv !== 'string' || typeof payload.tag !== 'string' || typeof payload.data !== 'string') {
      throw new Error('加密数据格式无效');
    }
    const iv = Buffer.from(payload.iv, 'base64');
    const tag = Buffer.from(payload.tag, 'base64');
    const data = Buffer.from(payload.data, 'base64');
    if (iv.length !== 12 || tag.length !== 16) {
      throw new Error('加密数据 IV 或认证标签长度无效');
    }
    const decipher = crypto.createDecipheriv('aes-256-gcm', this.encryptionKey, iv, { authTagLength: 16 });
    if (payload.v === 2) {
      if (typeof aad !== 'string' || aad.length === 0) {
        throw new Error('加密数据缺少设备 AAD');
      }
      decipher.setAAD(Buffer.from(aad, 'utf8'));
    }
    decipher.setAuthTag(tag);
    return Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8');
  }

  async persist() {
    this.writeChain = this.writeChain.catch(() => {}).then(async () => {
      const devices = {};
      for (const [id, device] of this.devices.entries()) {
        devices[id] = {
          credentials: this.encrypt(JSON.stringify({
            pushToken: device.pushToken,
            sessions: device.sessions,
            utility: device.utility,
            termStartDate: device.termStartDate,
            reminders: device.reminders,
            todos: device.todos,
            schedule: device.schedule,
            localState: device.localState
          }), id),
          term: device.term,
          universityId: device.universityId,
          createdAt: device.createdAt,
          updatedAt: device.updatedAt,
          lastPollAt: device.lastPollAt,
          pushError: device.pushError,
          tokenInvalidatedAt: device.tokenInvalidatedAt || 0,
          reminderState: device.reminderState,
          liveViewState: device.liveViewState || emptyLiveViewState(),
          sources: device.sources
        };
      }
      await fs.promises.mkdir(path.dirname(this.file), { recursive: true });
      const temporary = `${this.file}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
      const content = JSON.stringify({ version: 1, devices });
      let handle;
      try {
        handle = await fs.promises.open(temporary, 'w', 0o600);
        await handle.writeFile(content, 'utf8');
        await handle.sync();
        await handle.close();
        handle = null;
        try {
          await fs.promises.copyFile(this.file, `${this.file}.bak`);
          try { await fs.promises.chmod(`${this.file}.bak`, 0o600); } catch (_) {}
        } catch (error) {
          if (error.code !== 'ENOENT') throw error;
        }
        await fs.promises.rename(temporary, this.file);
      } catch (error) {
        if (handle) {
          try { await handle.close(); } catch (_) {}
        }
        try { await fs.promises.unlink(temporary); } catch (_) {}
        throw error;
      }
    });
    return this.writeChain;
  }
}

module.exports = {
  DeviceStore,
  emptySource,
  emptyUtility,
  emptyReminders,
  emptySchedule,
  emptyLocalState,
  emptyReminderState
};
