const test = require('node:test');
const assert = require('node:assert/strict');
const { collectReminders, buildCourseLiveViewPush, chinaTimestamp, dateKey } = require('../src/reminders.cjs');

const MINUTE = 60000;

function makeDevice(overrides = {}) {
  return {
    term: 202601,
    termStartDate: '2026-11-23',
    reminders: {
      notifyOnNewHomework: true,
      notifyDueSoon: true,
      dueSoonMinutes: 30,
      notifyOverdue: true,
      overdueDigestTime: '08:00',
      classReminderMinutes: 15
    },
    todos: [],
    schedule: { schemaVersion: 1, items: [], periods: [] },
    localState: { done: [], readAnnouncements: [], starred: [], inMyDay: [] },
    reminderState: { sent: {} },
    ...overrides
  };
}

function makeTodo(overrides = {}) {
  return { id: 'todo-1', kind: 0, title: '第一章作业', status: 1, dueAt: null, remindAt: null, ...overrides };
}

function makeCourse(overrides = {}) {
  return {
    id: 'c1',
    name: '高等数学',
    teacher: '',
    location: '一教 101',
    weekday: 3,
    startPeriod: 3,
    endPeriod: 3,
    startWeek: 1,
    endWeek: 20,
    weekParity: 0,
    startTime: '10:10',
    endTime: '10:55',
    term: 202601,
    ...overrides
  };
}

function makeSchedule(items, periods) {
  return {
    schemaVersion: 1,
    items,
    periods: periods || [{ period: 3, startTime: '10:10', endTime: '10:55' }]
  };
}

test('中国时区换算和十分钟前瞻窗口的截止提醒', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  assert.equal(new Date(now).toISOString(), '2026-11-25T02:00:00.000Z');

  const due = now + 40 * MINUTE;
  const device = makeDevice({ todos: [makeTodo({ dueAt: due })] });
  const reminders = collectReminders(device, now);
  assert.equal(reminders.length, 1);
  assert.equal(reminders[0].kind, 'todo');
  assert.equal(reminders[0].target, now + 10 * MINUTE);
  assert.equal(reminders[0].id, `todo:todo-1:${now + 10 * MINUTE}`);
  assert.equal(reminders[0].body, '截止：2026-11-25 10:40');

  const later = collectReminders(makeDevice({ todos: [makeTodo({ dueAt: due + MINUTE })] }), now);
  assert.deepEqual(later, []);
});

test('自定义提醒时间优先于截止提前量', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  const remindAt = now + 5 * MINUTE;
  const reminders = collectReminders(makeDevice({
    todos: [makeTodo({ dueAt: now + 3 * 3600000, remindAt })]
  }), now);
  assert.equal(reminders.length, 1);
  assert.equal(reminders[0].target, remindAt);
  assert.equal(reminders[0].id, `todo:todo-1:${remindAt}`);
});

test('截止前提醒可通过 notifyDueSoon 关闭', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  const device = makeDevice({
    reminders: { ...makeDevice().reminders, notifyDueSoon: false },
    todos: [makeTodo({ dueAt: now + 40 * MINUTE })]
  });
  assert.deepEqual(collectReminders(device, now), []);
});

test('已完成、公告、勾选完成和无截止的待办不生成截止提醒', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  const due = now + 40 * MINUTE;
  const device = makeDevice({
    reminders: { ...makeDevice().reminders, notifyOverdue: false },
    todos: [
      makeTodo({ id: 'completed', status: 3, dueAt: due }),
      makeTodo({ id: 'announcement', kind: 1, dueAt: due }),
      makeTodo({ id: 'checked', dueAt: due }),
      makeTodo({ id: 'no-due', dueAt: null })
    ],
    localState: { done: ['checked'], readAnnouncements: [], starred: [], inMyDay: [] }
  });
  assert.deepEqual(collectReminders(device, now), []);
  assert.equal(dateKey(now), '2026-11-25');
});

test('每日逾期摘要按中国时间发送并遵守开关和补发窗口', () => {
  const now = chinaTimestamp(2026, 11, 25, 8, 0);
  const overdueTodo = makeTodo({ id: 'late', dueAt: now - 3600000 });
  const device = makeDevice({ todos: [overdueTodo] });
  const reminders = collectReminders(device, now);
  const digest = reminders.filter((item) => item.kind === 'overdue');
  assert.equal(digest.length, 1);
  assert.equal(digest[0].id, 'overdue:2026-11-25');
  assert.equal(digest[0].body, '当前有 1 项事项已逾期，请及时处理。');

  const disabled = makeDevice({
    reminders: { ...makeDevice().reminders, notifyOverdue: false },
    todos: [overdueTodo]
  });
  assert.deepEqual(collectReminders(disabled, now), []);

  const missed = collectReminders(device, now + 31 * MINUTE);
  assert.deepEqual(missed.filter((item) => item.kind === 'overdue'), []);
});

