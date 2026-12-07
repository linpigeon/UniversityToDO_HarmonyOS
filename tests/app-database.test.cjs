require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
class MockRdb {
  constructor() { this.rows = []; this.backup = null; this.created = false; this.failKey = ''; }
  executeSync(sql, args = []) {
    if (sql.startsWith('CREATE')) { this.created = true; return; }
    if (sql.startsWith('DELETE')) { this.rows = this.rows.filter((row) => row.key !== args[0]); return; }
    if (sql.startsWith('INSERT')) {
      if (this.failKey === args[0]) throw Error('disk');
      this.rows.push({ key: args[0], part: args[1], value: args[2] });
      return;
    }
    throw Error(sql);
  }
  beginTransaction() { this.backup = this.rows.map((row) => ({ ...row })); }
  commit() { this.backup = null; }
  rollBack() { this.rows = this.backup; this.backup = null; }
  querySqlSync(sql, args) {
    if (!this.created) throw Error('missing table');
    const found = this.rows.filter((row) => row.key === args[0]).sort((a, b) => a.part - b.part);
    let index = -1;
    return {
      goToFirstRow() { index = 0; return found.length > 0; },
      goToNextRow() { return ++index < found.length; },
      getColumnIndex() { return 0; },
      getString() { return found[index].value; },
      close() {}
    };
  }
}
const native = new MockRdb();
let dbExists = false;
const old = {
  settings: JSON.stringify({ schemaVersion: 1, customUserName: '已有用户' }),
  manual_todos: JSON.stringify([{ id: 'a', title: '任务', kind: 2, status: 1, priority: 1 }])
};
const preferences = { getSync: (key, fallback) => old[key] ?? fallback };
const asset = {
  Tag: { ALIAS: 1, RETURN_TYPE: 2, SECRET: 3 },
  ReturnType: { ALL: 1 },
  ErrorCode: { NOT_FOUND: 1 },
  Accessibility: { DEVICE_FIRST_UNLOCKED: 1 },
  AuthType: { NONE: 0 },
  SyncType: { NEVER: 0 },
  ConflictResolution: { OVERWRITE: 1 },
  query: async () => [],
  add: async () => {},
  remove: async () => {}
};
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.ArkData') return { preferences: { getPreferencesSync: () => preferences }, relationalStore: { SecurityLevel: { S2: 2 }, getRdbStoreSync: () => native } };
  if (name === '@kit.CoreFileKit') return { fileIo: { accessSync: () => dbExists } };
  if (name === '@kit.AssetStoreKit') return { asset };
  if (name === '@kit.ArkTS') return { util: {
    TextEncoder: class { encodeInto(value) { return new TextEncoder().encode(value); } },
    TextDecoder: class { decodeToString(value) { return new TextDecoder().decode(value); } }
  } };
  if (name.startsWith('@kit.')) return {};
  return original.call(this, name, ...args);
};
const { AppDatabase } = require('../entry/src/main/ets/data/AppDatabase.ets');
const context = { getApplicationContext() { return { databaseDir: '/sandbox' }; } };
(async () => {
  const legacy = new AppDatabase();
  legacy.initializeSync(context);
  assert.strictEqual(legacy.loadSettings().customUserName, '已有用户');
  assert.strictEqual(native.created, false);
  const app = new AppDatabase();
  await app.initialize(context);
  dbExists = true;
  assert.strictEqual(app.loadSettings().customUserName, '已有用户');
  assert.strictEqual(app.loadManualTodos()[0].title, '任务');
  assert.strictEqual(await app.prepareOnboarding(), false);
  const next = app.loadSettings();
  next.customUserName = '新值';
  await app.saveSettings(next);
  const widget = new AppDatabase();
  widget.initializeSync(context);
  assert.strictEqual(widget.loadSettings().customUserName, '新值');
  const values = app.exportBackupData();
  const restored = new AppDatabase();
  await restored.initialize(context);
  next.customUserName = '备份值';
  await restored.restoreBackupData({ ...values, settings: JSON.stringify(next) });
  assert.strictEqual(restored.loadSettings().customUserName, '备份值');
  native.failKey = 'schedule';
  await assert.rejects(restored.restoreBackupData({ settings: JSON.stringify(next), schedule: '{"schemaVersion":1,"items":[]}' }));
  assert.strictEqual(restored.loadSettings().customUserName, '备份值');
  native.failKey = '';
  native.rows = [];
  const freshOld = {};
  preferences.getSync = (key, fallback) => freshOld[key] ?? fallback;
  const fresh = new AppDatabase();
  await fresh.initialize(context);
  assert.strictEqual(await fresh.prepareOnboarding(), true, JSON.stringify(fresh.exportBackupData()));
  await fresh.finishOnboarding();
  assert.strictEqual(await fresh.prepareOnboarding(), false);
  console.log('旧数据升级、卡片回退、备份事务与新手引导测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
