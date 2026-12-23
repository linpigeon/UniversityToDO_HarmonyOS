require('../tools/test-runtime.cjs');
const assert = require('assert');
const Module = require('module');

global.Observed = () => {};

const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name.startsWith('@kit.') || name.startsWith('@ohos.')) {
    return {
      default: {},
      bundleManager: {},
      notificationManager: {
        cancelAll: async () => {},
        publish: async () => {}
      },
      fileIo: {},
      fileUri: {},
      pasteboard: {},
      BusinessError: Error,
      common: {},
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST' },
        HttpDataType: { STRING: 'STRING' },
        createHttp: () => ({ request: async () => ({ responseCode: 200, result: '{}' }), destroy: () => {} })
      }
    };
  }
  return originalLoad.call(this, name, ...args);
};

const { remainingText } = require('../entry/src/main/ets/common/DateUtils.ets');
const { AppStore } = require('../entry/src/main/ets/viewmodel/AppStore.ets');
const { AppSettings, LocalState, setMarker } = require('../entry/src/main/ets/model/AppSettings.ets');
const { ManualTodoDraft, TodoItem, TodoKind, TodoPriority, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');
const { TodoGrouping } = require('../entry/src/main/ets/service/TodoGrouping.ets');

function makeTodo(id, dueAt, status = TodoStatus.NotStarted) {
  const item = new TodoItem();
  item.id = id;
  item.kind = TodoKind.Homework;
  item.title = id;
  item.dueAt = dueAt;
  item.status = status;
  item.priority = TodoPriority.Normal;
  return item;
}

(async () => {
  // 1. DateUtils.remainingText integer formatting
  const now = new Date(2026, 3, 20, 12, 0, 0, 0).getTime();
  const minMs = 60 * 1000;
  const hourMs = 60 * minMs;
  const dayMs = 24 * hourMs;

  const cases = [
    [remainingText(null, now), '无期限'],
    [remainingText(now + 2 * dayMs + 5 * hourMs, now), '剩 2 天 5 小时'],
    [remainingText(now + 3 * dayMs, now), '剩 3 天'],
    [remainingText(now + 4 * hourMs + 20 * minMs, now), '剩 4 小时 20 分钟'],
    [remainingText(now + 2 * hourMs, now), '剩 2 小时'],
    [remainingText(now + 15 * minMs, now), '剩 15 分钟'],
    [remainingText(now + 30 * 1000, now), '剩 1 分钟'],
    [remainingText(now - (25 * hourMs), now), '已过期 1 天 1 小时']
  ];
  for (const [actual, expected] of cases) {
    assert.strictEqual(actual, expected);
    assert.ok(!actual.includes('.'), `remainingText should not include decimals: ${actual}`);
  }

  assert.strictEqual(TodoGrouping.OPTIONS[3], '按优先级');

  // 2. AppStore star-first ordering in myday, planned, homework, all
  const store = new AppStore();
  store.settings = new AppSettings();
  store.localState = new LocalState();
  const realNow = Date.now();

  const earlierUnstarred = makeTodo('hw-early-unstarred', realNow - 3600 * 1000, TodoStatus.NotStarted);
  const laterStarred = makeTodo('hw-late-starred', realNow + 5 * dayMs, TodoStatus.NotStarted);
  const completedStarred = makeTodo('hw-done-starred', realNow - 7200 * 1000, TodoStatus.Completed);

  store.localState.inMyDay = setMarker(store.localState.inMyDay, earlierUnstarred.id, true);
  store.localState.inMyDay = setMarker(store.localState.inMyDay, laterStarred.id, true);
  store.localState.starred = setMarker(store.localState.starred, laterStarred.id, true);
  store.localState.starred = setMarker(store.localState.starred, completedStarred.id, true);
  store.remoteTodos = [earlierUnstarred, laterStarred, completedStarred];
  store.rebuildTodos();

  for (const nav of ['myday', 'planned', 'all']) {
    store.selectNavigation(nav);
    const list = store.visibleTodos();
    assert.strictEqual(list[0].id, laterStarred.id, `starred item should rank first in ${nav}`);
    assert.strictEqual(list[1].id, earlierUnstarred.id, `earlier unstarred should follow starred in ${nav}`);
  }

  store.settings.hideLocallyDone = false;
  store.selectNavigation('homework');
  const hwList = store.visibleTodos();
  assert.strictEqual(hwList[0].id, laterStarred.id);
  assert.strictEqual(hwList[1].id, earlierUnstarred.id);
  assert.strictEqual(hwList[2].id, completedStarred.id, 'completed starred must stay below incomplete unstarred');

  // 3. AppStore.saveManualTodo duplicate-submit protection
  let saveCalls = 0;
  store.database = {
    saveManualTodos: async () => { saveCalls++; },
    saveLocalState: async () => {},
    saveCloudSyncState: async () => {}
  };
  store.refreshReminders = async () => {};
  store.settings.cloudSyncManualTodos = false;

  const draft1 = new ManualTodoDraft();
  draft1.title = '打印实验报告';
  draft1.dueAt = realNow + dayMs;
  draft1.priority = TodoPriority.High;
  draft1.note = 'A4 双面';

  const draftDup = new ManualTodoDraft();
  draftDup.title = '打印实验报告';
  draftDup.dueAt = draft1.dueAt;
  draftDup.priority = TodoPriority.High;
  draftDup.note = 'A4 双面';

  const draftDiff = new ManualTodoDraft();
  draftDiff.title = '提交实验报告';
  draftDiff.dueAt = draft1.dueAt;
  draftDiff.priority = TodoPriority.High;
  draftDiff.note = 'A4 双面';

  const err1 = await store.saveManualTodo(draft1, null);
  const err2 = await store.saveManualTodo(draftDup, null);
  assert.strictEqual(err1, '');
  assert.strictEqual(err2, '');
  assert.strictEqual(saveCalls, 1, 'duplicate submit within 2.5s should not persist a second item');
  assert.strictEqual(store.manualTodos.length, 1);

  const err3 = await store.saveManualTodo(draftDiff, null);
  assert.strictEqual(err3, '');
  assert.strictEqual(saveCalls, 2);
  assert.strictEqual(store.manualTodos.length, 2);

  console.log('P2 实测打磨（倒计时整数、标星置顶、防重复提交）测试通过');
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
