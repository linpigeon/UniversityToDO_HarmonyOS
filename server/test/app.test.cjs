const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp, validateRegistration } = require('../src/app.cjs');

const BASE = { pushToken: 'token', sessions: {}, term: 202601, universityId: 3214 };

test('注册校验接受五平台会话和有效参数', () => {
  const value = validateRegistration({
    pushToken: 'token', sessions: { ykt: 'cookie', jw: 'jw-cookie', unknown: 'ignored' }, term: 202601, universityId: 3214
  });
  assert.deepEqual(value.sessions, { ykt: 'cookie', jw: 'jw-cookie' });
  assert.throws(() => validateRegistration({ pushToken: '', sessions: {}, term: 202601, universityId: 3214 }), /pushToken/);
  assert.throws(() => validateRegistration({ pushToken: 'token', sessions: {}, term: -1, universityId: 3214 }), /学期/);
  const autoDetectUni = validateRegistration({ pushToken: 'token', sessions: {}, term: 202601, universityId: 0 });
  assert.equal(autoDetectUni.universityId, 0);
  assert.throws(() => validateRegistration({ pushToken: 'token', sessions: {}, term: 202601, universityId: -1 }), /学校/);
  const utility = validateRegistration({
    pushToken: 'token',
    sessions: { water: 'water-cookie' },
    utility: { electricityAccount: 'student-1', electricityLowThreshold: 15, notifyElectricityLowBalance: true, notifyWaterBill: true },
    term: 202601,
    universityId: 3214
  });
  assert.deepEqual(utility.sessions, { water: 'water-cookie' });
  assert.equal(utility.utility.electricityLowThreshold, 15);
  assert.throws(() => validateRegistration({
    pushToken: 'token', sessions: {}, utility: { electricityLowThreshold: -1 }, term: 202601, universityId: 3214
  }), /阈值/);
});

test('v2 注册返回调度数据、学期开始日期和契约版本', () => {
  const value = validateRegistration({
    ...BASE,
    contractVersion: 2,
    termStartDate: ' 2026-09-01 ',
    reminders: { notifyOnNewHomework: false, dueSoonMinutes: 30, classReminderMinutes: 10, notifyOverdue: false },
    todos: [{ id: 'todo-1', kind: 2, title: '交材料', status: 1, dueAt: 1760000000000, remindAt: null, tags: ['材料'] }],
    schedule: {
      schemaVersion: 1,
      items: [{
        id: 'c1', name: '高等数学', teacher: '张老师', location: '一教 101', weekday: 3,
        startPeriod: 3, endPeriod: 4, startWeek: 1, endWeek: 16, weekParity: 2,
        startTime: '10:10', endTime: '11:45', term: 202601
      }],
      periods: [{ period: 3, startTime: '10:10', endTime: '10:55' }]
    },
    localState: { done: ['todo-1'], readAnnouncements: [], starred: ['a'], inMyDay: [] }
  });
  assert.equal(value.contractVersion, 2);
  assert.equal(value.termStartDate, '2026-09-01');
  assert.equal(value.reminders.notifyOnNewHomework, false);
  assert.equal(value.reminders.dueSoonMinutes, 30);
  assert.equal(value.reminders.classReminderMinutes, 10);
  assert.equal(value.reminders.overdueDigestTime, '08:00');
  assert.equal(value.todos[0].title, '交材料');
  assert.deepEqual(value.todos[0].tags, ['材料']);
  assert.equal(value.schedule.items[0].name, '高等数学');
  assert.equal(value.schedule.items[0].weekParity, 2);
  assert.equal(value.schedule.periods[0].startTime, '10:10');
  assert.deepEqual(value.localState.done, ['todo-1']);

  const legacy = validateRegistration({ ...BASE, sessions: { chaoxing: 'cookie' } });
  assert.equal(legacy.contractVersion, 1);
  assert.equal(legacy.termStartDate, undefined);
  assert.equal(legacy.todos, undefined);
  assert.equal(legacy.schedule, undefined);
  assert.equal(legacy.localState, undefined);
  assert.equal(legacy.reminders, undefined);

  const emptyRules = validateRegistration({ ...BASE, reminders: {} });
  assert.equal(emptyRules.reminders.dueSoonMinutes, 60);
  assert.equal(emptyRules.reminders.classReminderMinutes, 15);
});

