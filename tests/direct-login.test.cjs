require('../tools/test-runtime.cjs');
const assert = require('assert');
const { extractCookies, DirectLoginCoordinator } = require('../entry/src/main/ets/service/DirectLoginCoordinator.ets');
assert.strictEqual(extractCookies('_uid=123; Path=/; HttpOnly, token=a%2Bb; Expires=Wed, 21 Oct 2030 07:28:00 GMT; Secure'), '_uid=123; token=a%2Bb');
assert.strictEqual(extractCookies('Set-Cookie: _uid=123; Path=/\r\nSet-Cookie: token=ok; HttpOnly'), '_uid=123; token=ok');
assert.strictEqual(extractCookies('Set-Cookie: _uid=old; Path=/\r\nSet-Cookie: _uid=new; Path=/'), '_uid=new');
assert.strictEqual(extractCookies('Set-Cookie: _uid=123; Path=/\r\nSet-Cookie: _uid=deleted; Max-Age=0; Path=/\r\nSet-Cookie: token=ok'), 'token=ok');
(async () => {
  const calls = [];
  const transport = {
    post: async (url, body) => { calls.push({ url, body }); return { status: 200, body: '{"status":true}', cookies: '_uid=123; Path=/; token=abc' }; },
    get: async (url, cookie) => { calls.push({ url, cookie }); return { status: 200, body: '暂无作业', cookies: '' }; }
  };
  const coordinator = new DirectLoginCoordinator(transport, async (value) => `rsa-${value}`);
  assert.strictEqual(await coordinator.login('chaoxing', ' u+1 ', 'p &'), '_uid=123; token=abc');
  assert.strictEqual(new URLSearchParams(calls[0].body).get('password'), 'p &');
  transport.post = async () => ({ status: 200, body: '{"status":true}', cookies: 'token=abc' });
  await assert.rejects(coordinator.login('chaoxing', 'user', 'pass'), /_uid/);
  transport.post = async (url, body) => { calls.push({ url, body }); return { status: 200, body: 'ok', cookies: 'sid=123; Path=/' }; };
  assert.strictEqual(await coordinator.login('pigai', 'user', 'pass'), 'sid=123');
  assert.strictEqual(new URLSearchParams(calls.at(-2).body).get('password_encrypt'), 'rsa-pass');
  transport.get = async () => ({ status: 200, body: '请先登录', cookies: '' });
  await assert.rejects(coordinator.login('pigai', 'user', 'pass'), /登录/);
  await assert.rejects(coordinator.login('ykt', 'user', 'pass'), /不支持/);
  console.log('学习通与批改网账密登录协调测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
