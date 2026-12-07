const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { DeviceStore } = require('../src/store.cjs');

test('设备凭据加密落盘并可恢复，状态接口不泄露秘密', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-store-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  await store.upsertDevice('device-1', {
    pushToken: 'push-secret',
    sessions: { ykt: 'sessionid=cookie-secret', water: 'water-secret' },
    utility: { electricityAccount: 'student-secret', electricityLowThreshold: 15, notifyElectricityLowBalance: true, notifyWaterBill: true },
    term: 202601,
    universityId: 3214
  });
  const raw = await fs.promises.readFile(file, 'utf8');
  assert.equal(raw.includes('push-secret'), false);
  assert.equal(raw.includes('cookie-secret'), false);
  assert.equal(raw.includes('student-secret'), false);
  assert.equal(JSON.stringify(store.status('device-1')).includes('secret'), false);

  const restored = new DeviceStore(file, key);
  await restored.initialize();
  assert.equal(restored.getDevice('device-1').pushToken, 'push-secret');
  assert.equal(restored.getDevice('device-1').sessions.ykt, 'sessionid=cookie-secret');
  assert.equal(restored.status('device-1').sources.ykt.initialized, false);
  assert.equal(restored.getDevice('device-1').utility.electricityAccount, 'student-secret');
  await restored.upsertDevice('device-1', {
    pushToken: 'push-secret', sessions: { ykt: 'sessionid=cookie-secret' }, term: 202601, universityId: 3214
  });
  assert.equal(restored.getDevice('device-1').utility.electricityAccount, 'student-secret');
  assert.equal(restored.getDevice('device-1').sessions.water, 'water-secret');
  await restored.removeDevice('device-1');
  assert.equal(restored.getDevice('device-1'), null);
});

test('课表、待办、完成状态与提醒规则加密落盘并可重启恢复', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-store-v2-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  await store.upsertDevice('device-2', {
    pushToken: 'push-secret',
    sessions: { ykt: 'sessionid=cookie-secret', jw: 'jw-secret', water: 'water-secret' },
    term: 202601,
    universityId: 3214,
    termStartDate: '2026-09-01',
    reminders: {
      notifyOnNewHomework: false,
      notifyDueSoon: true,
      dueSoonMinutes: 30,
      notifyOverdue: false,
      overdueDigestTime: '09:30',
      classReminderMinutes: 10
    },
    todos: [{ id: 'todo-1', kind: 2, title: '待办标题-秘密', status: 1, dueAt: 1760000123456, tags: ['材料'] }],
    schedule: {
      schemaVersion: 1,
      items: [{
        id: 'c1', name: '课程名-秘密', weekday: 1, startPeriod: 1, endPeriod: 2,
        startWeek: 1, endWeek: 16, weekParity: 0, startTime: '08:00', endTime: '09:40', term: 202601
      }],
      periods: [{ period: 1, startTime: '08:00', endTime: '08:45' }]
    },
    localState: { done: ['todo-1'], readAnnouncements: ['notice-1'], starred: [], inMyDay: ['todo-1'] }
  });
  await store.updateDevice('device-2', (current) => {
    current.reminderState.sent['todo:todo-1:1'] = 1700000000001;
  });

  const raw = await fs.promises.readFile(file, 'utf8');
  for (const secret of ['待办标题-秘密', '课程名-秘密', '2026-09-01', '1760000123456', 'cookie-secret', 'jw-secret']) {
    assert.equal(raw.includes(secret), false);
  }
  const status = JSON.stringify(store.status('device-2'));
  assert.equal(status.includes('秘密'), false);
  assert.equal(status.includes('todo-1'), false);

  const restored = new DeviceStore(file, key);
  await restored.initialize();
  const device = restored.getDevice('device-2');
  assert.equal(device.termStartDate, '2026-09-01');
  assert.equal(device.reminders.classReminderMinutes, 10);
  assert.equal(device.reminders.notifyOnNewHomework, false);
  assert.equal(device.reminders.overdueDigestTime, '09:30');
  assert.equal(device.todos[0].title, '待办标题-秘密');
  assert.equal(device.schedule.items[0].name, '课程名-秘密');
  assert.deepEqual(device.localState.done, ['todo-1']);
  assert.deepEqual(device.localState.readAnnouncements, ['notice-1']);
  assert.equal(device.reminderState.sent['todo:todo-1:1'], 1700000000001);

  await restored.upsertDevice('device-2', {
    pushToken: 'push-secret', sessions: { ykt: 'sessionid=cookie-secret' }, term: 202601, universityId: 3214
  });
  const preserved = restored.getDevice('device-2');
  assert.equal(preserved.termStartDate, '2026-09-01');
  assert.equal(preserved.reminders.classReminderMinutes, 10);
  assert.equal(preserved.todos.length, 1);
  assert.equal(preserved.schedule.items.length, 1);
  assert.deepEqual(preserved.localState.done, ['todo-1']);
  assert.equal(preserved.reminderState.sent['todo:todo-1:1'], 1700000000001);
});