test('学期首日、周次和单双周决定上课与下课提醒', () => {
  const schedule = makeSchedule([makeCourse()]);
  const monday = chinaTimestamp(2026, 11, 23, 8, 0);
  assert.deepEqual(collectReminders(makeDevice({ schedule }), monday), []);

  const weekOne = chinaTimestamp(2026, 11, 25, 10, 0);
  const first = collectReminders(makeDevice({ schedule }), weekOne);
  assert.deepEqual(first.map((item) => item.kind), ['classStart']);
  assert.equal(first[0].id, 'class:c1:2026-11-25:start');
  assert.equal(first[0].body, '2026-11-25 10:10 上课 · 一教 101');

  const oddOnly = makeSchedule([makeCourse({ weekParity: 1 })]);
  const weekOneOdd = collectReminders(makeDevice({ schedule: oddOnly }), weekOne);
  assert.deepEqual(weekOneOdd.map((item) => item.kind), ['classStart']);

  const weekTwo = chinaTimestamp(2026, 12, 2, 10, 0);
  assert.deepEqual(collectReminders(makeDevice({ schedule: oddOnly }), weekTwo), []);

  const evenOnly = makeSchedule([makeCourse({ weekParity: 2 })]);
  const weekTwoEven = collectReminders(makeDevice({ schedule: evenOnly }), weekTwo);
  assert.deepEqual(weekTwoEven.map((item) => item.kind), ['classStart']);

  const otherTerm = makeSchedule([makeCourse({ term: 202501 })]);
  assert.deepEqual(collectReminders(makeDevice({ schedule: otherTerm }), weekOne), []);
});

test('课前提醒提前量为零时仍生成下课提醒', () => {
  const schedule = makeSchedule([makeCourse()]);
  const rules = { ...makeDevice().reminders, classReminderMinutes: 0 };

  const beforeClass = chinaTimestamp(2026, 11, 25, 10, 5);
  assert.deepEqual(collectReminders(makeDevice({ schedule, reminders: rules }), beforeClass), []);

  const nearEnd = chinaTimestamp(2026, 11, 25, 10, 50);
  const reminders = collectReminders(makeDevice({ schedule, reminders: rules }), nearEnd);
  assert.deepEqual(reminders.map((item) => item.kind), ['classEnd']);
  assert.equal(reminders[0].id, 'class:c1:2026-11-25:end');
  assert.equal(reminders[0].title, '已下课 · 高等数学');
  assert.equal(reminders[0].body, '2026-11-25 10:10–2026-11-25 10:55 已结束，注意休息');
});

test('默认提前量下接近下课时只发下课提醒，窗口外不发送', () => {
  const schedule = makeSchedule([makeCourse()]);
  const nearEnd = chinaTimestamp(2026, 11, 25, 10, 50);
  const reminders = collectReminders(makeDevice({ schedule }), nearEnd);
  assert.deepEqual(reminders.map((item) => item.kind), ['classEnd']);

  const tooEarly = chinaTimestamp(2026, 11, 25, 9, 0);
  assert.deepEqual(collectReminders(makeDevice({ schedule }), tooEarly), []);
});

test('停用节次不生成课程提醒', () => {
  const schedule = makeSchedule([makeCourse()], [{ period: 3, startTime: '00:00', endTime: '00:00' }]);
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  assert.deepEqual(collectReminders(makeDevice({ schedule }), now), []);
});

test('已发送的记录不再生成，相同输入同 now 幂等', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  const todo = makeTodo({ dueAt: now + 40 * MINUTE });
  const device = makeDevice({ todos: [todo] });
  const first = collectReminders(device, now);
  const second = collectReminders(device, now);
  assert.deepEqual(first, second);
  assert.equal(first.length, 1);

  const sentDevice = makeDevice({
    todos: [todo],
    reminderState: { sent: { [first[0].id]: now } }
  });
  assert.deepEqual(collectReminders(sentDevice, now), []);
});

test('开学前假期不生成课程提醒', () => {
  const schedule = makeSchedule([makeCourse({ weekday: 3 })]);
  const beforeTerm = chinaTimestamp(2026, 11, 18, 10, 0);
  const device = makeDevice({ termStartDate: '2026-11-23', schedule });
  assert.deepEqual(collectReminders(device, beforeTerm), []);
});

test('仅有 remindAt 无 dueAt 的待办仍能生成提醒', () => {
  const now = chinaTimestamp(2026, 11, 25, 10, 0);
  const remindAt = now + 5 * MINUTE;
  const device = makeDevice({
    reminders: { ...makeDevice().reminders, notifyOverdue: false },
    todos: [makeTodo({ id: 'custom-only', dueAt: null, remindAt })]
  });
  const reminders = collectReminders(device, now);
  assert.equal(reminders.length, 1);
  assert.equal(reminders[0].id, `todo:custom-only:${remindAt}`);
  assert.equal(reminders[0].body, '提醒：2026-11-25 10:05');
});