test('非法学期开始日期、待办、课表和完成状态返回 400', () => {
  assert.throws(() => validateRegistration({ ...BASE, termStartDate: '2026-13-01' }), /学期开始日期/);
  assert.throws(() => validateRegistration({ ...BASE, termStartDate: '2026-02-30' }), /学期开始日期/);
  assert.throws(() => validateRegistration({ ...BASE, termStartDate: '2026/09/01' }), /学期开始日期/);
  assert.equal(validateRegistration({ ...BASE, termStartDate: 20260901 }).termStartDate, '');

  assert.throws(() => validateRegistration({ ...BASE, todos: [{ id: 'todo-1' }] }), /待办/);
  assert.throws(() => validateRegistration({ ...BASE, todos: [{ id: 'todo-1', title: '交材料', dueAt: 'soon' }] }), /待办/);
  assert.throws(() => validateRegistration({ ...BASE, todos: [{ id: 'todo-1', title: '交材料', tags: [1] }] }), /待办/);
  assert.throws(() => validateRegistration({ ...BASE, todos: [{ id: '', title: '交材料' }] }), /待办/);
  assert.throws(() => validateRegistration({ ...BASE, todos: new Array(2001).fill({ id: 'a', title: 'b' }) }), /待办/);

  const validItem = {
    id: 'c1', name: '高等数学', weekday: 3, startPeriod: 3, endPeriod: 4,
    startWeek: 1, endWeek: 16, weekParity: 0, startTime: '10:10', endTime: '11:45', term: 202601
  };
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, weekday: 0 }], periods: [] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, startTime: '25:00' }], periods: [] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, endWeek: 61 }], periods: [] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, weekParity: 3 }], periods: [] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [validItem], periods: [{ period: 0, startTime: '08:00', endTime: '08:45' }] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, weekday: Number.NaN }], periods: [] }
  }), /课表/);

  assert.throws(() => validateRegistration({ ...BASE, localState: { done: [1] } }), /完成状态/);
  assert.throws(() => validateRegistration({ ...BASE, localState: { done: ['x'.repeat(513)] } }), /完成状态/);
  assert.throws(() => validateRegistration({
    ...BASE, localState: { done: new Array(10001).fill('a') }
  }), /完成状态/);
});

test('HTTP 接口要求鉴权，注册、状态和删除可端到端工作', async (t) => {
  const devices = new Map();
  const store = {
    upsertDevice: async (id, value) => devices.set(id, value),
    status: (id) => devices.has(id) ? { id, sources: {} } : null,
    removeDevice: async (id) => devices.delete(id)
  };
  const server = createApp({ store, poller: { pollDevice: async (id) => ({ id }) }, apiKey: 'a'.repeat(32) });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  assert.equal((await fetch(`${base}/healthz`)).status, 200);
  assert.equal((await fetch(`${base}/v1/devices/device`)).status, 401);
  const headers = { Authorization: `Bearer ${'a'.repeat(32)}`, 'Content-Type': 'application/json' };
  const registration = {
    contractVersion: 2, pushToken: 'token', sessions: { pigai: 'cookie', jw: 'jw-cookie' },
    term: 202601, universityId: 3214, termStartDate: '2026-09-01',
    reminders: { notifyDueSoon: false },
    todos: [{ id: 'todo-1', title: '交材料', kind: 2 }],
    schedule: { items: [], periods: [] },
    localState: { done: ['todo-1'] }
  };
  assert.equal((await fetch(`${base}/v1/devices/device`, { method: 'PUT', headers, body: JSON.stringify(registration) })).status, 200);
  assert.equal(devices.get('device').termStartDate, '2026-09-01');
  assert.equal(devices.get('device').reminders.notifyDueSoon, false);
  assert.equal(devices.get('device').todos[0].title, '交材料');
  assert.equal(devices.get('device').sessions.jw, 'jw-cookie');

  const large = { ...registration, todos: [{ id: 'big', title: '大待办', note: 'x'.repeat(300 * 1024) }] };
  assert.equal((await fetch(`${base}/v1/devices/device`, { method: 'PUT', headers, body: JSON.stringify(large) })).status, 200);

  const status = await fetch(`${base}/v1/devices/device`, { headers });
  assert.equal(status.status, 200);
  assert.equal(JSON.stringify(await status.json()).includes('cookie'), false);
  assert.equal((await fetch(`${base}/v1/devices/device/poll`, { method: 'POST', headers })).status, 200);
  assert.equal((await fetch(`${base}/v1/devices/device`, { method: 'DELETE', headers })).status, 200);
  assert.equal((await fetch(`${base}/v1/devices/device`, { headers })).status, 404);
});