test('旧版存储缺少新字段时使用默认值并过滤非法提醒状态', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-store-legacy-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  await store.upsertDevice('device-3', {
    pushToken: 'placeholder', sessions: {}, term: 202601, universityId: 3214
  });
  const data = JSON.parse(await fs.promises.readFile(file, 'utf8'));
  data.devices['device-3'].credentials = store.encrypt(JSON.stringify({
    pushToken: 'legacy-token',
    sessions: { ykt: 'legacy-cookie' },
    utility: { electricityAccount: '', electricityLowThreshold: 20, notifyElectricityLowBalance: true, notifyWaterBill: true }
  }));
  data.devices['device-3'].reminderState = { sent: { good: 1700000000000, bad: 'x', negative: -1 } };
  await fs.promises.writeFile(file, JSON.stringify(data));

  const restored = new DeviceStore(file, key);
  await restored.initialize();
  const device = restored.getDevice('device-3');
  assert.equal(device.pushToken, 'legacy-token');
  assert.equal(device.termStartDate, '');
  assert.equal(device.reminders.dueSoonMinutes, 60);
  assert.equal(device.reminders.classReminderMinutes, 15);
  assert.deepEqual(device.todos, []);
  assert.deepEqual(device.schedule, { schemaVersion: 1, items: [], periods: [] });
  assert.deepEqual(device.localState, { done: [], readAnnouncements: [], starred: [], inMyDay: [] });
  assert.deepEqual(device.reminderState.sent, { good: 1700000000000 });
});


test('相同 Cookie 保留过期通知状态，新 Cookie 上传后重置', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-session-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  const registration = (cookie) => ({
    pushToken: 'token', sessions: { ykt: cookie }, term: 202601, universityId: 3214
  });
  await store.upsertDevice('device', registration('old-cookie'));
  await store.updateDevice('device', (device) => {
    device.sources.ykt.sessionExpired = true;
    device.sources.ykt.sessionExpiryNotifiedAt = 12345;
  });
  await store.upsertDevice('device', registration('old-cookie'));
  assert.equal(store.getDevice('device').sources.ykt.sessionExpired, true);
  assert.equal(store.getDevice('device').sources.ykt.sessionExpiryNotifiedAt, 12345);

  await store.upsertDevice('device', registration('new-cookie'));
  assert.equal(store.getDevice('device').sources.ykt.sessionExpired, false);
  assert.equal(store.getDevice('device').sources.ykt.sessionExpiryNotifiedAt, 0);

  const restored = new DeviceStore(file, key);
  await restored.initialize();
  assert.equal(restored.getDevice('device').sources.ykt.sessionExpired, false);
  assert.equal(restored.getDevice('device').sources.ykt.sessionExpiryNotifiedAt, 0);
});

test('v2 客户端省略 sessions.water 可彻底清除服务端 water 会话', async () => {
  const { validateRegistration } = require('../src/app.cjs');
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-v2-water-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  await store.upsertDevice('device-v2', validateRegistration({
    contractVersion: 2,
    pushToken: 'token',
    sessions: { ykt: 'ykt-cookie', water: 'water-cookie' },
    term: 202601,
    universityId: 3214
  }));
  assert.equal(store.getDevice('device-v2').sessions.water, 'water-cookie');

  await store.upsertDevice('device-v2', validateRegistration({
    contractVersion: 2,
    pushToken: 'token',
    sessions: { ykt: 'ykt-cookie' },
    term: 202601,
    universityId: 3214
  }));
  assert.equal(store.getDevice('device-v2').sessions.water, undefined);

  const restored = new DeviceStore(file, key);
  await restored.initialize();
  assert.equal(restored.getDevice('device-v2').sessions.water, undefined);
});

