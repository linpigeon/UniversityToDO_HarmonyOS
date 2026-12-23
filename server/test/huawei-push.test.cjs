const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { createServiceAccountJwt, HuaweiPushClient } = require('../src/huawei-push.cjs');

test('服务账号 JWT 使用 PS256、kid 和一小时有效期', () => {
  const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const account = {
    key_id: 'key-id', sub_account: 'service-account', project_id: 'project-id',
    private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  };
  const token = createServiceAccountJwt(account, 1700000000000);
  const [headerPart, payloadPart, signaturePart] = token.split('.');
  assert.deepEqual(JSON.parse(Buffer.from(headerPart, 'base64url').toString()), { kid: 'key-id', typ: 'JWT', alg: 'PS256' });
  const payload = JSON.parse(Buffer.from(payloadPart, 'base64url').toString());
  assert.equal(payload.exp - payload.iat, 3600);
  assert.equal(payload.iss, 'service-account');
  assert.equal(crypto.verify('sha256', Buffer.from(`${headerPart}.${payloadPart}`), {
    key: publicKey, padding: crypto.constants.RSA_PKCS1_PSS_PADDING, saltLength: crypto.constants.RSA_PSS_SALTLEN_DIGEST
  }, Buffer.from(signaturePart, 'base64url')), true);
});

test('Push Kit V3 每项作业独立通知并报告部分失败', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const captured = [];
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    fetch: async (url, options) => {
      captured.push({ url, options });
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });
  const single = await client.sendNewHomework('secret-token', [{ id: 'one', title: '作业一' }]);
  assert.deepEqual(single.sentIds, ['one']);
  assert.equal(captured[0].url, 'https://push.example/v3/project/messages:send');
  assert.equal(captured[0].options.headers['push-type'], '0');
  const body = JSON.parse(captured[0].options.body);
  assert.equal(body.payload.notification.category, 'WORK');
  assert.equal(body.payload.notification.title, '【雨课堂】未命名课程');
  assert.equal(body.payload.notification.body, '作业：作业一');
  assert.deepEqual(body.target.token, ['secret-token']);
  assert.equal(body.pushOptions.testMessage, false);

  const items = [
    { id: 'chaoxing:work:1', courseName: '高等数学', title: '第一章作业' },
    { id: 'pigai:2', courseName: '大学英语', title: '作文二' },
    { id: 'ykt:3:19:4', courseName: '2026秋-通信2501', subject: '模拟电子技术', title: '实验三' }
  ];
  const result = await client.sendNewHomework('secret-token', items);
  assert.deepEqual(result.sentIds, items.map((item) => item.id));
  const notifications = captured.slice(1).map((call) => JSON.parse(call.options.body).payload.notification);
  assert.equal(notifications[0].title, '【学习通】高等数学');
  assert.equal(notifications[0].body, '作业：第一章作业');
  assert.equal(notifications[1].title, '【批改网】大学英语');
  assert.equal(notifications[1].body, '作业：作文二');
  assert.equal(notifications[2].title, '【雨课堂】模拟电子技术');
  assert.equal(notifications[2].body, '作业：实验三');
  assert.equal(new Set(notifications.map((notification) => notification.notifyId)).size, 3);

  client.fetch = async () => ({ ok: true, status: 200, text: async () => JSON.stringify({ code: 'error', msg: 'invalid token' }) });
  const failed = await client.sendNewHomework('secret-token', [{ id: 'two', title: '作业二' }]);
  assert.deepEqual(failed.sentIds, []);
  assert.deepEqual(failed.failedIds, ['two']);
  assert.match(failed.error, /invalid token/);
});


test('水电提醒使用独立标题和费用明细', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const captured = [];
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    fetch: async (url, options) => {
      captured.push(JSON.parse(options.body).payload.notification);
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });
  await client.sendNewHomework('token', [
    { id: 'electricity:room-1', kind: 'electricity', roomName: '一栋 101', odd: 4.5, threshold: 10 },
    { id: 'water:2|冷水|2026-11-01|2026-11-30', kind: 'water', roomNumber: '三栋 303', waterType: '冷水', startDate: '2026-11-01', endDate: '2026-11-30', usage: 4.5, fee: 18.2 }
  ]);
  assert.equal(captured[0].title, '【电费预警】一栋 101');
  assert.match(captured[0].body, /4.50 元/);
  assert.match(captured[0].body, /10.00 元/);
  assert.equal(captured[1].title, '【水费账单】三栋 303');
  assert.match(captured[1].body, /用水 4.5 吨/);
  assert.match(captured[1].body, /18.20 元/);
});

function capturingClient(captured) {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  return new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    fetch: async (url, options) => {
      captured.push(JSON.parse(options.body).payload.notification);
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });
}

test('待办、逾期、上课和下课的调度提醒使用独立标题', async () => {
  const captured = [];
  const client = capturingClient(captured);
  const result = await client.sendNewHomework('token', [
    { id: 'todo:todo-1:1760000000000', kind: 'todo', title: '  交材料 ', body: '截止：2026-11-25 10:00' },
    { id: 'overdue:2026-11-25', kind: 'overdue', title: '每日逾期摘要', body: '当前有  2 项事项已逾期，\n请及时处理。' },
    { id: 'class:c1:2026-11-25:start', kind: 'classStart', title: '高等数学', body: '2026-11-25 10:10 上课 · 一教 101' },
    { id: 'class:c1:2026-11-25:end', kind: 'classEnd', title: '已下课 · 高等数学', body: ' 2026-11-25 10:10–2026-11-25 10:55 已结束，注意休息 ' }
  ]);
  assert.deepEqual(result.sentIds, [
    'todo:todo-1:1760000000000',
    'overdue:2026-11-25',
    'class:c1:2026-11-25:start',
    'class:c1:2026-11-25:end'
  ]);
  assert.equal(result.failedIds.length, 0);
  assert.equal(captured[0].title, '【截止提醒】交材料');
  assert.equal(captured[0].body, '截止：2026-11-25 10:00');
  assert.equal(captured[1].title, '【逾期摘要】每日逾期摘要');
  assert.equal(captured[1].body, '当前有 2 项事项已逾期， 请及时处理。');
  assert.equal(captured[2].title, '【上课提醒】高等数学');
  assert.equal(captured[2].body, '2026-11-25 10:10 上课 · 一教 101');
  assert.equal(captured[3].title, '【下课提醒】已下课 · 高等数学');
  assert.equal(captured[3].body, '2026-11-25 10:10–2026-11-25 10:55 已结束，注意休息');
});


