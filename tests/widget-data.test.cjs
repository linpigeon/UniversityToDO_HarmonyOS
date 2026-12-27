require('../tools/test-runtime.cjs');
const fs = require('fs');
const path = require('path');
const Module = require('module');
const assert = require('assert');

const originalLoad = Module._load;
Module._load = function (name, ...args) {
  if (name.startsWith('@kit.')) {
    return {};
  }
  return originalLoad.call(this, name, ...args);
};

const { WidgetData } = require('../entry/src/main/ets/form/WidgetData.ets');
const { AppSettings, LocalState } = require('../entry/src/main/ets/model/AppSettings.ets');
const { TodoItem, TodoKind, TodoPriority, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');
const { defaultPeriods, ScheduleFile, ScheduleItem } = require('../entry/src/main/ets/model/Schedule.ets');
const { coursePaletteFor } = require('../entry/src/main/ets/service/CourseColor.ets');
const { formatDateTime } = require('../entry/src/main/ets/common/DateUtils.ets');

const ROOT = path.resolve(__dirname, '..');

function makeTodo(overrides) {
  const item = new TodoItem();
  item.id = overrides.id || 'todo-1';
  item.kind = overrides.kind !== undefined ? overrides.kind : TodoKind.Homework;
  item.title = overrides.title || '作业';
  item.courseName = overrides.courseName !== undefined ? overrides.courseName : '高等数学';
  item.dueAt = overrides.dueAt !== undefined ? overrides.dueAt : null;
  item.publishedAt = overrides.publishedAt !== undefined ? overrides.publishedAt : null;
  item.status = overrides.status !== undefined ? overrides.status : TodoStatus.NotStarted;
  item.priority = overrides.priority !== undefined ? overrides.priority : TodoPriority.Normal;
  return item;
}

function makeDatabase({ settings, local, cacheItems = [], manualItems = [], scheduleItems = [] }) {
  const schedule = new ScheduleFile();
  schedule.items = scheduleItems;
  schedule.periods = defaultPeriods();
  let currentLocal = local;
  return {
    loadSettings: () => settings,
    loadLocalState: () => currentLocal,
    saveLocalState: async (nextLocal) => {
      currentLocal = LocalState.from(nextLocal);
    },
    loadCache: () => ({ items: cacheItems }),
    loadManualTodos: () => manualItems,
    loadSchedule: () => schedule
  };
}

function withFixedNow(fixedDate, fn) {
  const RealDate = global.Date;
  const fixedMs = fixedDate.getTime();
  class MockDate extends RealDate {
    constructor(...args) {
      if (args.length === 0) {
        super(fixedMs);
      } else {
        super(...args);
      }
    }
    static now() {
      return fixedMs;
    }
  }
  global.Date = MockDate;
  try {
    return fn();
  } finally {
    global.Date = RealDate;
  }
}

// 1. dateLabel & weekLabel
assert.strictEqual(WidgetData.dateLabel(new Date(2026, 11, 14, 9, 0)), '12月14日 周一');
assert.strictEqual(WidgetData.dateLabel(new Date(2026, 11, 13, 9, 0)), '12月13日 周日');

const settingsWithTerm = new AppSettings();
settingsWithTerm.termStartDate = '2026-09-07';
settingsWithTerm.term = 202601;
const emptySettings = new AppSettings();
emptySettings.termStartDate = '';

const dbWeek = makeDatabase({ settings: settingsWithTerm, local: new LocalState() });
const dbNoWeek = makeDatabase({ settings: emptySettings, local: new LocalState() });
assert.strictEqual(WidgetData.weekLabel(dbWeek, new Date(2026, 8, 14)), '第2周');
assert.strictEqual(WidgetData.weekLabel(dbWeek, new Date(2026, 8, 6)), '');
assert.strictEqual(WidgetData.weekLabel(dbNoWeek, new Date(2026, 8, 14)), '');

// 2. todoSummary: count, overdueCount, slice(0, 6), source, accent, detail
const nowMs = new Date(2026, 8, 14, 12, 0, 0).getTime();
const past1 = nowMs - 3600000;
const past2 = nowMs - 7200000;
const past3 = nowMs - 10800000;
const future1 = nowMs + 3600000;
const future2 = nowMs + 7200000;

const localState = new LocalState();
localState.starred = ['hw-cx-2'];
localState.readAnnouncements = ['notice-read'];
localState.inMyDay = ['custom-nodue'];

const cacheItems = [
  makeTodo({ id: 'hw-ykt-1', title: '雨课堂逾期', courseName: '线性代数', dueAt: past1 }),
  makeTodo({ id: 'hw-cx-2', title: '学习通加急', courseName: '大学物理', dueAt: future1, priority: TodoPriority.Urgent }),
  makeTodo({ id: 'hw-pg-3', title: '批改网作文', courseName: '大学英语', dueAt: future2 }),
  makeTodo({ id: 'hw-cx-4', title: '学习通普通', courseName: '数据结构', dueAt: future2 + 1000 }),
  makeTodo({ id: 'hw-ykt-5', title: '雨课堂普通', courseName: '操作系统', dueAt: future2 + 2000 }),
  makeTodo({ id: 'hw-ykt-6', title: '第6条任务', courseName: '计算机网络', dueAt: future2 + 3000 }),
  makeTodo({ id: 'hw-ykt-7', title: '第7条任务', courseName: '离散数学', dueAt: future2 + 4000 }),
  makeTodo({ id: 'notice-unread', kind: TodoKind.Announcement, title: '未读公告', courseName: '信号与系统', publishedAt: nowMs }),
  makeTodo({ id: 'notice-read', kind: TodoKind.Announcement, title: '已读公告', courseName: '', publishedAt: nowMs - 1000 })
];
const manualItems = [
  makeTodo({ id: 'custom-overdue', kind: TodoKind.Custom, title: '自建逾期', courseName: '', dueAt: past2 }),
  makeTodo({ id: 'custom-nodue', kind: TodoKind.Custom, title: '自建无截止', courseName: '', dueAt: null }),
  makeTodo({ id: 'hw-ykt-8', kind: TodoKind.Homework, title: '逾期排序后仍计总数', courseName: '概率论', dueAt: past3 })
];

const todoDb = makeDatabase({
  settings: settingsWithTerm,
  local: localState,
  cacheItems,
  manualItems
});

withFixedNow(new Date(nowMs), () => {
  const plannedSummary = WidgetData.todoSummary(todoDb, 'planned', false);
  assert.strictEqual(plannedSummary.totalCount, 9);
  assert.strictEqual(plannedSummary.overdueCount, 3);
  assert.strictEqual(plannedSummary.rows.length, 6);

  // Earliest dueAt is past3 (hw-ykt-8)
  assert.strictEqual(plannedSummary.rows[0].id, 'hw-ykt-8');
  assert.strictEqual(plannedSummary.rows[0].overdue, true);
  assert.strictEqual(plannedSummary.rows[0].source, '雨课堂');
  assert.strictEqual(plannedSummary.rows[0].accent, '#C42B1C');
  assert.strictEqual(plannedSummary.rows[0].detail, `已逾期 · ${formatDateTime(past3)}`);

  const cxRow = plannedSummary.rows.find((r) => r.id === 'hw-cx-2');
  assert.ok(cxRow);
  assert.strictEqual(cxRow.source, '学习通');
  assert.strictEqual(cxRow.starred, true);
  assert.strictEqual(cxRow.urgent, true);
  assert.strictEqual(cxRow.overdue, false);
  assert.strictEqual(cxRow.unread, false);
  assert.strictEqual(cxRow.accent, '#B8620A');

  const pgRow = plannedSummary.rows.find((r) => r.id === 'hw-pg-3');
  assert.ok(pgRow);
  assert.strictEqual(pgRow.source, '批改网');
  assert.strictEqual(pgRow.accent, '#085E4C');

  const cxNormalDark = WidgetData.todoSummary(todoDb, 'planned', true).rows.find((r) => r.id === 'hw-cx-4');
  assert.ok(cxNormalDark);
  assert.strictEqual(cxNormalDark.accent, '#C79EFF');

  // todoRows compatibility
  assert.strictEqual(WidgetData.todoRows(todoDb, 'planned', false).length, 6);

  // MyDay includes no-due item in inMyDay
  const myDayLocal = new LocalState();
  myDayLocal.inMyDay = ['custom-nodue'];
  const myDayDb = makeDatabase({
    settings: settingsWithTerm,
    local: myDayLocal,
    manualItems: [
      makeTodo({ id: 'custom-nodue', kind: TodoKind.Custom, title: '自建无截止', courseName: '', dueAt: null })
    ]
  });
  const myDaySummary = WidgetData.todoSummary(myDayDb, 'myday', true);
  const customNoDue = myDaySummary.rows.find((r) => r.id === 'custom-nodue');
  assert.ok(customNoDue);
  assert.strictEqual(customNoDue.source, '自建');
  assert.strictEqual(customNoDue.detail, '无截止时间');

  // Announcement tab
  const annSummary = WidgetData.todoSummary(todoDb, 'announcement', false);
  assert.strictEqual(annSummary.totalCount, 2);
  assert.strictEqual(annSummary.overdueCount, 0);
  assert.strictEqual(annSummary.rows[0].id, 'notice-unread');
  assert.strictEqual(annSummary.rows[0].unread, true);
  assert.strictEqual(annSummary.rows[0].detail, '信号与系统');
  assert.strictEqual(annSummary.rows[0].accent, '#085E4C');
  assert.strictEqual(annSummary.rows[1].id, 'notice-read');
  assert.strictEqual(annSummary.rows[1].unread, false);
  assert.strictEqual(annSummary.rows[1].detail, '课程公告');

  // Manually checked homework is excluded from WidgetData.todos even when hideLocallyDone === false
  const hideOffSettings = new AppSettings();
  hideOffSettings.termStartDate = '2026-09-07';
  hideOffSettings.term = 202601;
  hideOffSettings.hideLocallyDone = false;
  const doneHwLocal = new LocalState();
  doneHwLocal.done = ['hw-done-local'];
  const doneHwDb = makeDatabase({
    settings: hideOffSettings,
    local: doneHwLocal,
    cacheItems: [
      makeTodo({ id: 'hw-done-local', title: '手动勾掉的作业', dueAt: future1 }),
      makeTodo({ id: 'hw-pending', title: '未完成作业', dueAt: future2 })
    ]
  });
  const activePlanned = WidgetData.todos(doneHwDb, 'planned');
  assert.deepStrictEqual(activePlanned.map((t) => t.id), ['hw-pending']);
  const activeMyDay = WidgetData.todos(doneHwDb, 'myday');
  assert.strictEqual(activeMyDay.some((t) => t.id === 'hw-done-local'), false);
});

// 3. upcoming: ongoing, soon, later, teacher, accent
const fixedMonday = new Date(2026, 8, 7, 9, 30, 0);
const pastCourse = Object.assign(new ScheduleItem(), {
  id: 's-past', name: '早课', teacher: '王老师', location: 'A101',
  weekday: 1, startPeriod: 1, endPeriod: 1, startWeek: 1, endWeek: 16,
  term: 202601
});
const ongoingCourse = Object.assign(new ScheduleItem(), {
  id: 's-now', name: '信号与系统', teacher: '邱老师', location: '六教 M206',
  weekday: 1, startPeriod: 2, endPeriod: 2, startWeek: 1, endWeek: 16,
  term: 202601
});
const soonCourse = Object.assign(new ScheduleItem(), {
  id: 's-soon', name: '数字逻辑', teacher: '李老师', location: 'B202',
  weekday: 1, startPeriod: 3, endPeriod: 4, startWeek: 1, endWeek: 16,
  term: 202601
});
const laterCourse = Object.assign(new ScheduleItem(), {
  id: 's-later', name: '软件工程', teacher: '', location: 'C303',
  weekday: 1, startPeriod: 5, endPeriod: 6, startWeek: 1, endWeek: 16,
  term: 202601
});

const scheduleDb = makeDatabase({
  settings: settingsWithTerm,
  local: new LocalState(),
  scheduleItems: [pastCourse, ongoingCourse, soonCourse, laterCourse]
});

withFixedNow(fixedMonday, () => {
  const lightSessions = WidgetData.upcoming(scheduleDb, false);
  assert.strictEqual(lightSessions.length, 3);

  assert.strictEqual(lightSessions[0].scheduleItemId, 's-now');
  assert.strictEqual(lightSessions[0].ongoing, true);
  assert.strictEqual(lightSessions[0].soon, false);
  assert.strictEqual(lightSessions[0].status, '进行中');
  assert.strictEqual(lightSessions[0].teacher, '邱老师');
  assert.strictEqual(lightSessions[0].accent, coursePaletteFor('信号与系统', false).accent);

  assert.strictEqual(lightSessions[1].scheduleItemId, 's-soon');
  assert.strictEqual(lightSessions[1].ongoing, false);
  assert.strictEqual(lightSessions[1].soon, true);
  assert.strictEqual(lightSessions[1].status, '30 分钟后');

  assert.strictEqual(lightSessions[2].scheduleItemId, 's-later');
  assert.strictEqual(lightSessions[2].ongoing, false);
  assert.strictEqual(lightSessions[2].soon, false);
  assert.strictEqual(lightSessions[2].status, '今日后续');

  const darkSessions = WidgetData.upcoming(scheduleDb, true);
  assert.strictEqual(darkSessions[0].accent, coursePaletteFor('信号与系统', true).accent);
});

// 4. Static compliance checks
function collectFiles(dir, ext) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...collectFiles(full, ext));
    } else if (entry.name.endsWith(ext)) {
      out.push(full);
    }
  }
  return out;
}