test('主文件损坏时从 .bak 恢复，持久化失败时回滚内存快照', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-backup-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();
  await store.upsertDevice('d1', { pushToken: 't1', sessions: { ykt: 'c1' }, term: 202601, universityId: 3214 });
  await store.upsertDevice('d1', { pushToken: 't2', sessions: { ykt: 'c2' }, term: 202601, universityId: 3214 });

  await fs.promises.writeFile(file, '{corrupted-json');
  const recovered = new DeviceStore(file, key);
  await recovered.initialize();
  assert.equal(recovered.getDevice('d1').pushToken, 't1');

  recovered.persist = async () => { throw new Error('disk full'); };
  await assert.rejects(() => recovered.upsertDevice('d1', { pushToken: 't3', sessions: {}, term: 202601, universityId: 3214 }), /disk full/);
  assert.equal(recovered.getDevice('d1').pushToken, 't1');
  await assert.rejects(() => recovered.removeDevice('d1'), /disk full/);
  assert.equal(recovered.getDevice('d1').pushToken, 't1');
});

test('AES-256-GCM AAD v2 绑定设备 ID 防篡改，同时兼容旧版 v1 密文与 tokenInvalidatedAt', async () => {
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-aad-'));
  const file = path.join(directory, 'devices.json');
  const key = crypto.randomBytes(32);
  const store = new DeviceStore(file, key);
  await store.initialize();

  // Direct v2 roundtrip & tampered AAD rejection
  const v2 = store.encrypt('{"secret":"ok"}', 'device-A');
  assert.equal(JSON.parse(v2).v, 2);
  assert.equal(store.decrypt(v2, 'device-A'), '{"secret":"ok"}');
  assert.throws(() => store.decrypt(v2, 'device-B'));
  assert.throws(() => store.decrypt(v2, ''), /缺少设备 AAD/);

  // Legacy v1 decrypt without AAD remains backwards-compatible even when device ID is passed
  const v1 = store.encrypt('{"legacy":true}');
  assert.equal(JSON.parse(v1).v, undefined);
  assert.equal(store.decrypt(v1, 'device-A'), '{"legacy":true}');

  // Persisted record binds ciphertext to device ID; moving ciphertext under another ID fails load
  await store.upsertDevice('device-A', {
    pushToken: 'tok-1', sessions: { ykt: 'c1' }, term: 202601, universityId: 3214
  });
  store.mutateDevice('device-A', (d) => { d.tokenInvalidatedAt = 1700000000123; });
  assert.equal(store.status('device-A').tokenInvalidatedAt, 1700000000123);
  await store.flush();

  const reloaded = new DeviceStore(file, key);
  await reloaded.initialize();
  assert.equal(reloaded.getDevice('device-A').tokenInvalidatedAt, 1700000000123);
  assert.equal(reloaded.status('device-A').tokenInvalidatedAt, 1700000000123);

  // Same pushToken preserves tokenInvalidatedAt; fresh pushToken resets it
  await reloaded.upsertDevice('device-A', {
    pushToken: 'tok-1', sessions: { ykt: 'c1' }, term: 202601, universityId: 3214
  });
  assert.equal(reloaded.getDevice('device-A').tokenInvalidatedAt, 1700000000123);
  await reloaded.upsertDevice('device-A', {
    pushToken: 'tok-2', sessions: { ykt: 'c1' }, term: 202601, universityId: 3214
  });
  assert.equal(reloaded.getDevice('device-A').tokenInvalidatedAt, 0);

  // Tampering device ID in persisted JSON causes AAD authentication failure
  const tamperedFile = path.join(directory, 'tampered.json');
  const raw = JSON.parse(await fs.promises.readFile(file, 'utf8'));
  raw.devices['device-B'] = raw.devices['device-A'];
  delete raw.devices['device-A'];
  await fs.promises.writeFile(tamperedFile, JSON.stringify(raw));
  const tamperedStore = new DeviceStore(tamperedFile, key);
  await assert.rejects(() => tamperedStore.initialize());
});
