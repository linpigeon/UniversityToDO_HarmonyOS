require('../tools/test-runtime.cjs');
const assert = require('assert');
const { migrateLegacy, putIfCurrent, MIGRATION_MARKER } = require('../entry/src/main/ets/data/StorageMigration.ets');
const { splitText } = require('../entry/src/main/ets/data/StorageChunks.ets');
const { detectFutureSchema } = require('../entry/src/main/ets/data/SchemaGuard.ets');
class Db {
  constructor() { this.data = {}; this.before = null; this.fail = false; }
  begin() { this.before = { ...this.data }; }
  get(key) { return this.data[key] ?? ''; }
  put(key, value) { if (this.fail && key === 'schedule') throw Error('disk'); this.data[key] = value; }
  remove(key) { delete this.data[key]; }
  commit() { this.before = null; }
  rollback() { this.data = this.before; this.before = null; }
}
const db = new Db();
migrateLegacy(db, (key) => ({ settings: 'old', schedule: 'legacy' })[key] ?? '');
assert.strictEqual(db.get('settings'), 'old');
assert.strictEqual(db.get(MIGRATION_MARKER), '1');
db.put('settings', 'new');
migrateLegacy(db, () => 'bad');
assert.strictEqual(db.get('settings'), 'new');
const fresh = new Db();
fresh.fail = true;
assert.throws(() => migrateLegacy(fresh, (key) => key === 'schedule' ? 'bad' : ''));
assert.strictEqual(fresh.get(MIGRATION_MARKER), '');
const current = new Db();
current.put('__restore_epoch', 'before');
current.put('sync_cache', 'cached');
current.put('__restore_epoch', 'after');
assert.strictEqual(putIfCurrent(current, 'sync_cache', 'stale', 'before'), false);
assert.strictEqual(current.get('sync_cache'), 'cached');
assert.strictEqual(putIfCurrent(current, 'sync_cache', 'fresh', 'after'), true);
assert.strictEqual(current.get('sync_cache'), 'fresh');
const long = 'a'.repeat(131071) + '\ud800\udc00' + 'b';
assert.strictEqual(splitText(long).join(''), long);
assert.ok(splitText(long).every((part) => part.length <= 131072));
assert.strictEqual(detectFutureSchema('{"schemaVersion":2}'), 2);
assert.strictEqual(detectFutureSchema('{"schemaVersion":1}'), 0);
assert.strictEqual(detectFutureSchema('invalid'), 0);
console.log('RDB 迁移、事务与 Schema 防护测试通过');