const cardPaths = [
  'entry/src/main/ets/form/pages/CourseWidgetCard.ets',
  'entry/src/main/ets/form/pages/TodoWidgetCard.ets'
];
for (const rel of cardPaths) {
  const src = fs.readFileSync(path.join(ROOT, rel), 'utf8');
  for (const forbidden of ['@kit.', 'WidgetData', 'AppDatabase', 'CourseColor', 'Theme', 'FormLink', 'getFormRect', 'SymbolGlyph', 'Scroll(']) {
    assert.ok(!src.includes(forbidden), `${rel} must not contain ${forbidden}`);
  }
  assert.ok(src.includes('List(') && src.includes('ListItem('), `${rel} must use inline List and ListItem`);
  const builderMatches = [...src.matchAll(/@Builder[\s\S]*?\n\s*\}/g)];
  for (const match of builderMatches) {
    assert.ok(!match[0].includes('ListItem('), `${rel} @Builder must not return ListItem`);
  }
}

const allEtsFiles = collectFiles(path.join(ROOT, 'entry/src/main/ets'), '.ets');
for (const file of allEtsFiles) {
  const src = fs.readFileSync(file, 'utf8');
  assert.ok(!src.includes('getFormRect'), `${file} must not reference getFormRect`);
  assert.ok(!src.includes('FormLink'), `${file} must not reference FormLink`);
}