test('旧客户端 v1 注册不覆盖服务端已有课表、待办与提醒规则', async () => {
  const fs = require('node:fs');
  const os = require('node:os');
  const path = require('node:path');
  const crypto = require('node:crypto');
  const { DeviceStore } = require('../src/store.cjs');
  const directory = await fs.promises.mkdtemp(path.join(os.tmpdir(), 'university-app-'));
  const store = new DeviceStore(path.join(directory, 'devices.json'), crypto.randomBytes(32));
  await store.initialize();
  await store.upsertDevice('device', validateRegistration({
    ...BASE,
    contractVersion: 2,
    termStartDate: '2026-09-01',
    reminders: { dueSoonMinutes: 45 },
    todos: [{ id: 'todo-1', title: '交材料', kind: 2 }],
    schedule: { items: [], periods: [] },
    localState: { done: ['todo-1'] }
  }));
  await store.upsertDevice('device', validateRegistration({ ...BASE, sessions: { ykt: 'cookie' } }));
  const device = store.getDevice('device');
  assert.equal(device.termStartDate, '2026-09-01');
  assert.equal(device.reminders.dueSoonMinutes, 45);
  assert.equal(device.todos[0].title, '交材料');
  assert.deepEqual(device.localState.done, ['todo-1']);
});

test('校验提醒非对象、课表区间反转、term=0 规范化与鉴权定长摘要', () => {
  const { authorized } = require('../src/app.cjs');
  assert.throws(() => validateRegistration({ ...BASE, reminders: null }), /提醒配置/);
  assert.throws(() => validateRegistration({ ...BASE, reminders: [] }), /提醒配置/);
  assert.throws(() => validateRegistration({ ...BASE, reminders: 'invalid' }), /提醒配置/);

  const validItem = {
    id: 'c1', name: '高等数学', weekday: 3, startPeriod: 3, endPeriod: 4,
    startWeek: 1, endWeek: 16, weekParity: 0, startTime: '10:10', endTime: '11:45', term: 0
  };
  const parsed = validateRegistration({ ...BASE, schedule: { items: [validItem], periods: [] } });
  assert.equal(parsed.contractVersion, 2);
  assert.equal(parsed.schedule.items[0].term, 0);

  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, startPeriod: 5, endPeriod: 4 }], periods: [] }
  }), /课表/);
  assert.throws(() => validateRegistration({
    ...BASE, schedule: { items: [{ ...validItem, startWeek: 8, endWeek: 6 }], periods: [] }
  }), /课表/);

  assert.equal(authorized({ headers: { authorization: 'Bearer short' } }, 'very-long-api-key'), false);
  assert.equal(authorized({ headers: { authorization: 'Bearer right-key' } }, 'right-key'), true);
});

test('可选 deviceKeys 按设备隔离鉴权，未指定设备回退全局 apiKey', async (t) => {
  const devices = new Map();
  const store = {
    upsertDevice: async (id, value) => devices.set(id, value),
    status: (id) => devices.has(id) ? { id, sources: {} } : null,
    removeDevice: async (id) => devices.delete(id)
  };
  const globalKey = 'g'.repeat(32);
  const keyA = 'a'.repeat(32);
  const keyB = 'b'.repeat(32);
  const server = createApp({
    store,
    poller: { pollDevice: async (id) => ({ id }) },
    apiKey: globalKey,
    deviceKeys: new Map([['dev-a', keyA], ['dev-b', keyB]])
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  const body = JSON.stringify(BASE);

  // dev-a rejects global key and dev-b key, accepts keyA
  assert.equal((await fetch(`${base}/v1/devices/dev-a`, {
    method: 'PUT', headers: { Authorization: `Bearer ${globalKey}`, 'Content-Type': 'application/json' }, body
  })).status, 401);
  assert.equal((await fetch(`${base}/v1/devices/dev-a`, {
    method: 'PUT', headers: { Authorization: `Bearer ${keyB}`, 'Content-Type': 'application/json' }, body
  })).status, 401);
  assert.equal((await fetch(`${base}/v1/devices/dev-a`, {
    method: 'PUT', headers: { Authorization: `Bearer ${keyA}`, 'Content-Type': 'application/json' }, body
  })).status, 200);

  // Unlisted dev-c falls back to globalKey
  assert.equal((await fetch(`${base}/v1/devices/dev-c`, {
    method: 'PUT', headers: { Authorization: `Bearer ${keyA}`, 'Content-Type': 'application/json' }, body
  })).status, 401);
  assert.equal((await fetch(`${base}/v1/devices/dev-c`, {
    method: 'PUT', headers: { Authorization: `Bearer ${globalKey}`, 'Content-Type': 'application/json' }, body
  })).status, 200);
});
