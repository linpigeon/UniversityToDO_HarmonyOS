require('../tools/test-runtime.cjs');
const assert = require('assert');
const { CredentialStore } = require('../entry/src/main/ets/service/CredentialStore.ets');
class Fake {
  constructor() { this.data = {}; }
  async read(key) { return this.data[key] ?? ''; }
  async write(key, value) { this.data[key] = value; }
  async remove(key) { delete this.data[key]; }
}
(async () => {
  const fake = new Fake();
  const store = new CredentialStore(fake);
  assert.strictEqual(await store.read('chaoxing'), null);
  await store.save('chaoxing', ' abc ', 'pass');
  assert.deepStrictEqual(JSON.parse(JSON.stringify(await store.read('chaoxing'))), { account: 'abc', password: 'pass' });
  await store.save('water', '2026001', 'secret');
  assert.strictEqual((await store.read('water')).account, '2026001');
  await store.remove('chaoxing');
  assert.strictEqual(await store.read('chaoxing'), null);
  await store.save('ykt', 'rain-user', 'rain-pass');
  await store.save('jw', 'jw-user', 'jw-pass');
  assert.strictEqual((await store.read('ykt')).account, 'rain-user');
  assert.strictEqual((await store.read('jw')).account, 'jw-user');
  await assert.rejects(store.save('unknown', 'a', 'b'), /不支持/);
  await assert.rejects(store.save('pigai', 'a', ''), /不能为空/);
  fake.data.credential_pigai = '{}';
  await assert.rejects(store.read('pigai'), /损坏/);
  console.log('账密安全存储测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