const moduleJson = JSON.parse(fs.readFileSync(path.join(ROOT, 'entry/src/main/module.json5'), 'utf8'));
const formAbilities = (moduleJson.module.extensionAbilities || []).filter((item) => item.type === 'form');
assert.strictEqual(formAbilities.length, 1);
assert.strictEqual(formAbilities[0].name, 'UniversityFormAbility');

const obfRules = fs.readFileSync(path.join(ROOT, 'entry/obfuscation-rules.txt'), 'utf8');
for (const prop of [
  'sessions', 'scheduleItemId', 'ongoing', 'soon', 'accent',
  'overdue', 'urgent', 'starred', 'unread', 'dateLabel',
  'weekLabel', 'totalCount', 'overdueCount', 'todoId'
]) {
  assert.ok(new RegExp(`^${prop}$`, 'm').test(obfRules), `obfuscation-rules.txt missing ${prop}`);
}

const todoWidgetCardSrc = fs.readFileSync(path.join(ROOT, 'entry/src/main/ets/form/pages/TodoWidgetCard.ets'), 'utf8');
assert.ok(todoWidgetCardSrc.includes('toggleDone'), 'TodoWidgetCard.ets must trigger toggleDone');
assert.ok(todoWidgetCardSrc.includes('postCardAction'), 'TodoWidgetCard.ets must use postCardAction');

