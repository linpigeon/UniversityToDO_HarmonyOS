const test = require('node:test');
const assert = require('node:assert/strict');
const { parseChaoxingTasks, parsePigaiTasks, PlatformClient, normalizeCookieHeader } = require('../src/platforms.cjs');

test('Cookie 请求头移除控制字符并编码非拉丁字符', () => {
  assert.equal(normalizeCookieHeader('a=1; b=2\r\nraw=中文'), 'a=1;b=2raw=%E4%B8%AD%E6%96%87');
  assert.equal(normalizeCookieHeader('a=1\0'), 'a=1');
});

test('学习通和批改网解析稳定作业 ID', () => {
  const cx = '<li data="/mtaskmsgspecial?courseId=10&taskrefId=20"><span aria-label="作业名称：第一章；作业状态：未提交；所属课程：《数学》；剩余时间：2天"></span></li>';
  const tasks = parseChaoxingTasks(cx, false, 1000);
  assert.equal(tasks[0].id, 'chaoxing:work:20');
  assert.equal(tasks[0].title, '第一章');
  assert.equal(tasks[0].dueAt, 1000 + 2 * 86400000);

  const pg = '<ul class="reItemS"><li>作文</li><li>2</li><li>3</li><li>英语</li><li>课程</li><li>2026-12-01 12:00</li><li><a href="index.php?c=v2&a=write&rid=99">题目</a></li></ul>';
  assert.equal(parsePigaiTasks(pg)[0].id, 'pigai:99');
});

test('平台分发方法与 HTTP 客户端互不覆盖', async () => {
  let captured;
  const client = new PlatformClient(async (url, options) => {
    captured = { url, options };
    return { ok: true, status: 200, text: async () => '暂无作业' };
  });
  const items = await client.fetch('pigai', 'a=1; b=中文', {});
  assert.deepEqual(items, []);
  assert.equal(captured.url, 'https://www.pigai.org/index.php?c=write&a=waitComplete&bf=4');
  assert.equal(captured.options.headers.Cookie, 'a=1;b=%E4%B8%AD%E6%96%87');
});

test('雨课堂只读取当前学期并映射新作业', async () => {
  const client = new PlatformClient(async (url) => {
    let body;
    if (url.includes('/courses/list')) body = { data: { list: [{ classroom_id: 1, term: 202601, name: '2026秋-通信2501', course: { name: '模拟电子技术' } }] } };
    else if (url.includes('/classroom_archive')) body = { data: { classrooms: [] } };
    else body = { data: { activities: [{ id: 8, type: 19, title: '新作业', content: { leaf_id: 9, leaf_type_id: 10, sku_id: 11 } }] } };
    return { ok: true, status: 200, text: async () => JSON.stringify(body) };
  });
  const items = await client.fetchYkt('cookie', { term: 202601, universityId: 3214 });
  assert.deepEqual(items.map((item) => item.id), ['ykt:1:19:9']);
  assert.equal(items[0].courseName, '2026秋-通信2501');
  assert.equal(items[0].subject, '模拟电子技术');
});

test('平台响应重定向登录页、null JSON、字符串 401002 与超大响应处理', async () => {
  const redirectClient = new PlatformClient(async () => ({
    ok: true,
    status: 200,
    url: 'https://passport2.chaoxing.com/login?fid=1',
    text: async () => ''
  }));
  await assert.rejects(() => redirectClient.request('https://mooc1-api.chaoxing.com/work/stu-work', 'c', 'r'), /登录态已失效/);

  const nullJsonClient = new PlatformClient(async () => ({
    ok: true,
    status: 200,
    url: 'https://example.com',
    text: async () => 'null'
  }));
  assert.equal(await nullJsonClient.request('https://example.com', 'c', 'r'), 'null');

  const strCodeClient = new PlatformClient(async () => ({
    ok: true,
    status: 200,
    url: 'https://example.com',
    text: async () => JSON.stringify({ errcode: '401002' })
  }));
  await assert.rejects(() => strCodeClient.request('https://example.com', 'c', 'r'), /登录态已失效/);

  const streamClient = new PlatformClient(async () => ({
    ok: true,
    status: 200,
    url: 'https://example.com',
    body: new ReadableStream({
      start(controller) {
        controller.enqueue(new Uint8Array(5 * 1024 * 1024));
        controller.enqueue(new Uint8Array(4 * 1024 * 1024));
        controller.close();
      }
    })
  }));
  await assert.rejects(() => streamClient.request('https://example.com', 'c', 'r'), /响应过大/);
});
