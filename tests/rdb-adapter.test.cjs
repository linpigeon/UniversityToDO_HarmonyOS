require('../tools/test-runtime.cjs');
const Module = require('module');
const original = Module._load;
Module._load = function(name, ...args) { if (name.startsWith('@kit.')) return {}; return original.call(this, name, ...args); };
const assert = require('assert');
const { RdbKeyValue } = require('../entry/src/main/ets/data/RdbKeyValue.ets');
class MockRdb {
  constructor() { this.rows = []; this.backup = null; this.created = false; }
  executeSync(sql, args = []) {
    if (sql.startsWith('CREATE')) { this.created = true; return; }
    if (sql.startsWith('DELETE')) { this.rows = this.rows.filter((row) => row.key !== args[0]); return; }
    if (sql.startsWith('INSERT')) { this.rows.push({ key: args[0], part: args[1], value: args[2] }); return; }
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
const store = new RdbKeyValue(native);
store.createTable();
store.put('sync_cache', 'x'.repeat(140000));
assert.strictEqual(store.get('sync_cache').length, 140000);
store.begin();
store.put('sync_cache', 'rollback');
store.rollback();
assert.strictEqual(store.get('sync_cache').length, 140000);
store.begin();
store.put('sync_cache', 'committed');
store.commit();
assert.strictEqual(store.get('sync_cache'), 'committed');
store.remove('sync_cache');
assert.strictEqual(store.get('sync_cache'), '');
console.log('RDB 分块与事务适配测试通过');