(async () => {
  // 5. WidgetData.toggleTodoDone: check/uncheck homework, reject platform-completed, toggle announcement read
  const toggleLocal = new LocalState();
  toggleLocal.inMyDay = ['hw-toggle-1'];
  const toggleDb = makeDatabase({
    settings: settingsWithTerm,
    local: toggleLocal,
    cacheItems: [
      makeTodo({ id: 'hw-toggle-1', title: '待勾选作业', dueAt: future1 }),
      makeTodo({ id: 'hw-platform-done', title: '平台已完成', dueAt: future1, status: TodoStatus.Completed }),
      makeTodo({ id: 'ann-toggle-1', kind: TodoKind.Announcement, title: '测试公告', publishedAt: nowMs })
    ],
    manualItems: [
      makeTodo({ id: 'custom-toggle-1', kind: TodoKind.Custom, title: '自建待办', dueAt: future2 })
    ]
  });

  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, '   ', 'myday'), false);
  assert.strictEqual(WidgetData.todos(toggleDb, 'myday').some((t) => t.id === 'hw-toggle-1'), true);
  assert.strictEqual(WidgetData.todos(toggleDb, 'planned').some((t) => t.id === 'hw-toggle-1'), true);

  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'hw-toggle-1', 'myday'), true);
  assert.strictEqual(toggleDb.loadLocalState().done.includes('hw-toggle-1'), true);
  assert.strictEqual(WidgetData.todos(toggleDb, 'myday').some((t) => t.id === 'hw-toggle-1'), false);
  assert.strictEqual(WidgetData.todos(toggleDb, 'planned').some((t) => t.id === 'hw-toggle-1'), false);

  // Toggle again unchecks
  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'hw-toggle-1', 'myday'), true);
  assert.strictEqual(toggleDb.loadLocalState().done.includes('hw-toggle-1'), false);
  assert.strictEqual(WidgetData.todos(toggleDb, 'myday').some((t) => t.id === 'hw-toggle-1'), true);

  // Manual todo check
  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'custom-toggle-1', 'planned'), true);
  assert.strictEqual(toggleDb.loadLocalState().done.includes('custom-toggle-1'), true);

  // Platform-completed item returns false and leaves local_state unchanged
  const beforeDone = toggleDb.loadLocalState().done.slice();
  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'hw-platform-done', 'planned'), false);
  assert.deepStrictEqual(toggleDb.loadLocalState().done, beforeDone);

  // Announcement tab toggles readAnnouncements
  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'ann-toggle-1', 'announcement'), true);
  assert.strictEqual(toggleDb.loadLocalState().readAnnouncements.includes('ann-toggle-1'), true);
  assert.strictEqual(await WidgetData.toggleTodoDone(toggleDb, 'ann-toggle-1', 'announcement'), true);
  assert.strictEqual(toggleDb.loadLocalState().readAnnouncements.includes('ann-toggle-1'), false);

  console.log('桌面小组件数据摘要、课程状态与静态合规测试通过');
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
