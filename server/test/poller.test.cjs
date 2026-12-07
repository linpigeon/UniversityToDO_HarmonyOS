const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { DeviceStore } = require('../src/store.cjs');
const { Poller } = require('../src/poller.cjs');

async function setup(platforms, sent, failPush = false) {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-poller-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  await store.upsertDevice('device', {
    pushToken: 'token', sessions: { ykt: 'ykt-cookie', chaoxing: 'cx-cookie', pigai: 'pg-cookie' }, term: 202601, universityId: 3214
  });
  const push = {
    sendNewHomework: async (token, items) => {
      if (failPush) throw new Error('push unavailable');
      sent.push({ token, items });
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  return { store, poller: new Poller(store, platforms, push) };
}

test('首次建立基线，仅推送新增 ID 且不重复通知', async () => {
  const items = [{ id: 'one', title: '作业一' }];
  const sent = [];
  const platforms = { fetch: async (source) => source === 'ykt' ? items.slice() : [] };
  const { store, poller } = await setup(platforms, sent);
  await poller.pollDevice('device');
  assert.equal(sent.length, 0);
  assert.equal(store.status('device').sources.ykt.initialized, true);

  items.push({ id: 'two', title: '作业二' });
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.deepEqual(sent[0].items.map((item) => item.id), ['two']);
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
});

test('Push 失败保留新作业待重试，平台失败不影响其他平台', async () => {
  let shouldFail = true;
  const items = [{ id: 'one', title: '作业一' }];
  const sent = [];
  const platforms = {
    fetch: async (source) => {
      if (source === 'chaoxing') throw new Error('login expired');
      return source === 'ykt' ? items.slice() : [];
    }
  };
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-poller-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  await store.upsertDevice('device', {
    pushToken: 'token', sessions: { ykt: 'cookie', chaoxing: 'cookie', pigai: 'cookie' }, term: 202601, universityId: 3214
  });
  const push = { sendNewHomework: async (token, items) => {
    if (shouldFail) throw new Error('push unavailable');
    sent.push(true);
    return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
  } };
  const poller = new Poller(store, platforms, push);
  await poller.pollDevice('device');
  items.push({ id: 'two', title: '作业二' });
  await poller.pollDevice('device');
  assert.match(store.status('device').pushError, /push unavailable/);
  assert.match(store.status('device').sources.chaoxing.lastError, /login expired/);
  assert.equal(store.status('device').sources.pigai.initialized, true);
  shouldFail = false;
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.equal(store.status('device').pushError, '');
});

test('平台请求头错误不会写入或返回会话内容', async () => {
  const platforms = {
    fetch: async (source) => {
      if (source === 'ykt') throw new Error('Request constructor: Expected secret-cookie-value');
      return [];
    }
  };
  const { store, poller } = await setup(platforms, []);
  await poller.pollDevice('device');
  const status = store.status('device');
  assert.match(status.sources.ykt.lastError, /已阻止错误信息泄露/);
  assert.equal(JSON.stringify(status).includes('secret-cookie-value'), false);
});


test('部分通知成功时只重试失败作业', async () => {
  const items = [{ id: 'one', title: '作业一' }];
  const sent = [];
  const platforms = { fetch: async (source) => source === 'ykt' ? items.slice() : [] };
  const { store, poller } = await setup(platforms, sent);
  await poller.pollDevice('device');
  items.push({ id: 'two', title: '作业二' }, { id: 'three', title: '作业三' });
  poller.pushClient = {
    sendNewHomework: async () => ({ sentIds: ['two'], failedIds: ['three'], error: 'partial failure' })
  };
  await poller.pollDevice('device');
  assert.equal(store.status('device').sources.ykt.knownIds.includes('two'), true);
  assert.equal(store.status('device').sources.ykt.knownIds.includes('three'), false);
  assert.match(store.status('device').pushError, /partial failure/);
  poller.pushClient = {
    sendNewHomework: async (token, pushedItems) => {
      sent.push(pushedItems.map((item) => item.id));
      return { sentIds: pushedItems.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  await poller.pollDevice('device');
  assert.deepEqual(sent.at(-1), ['three']);
  assert.equal(store.status('device').pushError, '');
});


async function setupUtilities(kind, values, sent) {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-utilities-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  await store.upsertDevice('device', {
    pushToken: 'token',
    sessions: kind === 'water' ? { water: 'water-cookie' } : {},
    utility: {
      electricityAccount: kind === 'electricity' ? 'student-1' : '',
      electricityLowThreshold: 10,
      notifyElectricityLowBalance: true,
      notifyWaterBill: true
    },
    term: 202601,
    universityId: 3214
  });
  const platforms = {
    fetch: async () => [],
    fetchElectricity: async () => values.rooms,
    fetchWaterBills: async () => values.bills
  };
  const push = {
    sendNewHomework: async (token, items) => {
      sent.push(items);
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  return { store, poller: new Poller(store, platforms, push) };
}

test('电费只提醒新进入低余额的房间，恢复后再次降低会重新提醒', async () => {
  const sent = [];
  const values = { rooms: [{ roomName: '一栋 101', roomVerify: 'room-1', odd: 5, use: 10, status: 1 }] };
  const { store, poller } = await setupUtilities('electricity', values, sent);
  await poller.pollDevice('device');
  assert.equal(sent.length, 0);
  values.rooms = values.rooms.concat({ roomName: '二栋 202', roomVerify: 'room-2', odd: 3, use: 10, status: 1 });
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.deepEqual(sent[0].map((item) => item.id), ['electricity:room-2']);
  values.rooms[1].odd = 20;
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  values.rooms[1].odd = 2;
  await poller.pollDevice('device');
  assert.equal(sent.length, 2);
  assert.deepEqual(sent[1].map((item) => item.id), ['electricity:room-2']);
  assert.equal(store.status('device').sources.electricity.initialized, true);
});

test('水费首次建立基线，只推送新账单且不重复', async () => {
  const sent = [];
  const values = {
    bills: [{ sequence: 1, roomNumber: '三栋 303', waterType: '冷水', startDate: '2026-10-01', endDate: '2026-10-31', usage: 4, fee: 16 }]
  };
  const { store, poller } = await setupUtilities('water', values, sent);
  await poller.pollDevice('device');
  assert.equal(sent.length, 0);
  values.bills = values.bills.concat({ sequence: 2, roomNumber: '三栋 303', waterType: '冷水', startDate: '2026-11-01', endDate: '2026-11-30', usage: 5, fee: 20 });
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.equal(sent[0][0].id, 'water:2|冷水|2026-11-01|2026-11-30');
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.equal(store.status('device').sources.water.knownIds.length, 2);
});

async function setupDevice(input, platforms, push) {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-device-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  await store.upsertDevice('device', input);
  return { store, poller: new Poller(store, platforms, push) };
}

function reminderInput(extra) {
  return {
    pushToken: 'token',
    sessions: { ykt: 'ykt-cookie', chaoxing: 'cx-cookie', pigai: 'pg-cookie' },
    term: 202601,
    universityId: 3214,
    ...extra
  };
}

test('调度提醒只记录成功发送项，失败项下轮重试且同轮不重复', async () => {
  const now = Date.now();
  const calls = [];
  let mode = 'fail';
  const push = {
    sendNewHomework: async (token, items) => {
      calls.push(items.map((item) => item.id));
      return mode === 'fail'
        ? { sentIds: [], failedIds: items.map((item) => item.id), error: 'push rejected' }
        : { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  const { store, poller } = await setupDevice(reminderInput({
    reminders: { notifyDueSoon: true, dueSoonMinutes: 5, notifyOverdue: false, classReminderMinutes: 0 },
    todos: [{ id: 'todo-1', kind: 2, title: '交材料', status: 1, dueAt: now + 10 * 60000 }]
  }), { fetch: async () => [] }, push);

  await poller.pollDevice('device');
  assert.equal(calls.length, 1);
  assert.equal(calls[0].length, 1);
  assert.match(calls[0][0], /^todo:todo-1:/);
  assert.deepEqual(store.getDevice('device').reminderState.sent, {});
  assert.match(store.status('device').pushError, /push rejected/);
  assert.ok(store.status('device').lastPollAt > 0);

  mode = 'ok';
  await poller.pollDevice('device');
  assert.equal(calls.length, 2);
  const sent = store.getDevice('device').reminderState.sent;
  const ids = Object.keys(sent);
  assert.equal(ids.length, 1);
  assert.match(ids[0], /^todo:todo-1:/);
  assert.ok(sent[ids[0]] > 0);
  assert.equal(store.status('device').pushError, '');

  await poller.pollDevice('device');
  assert.equal(calls.length, 2);
  assert.equal(Object.keys(store.getDevice('device').reminderState.sent).length, 1);
});

test('关闭新作业提醒时仍更新基线，重新开启不补发旧作业', async () => {
  const items = [{ id: 'one', title: '作业一' }];
  const sent = [];
  const platforms = { fetch: async (source) => source === 'ykt' ? items.slice() : [] };
  const { store, poller } = await setupDevice(
    reminderInput({ reminders: { notifyOnNewHomework: false } }),
    platforms,
    { sendNewHomework: async (token, pushed) => {
      sent.push(pushed.map((item) => item.id));
      return { sentIds: pushed.map((item) => item.id), failedIds: [], error: '' };
    } }
  );

  await poller.pollDevice('device');
  assert.equal(sent.length, 0);
  assert.deepEqual(store.status('device').sources.ykt.knownIds, ['one']);

  items.push({ id: 'two', title: '作业二' });
  await poller.pollDevice('device');
  assert.equal(sent.length, 0);
  assert.equal(store.status('device').sources.ykt.knownIds.includes('two'), true);

  await store.upsertDevice('device', reminderInput({ reminders: { notifyOnNewHomework: true } }));
  await poller.pollDevice('device');
  assert.equal(sent.length, 0);

  items.push({ id: 'three', title: '作业三' });
  await poller.pollDevice('device');
  assert.equal(sent.length, 1);
  assert.deepEqual(sent[0], ['three']);
});

test('提醒去重状态清理过期记录并保留最新项', async () => {
  const now = Date.now();
  const sent = {};
  for (let index = 0; index < 5005; index++) sent[`old:${index}`] = now - 10 * 86400000 + index;
  sent.legacy = now - 60 * 86400000;
  const pushed = [];
  const { store, poller } = await setupDevice(reminderInput({
    reminders: { notifyDueSoon: true, dueSoonMinutes: 5, notifyOverdue: false, classReminderMinutes: 0 },
    todos: [{ id: 'todo-1', kind: 2, title: '交材料', status: 1, dueAt: now + 10 * 60000 }]
  }), { fetch: async () => [] }, {
    sendNewHomework: async (token, items) => {
      pushed.push(items.map((item) => item.id));
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  });
  await store.updateDevice('device', (current) => { current.reminderState = { sent }; });

  await poller.pollDevice('device');
  assert.equal(pushed.length, 1);
  const kept = store.getDevice('device').reminderState.sent;
  assert.equal(Object.keys(kept).length, 5000);
  assert.equal(kept.legacy, undefined);
  assert.equal(kept['old:0'], undefined);
  assert.ok(Object.keys(kept).some((id) => /^todo:todo-1:/.test(id)));
});

test('调度提醒部分成功时只重发失败项', async () => {
  const now = Date.now();
  const pushed = [];
  let firstRound = true;
  const push = {
    sendNewHomework: async (token, items) => {
      pushed.push(items.map((item) => item.id));
      if (firstRound) {
        firstRound = false;
        const sentIds = items.slice(0, 1).map((item) => item.id);
        return { sentIds, failedIds: items.slice(1).map((item) => item.id), error: 'partial failure' };
      }
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  const { store, poller } = await setupDevice(reminderInput({
    reminders: { notifyDueSoon: true, dueSoonMinutes: 5, notifyOverdue: false, classReminderMinutes: 0 },
    todos: [
      { id: 'todo-1', kind: 2, title: '事项一', status: 1, dueAt: now + 10 * 60000 },
      { id: 'todo-2', kind: 2, title: '事项二', status: 1, dueAt: now + 11 * 60000 }
    ]
  }), { fetch: async () => [] }, push);

  await poller.pollDevice('device');
  assert.equal(pushed.length, 1);
  assert.equal(pushed[0].length, 2);
  const afterFirst = Object.keys(store.getDevice('device').reminderState.sent);
  assert.equal(afterFirst.length, 1);
  assert.match(afterFirst[0], /^todo:todo-1:/);
  assert.match(store.status('device').pushError, /partial failure/);

  await poller.pollDevice('device');
  assert.equal(pushed.length, 2);
  assert.equal(pushed[1].length, 1);
  assert.match(pushed[1][0], /^todo:todo-2:/);
  assert.equal(Object.keys(store.getDevice('device').reminderState.sent).length, 2);
  assert.equal(store.status('device').pushError, '');
});


test('雨课堂 Cookie 过期通知失败重试、成功去重并在恢复后重置', async () => {
  let expired = true;
  let pushAvailable = false;
  const attempts = [];
  const platforms = {
    fetch: async (source) => {
      if (source === 'ykt' && expired) throw new Error('平台登录态已失效，请在客户端重新登录');
      return [];
    }
  };
  const push = {
    sendNewHomework: async (token, items) => {
      attempts.push(items.map((item) => item.id));
      if (!pushAvailable) return { sentIds: [], failedIds: items.map((item) => item.id), error: 'push unavailable' };
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  };
  const { store, poller } = await setupDevice(reminderInput({}), platforms, push);

  await poller.pollDevice('device');
  assert.deepEqual(attempts, [['session-expired:ykt']]);
  assert.equal(store.getDevice('device').sources.ykt.sessionExpired, true);
  assert.equal(store.getDevice('device').sources.ykt.sessionExpiryNotifiedAt, 0);

  await poller.pollDevice('device');
  assert.equal(attempts.length, 2);
  pushAvailable = true;
  await poller.pollDevice('device');
  assert.equal(attempts.length, 3);
  assert.ok(store.getDevice('device').sources.ykt.sessionExpiryNotifiedAt > 0);

  await poller.pollDevice('device');
  assert.equal(attempts.length, 3);
  expired = false;
  await poller.pollDevice('device');
  assert.equal(store.getDevice('device').sources.ykt.sessionExpired, false);
  assert.equal(store.getDevice('device').sources.ykt.sessionExpiryNotifiedAt, 0);

  expired = true;
  await poller.pollDevice('device');
  assert.equal(attempts.length, 4);
  assert.deepEqual(attempts.at(-1), ['session-expired:ykt']);
});

test('普通网络错误不会误判为雨课堂 Cookie 过期', async () => {
  const pushed = [];
  const platforms = {
    fetch: async (source) => {
      if (source === 'ykt') throw new Error('平台请求失败（HTTP 503）');
      return [];
    }
  };
  const { store, poller } = await setupDevice(reminderInput({}), platforms, {
    sendNewHomework: async (token, items) => {
      pushed.push(items);
      return { sentIds: items.map((item) => item.id), failedIds: [], error: '' };
    }
  });
  await poller.pollDevice('device');
  assert.equal(store.getDevice('device').sources.ykt.sessionExpired, false);
  assert.equal(pushed.length, 0);
});

test('轮询期间更新 Cookie 不被旧失败结果覆盖为 sessionExpired', async () => {
  const { store, poller } = await setup({
    fetch: async (source) => {
      if (source === 'ykt') {
        await store.upsertDevice('device', {
          pushToken: 'new-token',
          sessions: { ykt: 'ykt-new-cookie', chaoxing: 'cx-cookie', pigai: 'pg-cookie' },
          term: 202601,
          universityId: 3214
        });
        throw new Error('平台登录态已失效，请在客户端重新登录');
      }
      return [];
    }
  }, []);
  await poller.pollDevice('device');
  const device = store.getDevice('device');
  assert.equal(device.sessions.ykt, 'ykt-new-cookie');
  assert.equal(device.sources.ykt.sessionExpired, false);
  assert.equal(device.sources.ykt.lastError, '');
});

test('轮询推送使用最新 pushToken，且前序推送失败不被后续成功吞掉', async () => {
  const items = [{ id: 'one', title: '作业一' }];
  const usedTokens = [];
  const platforms = {
    fetch: async (source) => source === 'ykt' ? items.slice() : [],
    fetchElectricity: async () => [{ roomName: '一栋', roomVerify: 'r1', odd: 1, use: 1, status: 1 }]
  };
  const { store, poller } = await setup(platforms, []);
  await store.upsertDevice('device', {
    pushToken: 'old-token',
    sessions: { ykt: 'ykt-cookie' },
    utility: { electricityAccount: 'acc', electricityLowThreshold: 10, notifyElectricityLowBalance: true, notifyWaterBill: false },
    term: 202601,
    universityId: 3214
  });
  await poller.pollDevice('device');
  items.push({ id: 'two', title: '作业二' });
  await store.upsertDevice('device', {
    pushToken: 'fresh-token',
    sessions: { ykt: 'ykt-cookie' },
    utility: { electricityAccount: 'acc', electricityLowThreshold: 10, notifyElectricityLowBalance: true, notifyWaterBill: false },
    term: 202601,
    universityId: 3214
  });
  let callIndex = 0;
  poller.pushClient = {
    sendNewHomework: async (token, pushedItems) => {
      usedTokens.push(token);
      callIndex++;
      if (callIndex === 1) {
        return { sentIds: [], failedIds: pushedItems.map((i) => i.id), error: 'homework push error' };
      }
      return { sentIds: pushedItems.map((i) => i.id), failedIds: [], error: '' };
    }
  };
  await poller.pollDevice('device');
  assert.deepEqual(usedTokens, ['fresh-token']);
  assert.match(store.status('device').pushError, /homework push error/);
});

test('pollDevice 批量落盘仅触发一次 flush，并发池限制同时在飞任务数', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-poller-pool-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  for (let i = 1; i <= 6; i++) {
    await store.upsertDevice(`dev-${i}`, {
      pushToken: `tok-${i}`,
      sessions: { ykt: `c-${i}` },
      term: 202601,
      universityId: 3214
    });
  }

  let flushCount = 0;
  const origFlush = store.flush.bind(store);
  store.flush = async () => {
    flushCount++;
    return origFlush();
  };

  let inFlight = 0;
  let maxInFlight = 0;
  const polledDevices = new Set();
  const platforms = {
    fetch: async (source, cookie, device) => {
      if (source === 'ykt') {
        inFlight++;
        maxInFlight = Math.max(maxInFlight, inFlight);
        polledDevices.add(device.id);
        await new Promise((resolve) => setTimeout(resolve, 25));
        inFlight--;
      }
      return [];
    }
  };
  const push = { sendNewHomework: async () => ({ sentIds: [], failedIds: [], error: '', invalidToken: false }) };
  const poller = new Poller(store, platforms, push, { concurrency: 2 });

  // Single pollDevice should flush exactly once
  await poller.pollDevice('dev-1');
  assert.equal(flushCount, 1);

  // pollAll with 6 devices and concurrency=2 should never exceed 2 concurrent fetches
  flushCount = 0;
  polledDevices.clear();
  maxInFlight = 0;
  await poller.pollAll();
  assert.equal(polledDevices.size, 6);
  assert.equal(flushCount, 6);
  assert.ok(maxInFlight <= 2, `maxInFlight=${maxInFlight} should be <= 2`);
  assert.ok(maxInFlight >= 2, `maxInFlight=${maxInFlight} should utilize concurrency`);
});

test('invalidToken 触发节流冷却，上传新 pushToken 后恢复推送', async () => {
  const items = [{ id: 'one', title: '作业一' }];
  const platforms = { fetch: async (source) => source === 'ykt' ? items.slice() : [] };
  let pushCalls = 0;
  let invalidMode = true;
  const push = {
    sendNewHomework: async (token, pushed) => {
      pushCalls++;
      if (invalidMode) {
        return { sentIds: [], failedIds: pushed.map((i) => i.id), error: 'Push Kit Token 无效（80300007）', invalidToken: true };
      }
      return { sentIds: pushed.map((i) => i.id), failedIds: [], error: '', invalidToken: false };
    }
  };
  const { store, poller } = await setupDevice(reminderInput({}), platforms, push);

  // First poll establishes baseline
  await poller.pollDevice('device');
  assert.equal(pushCalls, 0);

  // Second poll gets invalidToken -> sets tokenInvalidatedAt
  items.push({ id: 'two', title: '作业二' });
  await poller.pollDevice('device');
  assert.equal(pushCalls, 1);
  assert.ok(store.status('device').tokenInvalidatedAt > 0);
  assert.match(store.status('device').pushError, /80300007/);

  // Third poll is throttled and does not call Push Kit
  await poller.pollDevice('device');
  assert.equal(pushCalls, 1);
  assert.match(store.status('device').pushError, /等待客户端更新 Token/);

  // Registering a fresh pushToken resets tokenInvalidatedAt and allows delivery
  invalidMode = false;
  await store.upsertDevice('device', reminderInput({ pushToken: 'brand-new-token' }));
  assert.equal(store.status('device').tokenInvalidatedAt, 0);
  await poller.pollDevice('device');
  assert.equal(pushCalls, 2);
  assert.equal(store.status('device').pushError, '');
  assert.equal(store.status('device').sources.ykt.knownIds.includes('two'), true);
});