test('跨午夜 23:55 在次日 00:05 仍能在补发窗口内触发课程与逾期提醒', () => {
  const schedule = makeSchedule(
    [makeCourse({ weekday: 3, startTime: '23:10', endTime: '23:55' })],
    [{ period: 3, startTime: '23:10', endTime: '23:55' }]
  );
  const afterMidnight = chinaTimestamp(2026, 11, 26, 0, 5);
  const device = makeDevice({
    reminders: { ...makeDevice().reminders, overdueDigestTime: '23:55', classReminderMinutes: 0 },
    todos: [makeTodo({ id: 'late', dueAt: chinaTimestamp(2026, 11, 25, 20, 0) })],
    schedule
  });
  const reminders = collectReminders(device, afterMidnight);
  assert.ok(reminders.some((item) => item.id === 'class:c1:2026-11-25:end'));
  assert.ok(reminders.some((item) => item.id === 'overdue:2026-11-25'));
});

test('buildCourseLiveViewPush 生成三态 LiveViewPayload 并在关闭时返回 null', () => {
  const schedule = makeSchedule([
    makeCourse({ id: 'c1', name: '信号与系统', teacher: '邱杨', location: '六教 M206', startTime: '08:00', endTime: '09:40' }),
    makeCourse({ id: 'c2', name: '高等数学', location: '一教 101', startPeriod: 4, endPeriod: 4, startTime: '10:10', endTime: '11:50' })
  ], [
    { period: 3, startTime: '08:00', endTime: '09:40' },
    { period: 4, startTime: '10:10', endTime: '11:50' }
  ]);

  const disabled = makeDevice({
    reminders: { ...makeDevice().reminders, courseLiveViewEnabled: false },
    schedule
  });
  assert.equal(buildCourseLiveViewPush(disabled, chinaTimestamp(2026, 11, 25, 8, 20)), null);

  const upcomingDevice = makeDevice({ schedule });
  const upcoming = buildCourseLiveViewPush(upcomingDevice, chinaTimestamp(2026, 11, 25, 7, 45));
  assert.ok(upcoming);
  assert.equal(upcoming.phase, 'upcoming');
  assert.equal(upcoming.payload.activityId, 20261125);
  assert.equal(upcoming.payload.event, 'SCHEDULE');
  assert.equal(upcoming.payload.operation, 0);
  assert.equal(upcoming.payload.activityData.notificationData.title, '信号与系统');
  assert.equal(upcoming.payload.activityData.notificationData.extensionData.text, '即将上课');
  assert.equal(upcoming.payload.activityData.notificationData.layoutData.layoutType, 5);
  assert.equal(upcoming.payload.activityData.notificationData.layoutData.additionalText, '邱杨 · 六教 M206');
  assert.equal(upcoming.payload.activityData.capsuleData.backgroundColor, '#FF0A59F7');

  const currentDevice = makeDevice({
    schedule,
    liveViewState: { lastStateKey: upcoming.stateKey, lastVersion: upcoming.payload.version }
  });
  const current = buildCourseLiveViewPush(currentDevice, chinaTimestamp(2026, 11, 25, 8, 20));
  assert.ok(current);
  assert.equal(current.phase, 'current');
  assert.equal(current.payload.operation, 1);
  assert.equal(current.payload.activityData.notificationData.extensionData.text, '08:00-09:40');
  assert.equal(current.payload.activityData.notificationData.layoutData.lineType, 2);
  assert.equal(current.payload.activityData.notificationData.layoutData.indicatorType, 0);
  assert.equal(current.payload.activityData.notificationData.layoutData.indicatorIcon, undefined);
  assert.deepEqual(current.payload.activityData.notificationData.layoutData.nodeIcons, ['course_node_empty.png', 'course_node_empty.png']);
  assert.equal(current.payload.activityData.capsuleData.backgroundColor, '#FF0B8A5E');
  assert.equal(current.payload.activityData.externalData.backgroundColor, '#EEF8F4');

  const after = buildCourseLiveViewPush(currentDevice, chinaTimestamp(2026, 11, 25, 9, 45));
  assert.ok(after);
  assert.equal(after.phase, 'after');
  assert.equal(after.payload.operation, 2);
  assert.equal(after.payload.activityData.notificationData.title, '已下课 · 信号与系统');
  assert.equal(after.payload.activityData.notificationData.extensionData.text, '下节 10:10');
  assert.equal(after.payload.activityData.notificationData.layoutData.indicatorType, 0);
  assert.equal(after.payload.activityData.notificationData.layoutData.indicatorIcon, undefined);
  assert.deepEqual(after.payload.activityData.notificationData.layoutData.nodeIcons, ['course_node_empty.png', 'course_node_empty.png']);
});
