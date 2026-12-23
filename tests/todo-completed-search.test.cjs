require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');

global.Observed = () => {};

const originalLoad = Module._load;
Module._load = function (name, ...args) {
  if (name.startsWith('@kit.') || name.startsWith('@ohos.')) {
    return {
      default: {},
      bundleManager: {},
      notificationManager: {},
      fileIo: {},
      fileUri: {},
      pasteboard: {},
      BusinessError: Error,
      common: {}
    };
  }
  return originalLoad.call(this, name, ...args);
};

const { AppStore } = require('../entry/src/main/ets/viewmodel/AppStore.ets');
const { WidgetData } = require('../entry/src/main/ets/form/WidgetData.ets');
const { AppSettings, LocalState } = require('../entry/src/main/ets/model/AppSettings.ets');
const { TodoItem, TodoKind, TodoPriority, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');

function makeTodo(overrides) {
  const item = new TodoItem();
  item.id = overrides.id;
  item.kind = overrides.kind !== undefined ? overrides.kind : TodoKind.Homework;
  item.title = overrides.title || overrides.id;
  item.courseName = overrides.courseName || '高等数学';
  item.subject = overrides.subject || '';
  item.dueAt = overrides.dueAt !== undefined ? overrides.dueAt : null;
  item.publishedAt = overrides.publishedAt !== undefined ? overrides.publishedAt : null;
  item.status = overrides.status !== undefined ? overrides.status : TodoStatus.NotStarted;
  item.priority = overrides.priority !== undefined ? overrides.priority : TodoPriority.Normal;
  item.note = overrides.note || '';
  item.tags = overrides.tags || [];
  return item;
}

function createStore({ items, done = [], readAnnouncements = [], inMyDay = [], hideLocallyDone = false }) {
  const store = new AppStore();
  store.settings = new AppSettings();
  store.settings.hideLocallyDone = hideLocallyDone;
  store.localState = new LocalState();
  store.localState.done = done.slice();
  store.localState.readAnnouncements = readAnnouncements.slice();
  store.localState.inMyDay = inMyDay.slice();
  store.todos = items;
  store.database = {
    saveLocalState: async (next) => {
      store.localState = next;
    },
    saveCloudSyncState: async () => {},
    saveSettings: async () => {}
  };
  store.refreshReminders = async () => '';
  return store;
}

async function run() {
  const now = Date.now();
  const pastDue = now - 3600 * 1000;
  const soonDue = now + 2 * 3600 * 1000;
  const laterDue = now + 24 * 3600 * 1000;
  const futureDue = now + 3 * 24 * 3600 * 1000;

  const hwPlatformDone = makeTodo({
    id: 'hw-ykt-platform-done',
    kind: TodoKind.Homework,
    title: '高数平台已完成作业',
    dueAt: pastDue,
    status: TodoStatus.Completed
  });
  const hwManualDone = makeTodo({
    id: 'hw-cx-manual-done',
    kind: TodoKind.Homework,
    title: '高数手动勾选逾期作业',
    dueAt: pastDue,
    status: TodoStatus.NotStarted
  });
  const hwActive = makeTodo({
    id: 'hw-pg-active',
    kind: TodoKind.Homework,
    title: '高数未完成作文',
    dueAt: soonDue,
    status: TodoStatus.NotStarted
  });
  const customDone = makeTodo({
    id: 'custom-done',
    kind: TodoKind.Custom,
    title: '高数自建已完成',
    dueAt: laterDue,
    status: TodoStatus.NotStarted
  });
  const customActive = makeTodo({
    id: 'custom-active',
    kind: TodoKind.Custom,
    title: '高数自建待办',
    dueAt: futureDue,
    status: TodoStatus.NotStarted
  });
  const annUnread = makeTodo({
    id: 'ann-unread',
    kind: TodoKind.Announcement,
    title: '高数未读公告',
    publishedAt: now - 1000
  });
  const annRead = makeTodo({
    id: 'ann-read',
    kind: TodoKind.Announcement,
    title: '高数已读公告',
    publishedAt: now - 500
  });

  const store = createStore({
    items: [hwPlatformDone, hwManualDone, hwActive, customDone, customActive, annUnread, annRead],
    done: ['hw-cx-manual-done', 'custom-done'],
    readAnnouncements: ['ann-read'],
    inMyDay: ['hw-pg-active', 'hw-cx-manual-done', 'custom-done', 'custom-active']
  });

  // 1. isPlatformCompleted & isEffectivelyCompleted
  assert.strictEqual(store.isPlatformCompleted(hwPlatformDone), true);
  assert.strictEqual(store.isPlatformCompleted(hwManualDone), false);
  assert.strictEqual(store.isPlatformCompleted(customDone), false);
  assert.strictEqual(store.isPlatformCompleted(annUnread), false);

  assert.strictEqual(store.isEffectivelyCompleted(hwPlatformDone), true);
  assert.strictEqual(store.isEffectivelyCompleted(hwManualDone), true);
  assert.strictEqual(store.isEffectivelyCompleted(customDone), true);
  assert.strictEqual(store.isEffectivelyCompleted(hwActive), false);
  assert.strictEqual(store.isEffectivelyCompleted(customActive), false);
  assert.strictEqual(store.isEffectivelyCompleted(annUnread), false);
  assert.strictEqual(store.isEffectivelyCompleted(annRead), false);

  // 2. toggleDone locks platform-completed homework and toggles manual/custom items
  await store.toggleDone(hwPlatformDone);
  assert.strictEqual(store.localState.done.includes(hwPlatformDone.id), false);
  assert.strictEqual(store.isEffectivelyCompleted(hwPlatformDone), true);

  await store.toggleDone(hwActive);
  assert.strictEqual(store.localState.done.includes(hwActive.id), true);
  assert.strictEqual(store.isEffectivelyCompleted(hwActive), true);
  await store.toggleDone(hwActive);
  assert.strictEqual(store.localState.done.includes(hwActive.id), false);
  assert.strictEqual(store.isEffectivelyCompleted(hwActive), false);

  await store.toggleDone(customActive);
  assert.strictEqual(store.localState.done.includes(customActive.id), true);
  await store.toggleDone(customActive);
  assert.strictEqual(store.localState.done.includes(customActive.id), false);

  // 3. myday / planned / all exclude all effectively completed items
  for (const nav of ['myday', 'planned', 'all']) {
    store.selectNavigation(nav);
    const ids = store.visibleTodos().map((t) => t.id);
    assert.strictEqual(ids.includes('hw-ykt-platform-done'), false, `${nav} must exclude platform done`);
    assert.strictEqual(ids.includes('hw-cx-manual-done'), false, `${nav} must exclude manual done homework`);
    assert.strictEqual(ids.includes('custom-done'), false, `${nav} must exclude custom done`);
    assert.strictEqual(ids.includes('hw-pg-active'), true, `${nav} must include active homework`);
  }
  store.selectNavigation('all');
  assert.strictEqual(store.visibleTodos().some((t) => t.id === 'ann-unread'), true, 'all includes announcements');

  // 4. completed includes platform done + manual done homework + custom done, even when hideLocallyDone === true
  store.settings.hideLocallyDone = true;
  store.selectNavigation('completed');
  const completedIds = store.visibleTodos().map((t) => t.id);
  assert.strictEqual(completedIds.includes('hw-ykt-platform-done'), true);
  assert.strictEqual(completedIds.includes('hw-cx-manual-done'), true);
  assert.strictEqual(completedIds.includes('custom-done'), true);
  assert.strictEqual(completedIds.length, 3);

  // 5. overdueCount excludes manually checked overdue homework
  const overdueActive = makeTodo({
    id: 'hw-ykt-overdue-active',
    kind: TodoKind.Homework,
    title: '高数真正逾期未完',
    dueAt: pastDue
  });
  store.todos.push(overdueActive);
  assert.strictEqual(store.overdueCount(), 1);

  // 6. Global search: from timetable / settingsOpen -> beginGlobalSearch / setSearchText
  store.selectNavigation('timetable');
  store.beginGlobalSearch('高数');
  assert.strictEqual(store.isGlobalSearchMode(), true);
  assert.strictEqual(store.globalSearchActive, true);
  assert.strictEqual(store.selectedNav, 'all');
  assert.strictEqual(store.listSubtitle(), '共 8 条全站结果');

  const searchIds = store.visibleTodos().map((t) => t.id);
  assert.strictEqual(searchIds.length, 8);
  // Rank 0 (uncompleted) sorted by dueAt ascending:
  // overdueActive (pastDue) -> hwActive (soonDue) -> customActive (futureDue)
  assert.deepStrictEqual(searchIds.slice(0, 3), [
    'hw-ykt-overdue-active',
    'hw-pg-active',
    'custom-active'
  ]);
  // Rank 1 (announcements) unread first, then read:
  assert.deepStrictEqual(searchIds.slice(3, 5), ['ann-unread', 'ann-read']);
  // Rank 2 (completed) sorted by dueAt descending:
  // customDone (laterDue) -> hwPlatformDone & hwManualDone (pastDue)
  assert.strictEqual(searchIds[5], 'custom-done');
  assert.strictEqual(new Set(searchIds.slice(6)).size, 2);

  // Continuous input updates searchText immediately and applies via 120ms debounce
  store.setSearchText('不存在的关键词xyz');
  assert.strictEqual(store.searchText, '不存在的关键词xyz');
  await new Promise((resolve) => setTimeout(resolve, 160));
  assert.strictEqual(store.listSubtitle(), '全站搜索 · 0 项');

  // Clearing text in globalSearchActive exits search and restores origin (timetable)
  store.setSearchText('');
  assert.strictEqual(store.isGlobalSearchMode(), false);
  assert.strictEqual(store.globalSearchActive, false);
  assert.strictEqual(store.selectedNav, 'timetable');

  // Triggering setSearchText directly from settingsOpen records origin and restores settingsOpen
  store.openSettings();
  store.utilityTab = 1;
  store.setSearchText('高数');
  assert.strictEqual(store.isGlobalSearchMode(), true);
  assert.strictEqual(store.settingsOpen, false);
  assert.strictEqual(store.visibleTodos().length, 8);
  store.exitGlobalSearch(true);
  assert.strictEqual(store.isGlobalSearchMode(), false);
  assert.strictEqual(store.settingsOpen, true);
  assert.strictEqual(store.utilityTab, 1);

  // Navigating away while searching silently exits search without restoring origin
  store.selectNavigation('timetable');
  store.beginGlobalSearch('高数');
  store.selectNavigation('utility');
  assert.strictEqual(store.isGlobalSearchMode(), false);
  assert.strictEqual(store.globalSearchActive, false);
  assert.strictEqual(store.selectedNav, 'utility');
  assert.strictEqual(store.searchText, '');

  store.beginGlobalSearch('高数');
  store.openSettings();
  assert.strictEqual(store.isGlobalSearchMode(), false);
  assert.strictEqual(store.settingsOpen, true);
  assert.strictEqual(store.searchText, '');

  // 7. WidgetData.todos excludes manually checked homework regardless of hideLocallyDone
  const widgetDb = {
    loadSettings: () => store.settings,
    loadLocalState: () => store.localState,
    loadCache: () => ({ items: [hwPlatformDone, hwManualDone, hwActive, overdueActive] }),
    loadManualTodos: () => [customDone, customActive],
    loadSchedule: () => ({ items: [], periods: [] })
  };
  store.settings.hideLocallyDone = false;
  const widgetPlanned = WidgetData.todos(widgetDb, 'planned').map((t) => t.id);
  assert.strictEqual(widgetPlanned.includes('hw-cx-manual-done'), false);
  assert.strictEqual(widgetPlanned.includes('hw-ykt-platform-done'), false);
  assert.strictEqual(widgetPlanned.includes('custom-done'), false);
  assert.strictEqual(widgetPlanned.includes('hw-pg-active'), true);

  store.dispose();
  console.log('已完成统一语义与全站搜索测试通过');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