test('Cookie 过期通知包含平台和重新登录入口', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  let notification;
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    fetch: async (url, options) => {
      notification = JSON.parse(options.body).payload.notification;
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });
  await client.sendNewHomework('token', [{
    id: 'session-expired:ykt', kind: 'sessionExpired', title: '雨课堂',
    body: '雨课堂 Cookie 已过期，请打开应用，在“设置 → 账号”中重新登录。'
  }]);
  assert.equal(notification.title, '【登录过期】雨课堂');
  assert.match(notification.body, /设置 → 账号/);
});

test('JWT 缓存复用与 HTTP 200 非 JSON 响应判失败', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const authHeaders = [];
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    fetch: async (url, options) => {
      authHeaders.push(options.headers.Authorization);
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });
  const t0 = 1700000000000;
  const jwt1 = client.getJwt(t0);
  const jwt2 = client.getJwt(t0 + 1000 * 1000);
  assert.equal(jwt1, jwt2);
  const jwt3 = client.getJwt(t0 + 3400 * 1000);
  assert.notEqual(jwt3, jwt1);

  await client.sendNewHomework('token', [{ id: 'a', title: '一' }, { id: 'b', title: '二' }]);
  assert.equal(authHeaders[0], authHeaders[1]);

  client.fetch = async () => ({ ok: true, status: 200, text: async () => '<html>bad gateway</html>' });
  const result = await client.sendNewHomework('token', [{ id: 'c', title: '三' }]);
  assert.deepEqual(result.sentIds, []);
  assert.deepEqual(result.failedIds, ['c']);
  assert.match(result.error, /响应解析失败/);
});

test('Push Kit 429/503 退避重试成功，80300007 无效 Token 立即短路且不重试', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const sleeps = [];
  let calls = 0;
  const responses = [
    { ok: false, status: 429, text: async () => JSON.stringify({ code: '429', msg: 'rate limit' }) },
    { ok: false, status: 503, text: async () => JSON.stringify({ code: '503', msg: 'unavailable' }) },
    { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) }
  ];
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    maxRetries: 2,
    retryDelaysMs: [10, 20],
    sleep: async (ms) => { sleeps.push(ms); },
    fetch: async () => responses[calls++]
  });

  const retried = await client.sendNewHomework('token', [{ id: 'item-1', title: '作业一' }]);
  assert.deepEqual(retried.sentIds, ['item-1']);
  assert.deepEqual(retried.failedIds, []);
  assert.equal(retried.invalidToken, false);
  assert.equal(calls, 3);
  assert.deepEqual(sleeps, [10, 20]);

  // 80300007 short-circuits remaining items without retry
  let invalidCalls = 0;
  sleeps.length = 0;
  client.fetch = async () => {
    invalidCalls++;
    return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80300007', msg: 'invalid token' }) };
  };
  const invalid = await client.sendNewHomework('bad-token', [
    { id: 'i1', title: '一' },
    { id: 'i2', title: '二' },
    { id: 'i3', title: '三' }
  ]);
  assert.equal(invalidCalls, 1);
  assert.deepEqual(sleeps, []);
  assert.equal(invalid.invalidToken, true);
  assert.deepEqual(invalid.sentIds, []);
  assert.deepEqual(invalid.failedIds, ['i1', 'i2', 'i3']);
  assert.match(invalid.error, /80300007/);
});

test('Push Kit V3 sendLiveView 使用 push-type 7 并支持重试与无效 Token 识别', async () => {
  const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const captured = [];
  let attempt = 0;
  const client = new HuaweiPushClient({
    key_id: 'kid', sub_account: 'iss', project_id: 'project', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' })
  }, {
    endpoint: 'https://push.example',
    maxRetries: 1,
    retryDelaysMs: [5],
    sleep: async () => {},
    fetch: async (url, options) => {
      attempt++;
      captured.push({ url, options });
      if (attempt === 1) {
        return { ok: false, status: 503, text: async () => JSON.stringify({ code: '503', msg: 'busy' }) };
      }
      return { ok: true, status: 200, text: async () => JSON.stringify({ code: '80000000' }) };
    }
  });

  const payload = {
    activityId: 20261125,
    event: 'SCHEDULE',
    operation: 0,
    version: 1764000000,
    activityData: { notificationData: { title: '信号与系统' } }
  };
  await client.sendLiveView('live-token', payload);
  assert.equal(captured.length, 2);
  assert.equal(captured[1].url, 'https://push.example/v3/project/messages:send');
  assert.equal(captured[1].options.headers['push-type'], '7');
  const body = JSON.parse(captured[1].options.body);
  assert.deepEqual(body.payload, payload);
  assert.deepEqual(body.target.token, ['live-token']);

  client.fetch = async () => ({ ok: true, status: 200, text: async () => JSON.stringify({ code: '80300008', msg: 'expired' }) });
  await assert.rejects(
    () => client.sendLiveView('bad-token', payload),
    (err) => err && err.invalidToken === true && err.pushCode === '80300008'
  );
});
