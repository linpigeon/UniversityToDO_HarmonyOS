require('../tools/test-runtime.cjs');
const fs = require('fs');
const path = require('path');
const Module = require('module');
const assert = require('assert');

let failChapter = false;
let coursesCallCount = 0;
let transientAuthMode = 'none'; // 'none' | 'recover' | 'persist'
let mockHttpResponse = { responseCode: 200, result: '{}' };

const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.CryptoArchitectureKit') throw new Error('同步不应依赖设备加密库');
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST' },
        HttpDataType: { STRING: 0 },
        createHttp: () => ({
          request: async () => mockHttpResponse,
          destroy: () => {}
        })
      }
    };
  }
  return original.call(this, name, ...args);
};

// 先直接测试真实的 NetworkClient（401000 / Session not exists / 诊断脱敏）
const networkClientMod = require('../entry/src/main/ets/service/NetworkClient.ets');
const {
  NetworkClient,
  AuthExpiredError,
  isAuthExpiredError,
  sanitizeEndpointPath,
  sanitizeDiagnosticMessage
} = networkClientMod;

assert.strictEqual(sanitizeEndpointPath('https://changjiang.yuketang.cn/v2/api/web/courses/list?identity=2&token=secret#frag'), '/v2/api/web/courses/list');
const diagSanitized = sanitizeDiagnosticMessage('Session not exists sessionid=abc123 token=xyz999   detail');
assert.ok(!diagSanitized.includes('abc123'));
assert.ok(!diagSanitized.includes('xyz999'));
assert.ok(diagSanitized.includes('[redacted]'));

// 切入 SyncService 所需的 mock NetworkClient，保留真实 AuthExpiredError / isAuthExpiredError
const realGet = NetworkClient.get;
const realPostJson = NetworkClient.postJson;

NetworkClient.get = async (url) => {
  if (url.includes('/courses/list')) {
    coursesCallCount++;
    if (transientAuthMode === 'recover' && coursesCallCount === 1) {
      throw new AuthExpiredError('登录态已失效，请重新登录', 401, '/v2/api/web/courses/list', 401000, 'Session_not_exists');
    }
    if (transientAuthMode === 'persist') {
      throw new AuthExpiredError('登录态已失效，请重新登录', 401, '/v2/api/web/courses/list', 401000, 'Session_not_exists');
    }
    return JSON.stringify({ data: { list: [{ classroom_id: 1, name: '雨课堂测试课', term: 202601 }] } });
  }
  if (url.includes('/classroom_archive')) return JSON.stringify({ data: { classrooms: [] } });
  if (url.includes('/logs/learn/1')) {
    return JSON.stringify({ data: { activities: [{ id: 123, type: 19, title: '测试作业', create_time: 1795000000000, content: { leaf_id: 456, score_d: 1796000000000 } }] } });
  }
  if (url.includes('/course/chapter')) {
    if (failChapter) throw new Error('chapter failed');
    return JSON.stringify({ data: { course_chapter: [] } });
  }
  throw new Error(url);
};
NetworkClient.postJson = async () => JSON.stringify({ data: { leaf_schedules: { 456: { done: 0, total: 1 } } } });

const {
  SyncService,
  detectDominantUniversityId,
  selectTermCourses
} = require('../entry/src/main/ets/service/SyncService.ets');
const { TodoItem, TodoKind, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');

(async () => {
  // 1. 测试真实 NetworkClient.request 对 401000 与 Session not exists 的识别与脱敏诊断
  NetworkClient.get = realGet;
  mockHttpResponse = {
    responseCode: 200,
    result: JSON.stringify({ errcode: 401000, errmsg: 'Session not exists sessionid=secret_sid_123' })
  };
  let caught401000 = null;
  try {
    await NetworkClient.get('https://changjiang.yuketang.cn/v2/api/web/courses/list?identity=2&sessionid=secret', 'sessionid=secret', 'https://changjiang.yuketang.cn/');
  } catch (err) {
    caught401000 = err;
  }
  assert.ok(caught401000 instanceof AuthExpiredError);
  assert.strictEqual(isAuthExpiredError(caught401000), true);
  assert.strictEqual(caught401000.errcode, 401000);
  const diag = caught401000.diagnosticDetail();
  assert.ok(diag.includes('endpoint=/v2/api/web/courses/list'));
  assert.ok(diag.includes('errcode=401000'));
  assert.ok(!diag.includes('identity=2'));
  assert.ok(!diag.includes('secret_sid_123'));

  // 2. 切回 mock get 验证正常同步
  NetworkClient.get = async (url) => {
    if (url.includes('/courses/list')) {
      coursesCallCount++;
      if (transientAuthMode === 'recover' && coursesCallCount === 1) {
        throw new AuthExpiredError('登录态已失效，请重新登录', 401, '/v2/api/web/courses/list', 401000, 'Session_not_exists');
      }
      if (transientAuthMode === 'persist') {
        throw new AuthExpiredError('登录态已失效，请重新登录', 401, '/v2/api/web/courses/list', 401000, 'Session_not_exists');
      }
      return JSON.stringify({ data: { list: [{ classroom_id: 1, name: '雨课堂测试课', term: 202601 }] } });
    }
    if (url.includes('/classroom_archive')) return JSON.stringify({ data: { classrooms: [] } });
    if (url.includes('/logs/learn/1')) {
      return JSON.stringify({ data: { activities: [{ id: 123, type: 19, title: '测试作业', create_time: 1795000000000, content: { leaf_id: 456, score_d: 1796000000000 } }] } });
    }
    if (url.includes('/course/chapter')) {
      if (failChapter) throw new Error('chapter failed');
      return JSON.stringify({ data: { course_chapter: [] } });
    }
    throw new Error(url);
  };

  const svc = new SyncService();
  svc.yktAuthVerifyDelayMs = 0;

  const result = await svc.syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], {}, {});
  assert.strictEqual(result.canReplace, true);
  assert.strictEqual(result.items.length, 1);
  assert.strictEqual(result.items[0].id, 'hw-1-456');
  assert.strictEqual(result.items[0].title, '测试作业');
  assert.strictEqual(result.items[0].status, TodoStatus.NotStarted);
  assert.match(result.courseSignatures['1'], /^[0-9a-f]{8}$/);
  failChapter = true;
  const failedResult = await svc.syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], { '1': 'stale-sig' }, { '1': 123456 });
  assert.strictEqual(failedResult.courseSignatures['1'], undefined);
  assert.strictEqual(failedResult.courseFullSyncedAt['1'], undefined);
  failChapter = false;

  // 2.1 纯函数：detectDominantUniversityId 与 selectTermCourses
  assert.strictEqual(detectDominantUniversityId([], 3214), 3214);
  assert.strictEqual(detectDominantUniversityId([], 0), 0);
  assert.strictEqual(
    detectDominantUniversityId([
      { classroom_id: 1, university_id: 1001 },
      { classroom_id: 2, uv_id: 2002 },
      { classroom_id: 3, course: { university_id: 2002 } }
    ], 3214),
    2002
  );
  assert.strictEqual(detectDominantUniversityId([{ classroom_id: 1 }], 0), 0);

  assert.deepStrictEqual(selectTermCourses([], 202601), []);
  const multiTermCourses = [
    { classroom_id: 1, term: 202501 },
    { classroom_id: 2, term: 202601 },
    { classroom_id: 3, term: 202601 }
  ];
  assert.strictEqual(selectTermCourses(multiTermCourses, 202501).length, 1);
  assert.strictEqual(selectTermCourses(multiTermCourses, 0).length, 2);
  assert.strictEqual(selectTermCourses(multiTermCourses, 202701).length, 2); // 配置学期 0 命中回落最大数字 term
  const noTermCourses = [{ classroom_id: 10 }, { classroom_id: 11 }];
  assert.strictEqual(selectTermCourses(noTermCourses, 0).length, 2);

  // 2.2 瞬时 401000 抖动：延迟复核 courses/list 成功时自动重试整次同步
  coursesCallCount = 0;
  transientAuthMode = 'recover';
  const recovered = await svc.syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], {}, {});
  assert.strictEqual(recovered.canReplace, true);
  assert.strictEqual(recovered.items.length, 1);
  assert.strictEqual(coursesCallCount, 3); // 首次失败 + 复核成功 + 重试 syncYkt 成功

  // 2.3 持续 401000 失效：复核仍 401000 时抛出 AuthExpiredError 且保留脱敏诊断串
  coursesCallCount = 0;
  transientAuthMode = 'persist';
  let persistentErr = null;
  try {
    await svc.syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], {}, {});
  } catch (err) {
    persistentErr = err;
  }
  assert.ok(persistentErr instanceof AuthExpiredError);
  assert.ok(persistentErr.diagnosticDetail().includes('errcode=401000'));
  assert.strictEqual(coursesCallCount, 2); // 首次失败 + 复核失败

  // 3. 自定义 yktBaseUrl、按课透传 uv_id、type=19/20/5/9 路由、裸数字进度、旧坏链自愈
  const requestedUrls = [];
  const postedPayloads = [];
  NetworkClient.get = async (url) => {
    requestedUrls.push(url);
    if (url.includes('/courses/list')) {
      return JSON.stringify({
        data: {
          list: [
            { classroom_id: 101, name: '高等数学', term: 202602, university_id: 8801 },
            { classroom_id: 102, name: '大学物理', term: 202602, uv_id: 8802 },
            { classroom_id: 103, name: '默认校课', term: 202602 }
          ]
        }
      });
    }
    if (url.includes('/classroom_archive')) {
      return JSON.stringify({ data: { classrooms: [] } });
    }
    if (url.includes('/logs/learn/101')) {
      return JSON.stringify({
        data: {
          activities: [
            {
              id: 11,
              type: 19,
              title: '作业一',
              create_time: 1795000000000,
              content: { leaf_id: 1101, leaf_type_id: 9999, sku_id: 777, score_d: 1796000000000 }
            },
            {
              id: 12,
              type: 19,
              title: '无SKU作业',
              create_time: 1795000000000,
              content: { leaf_id: 1102, leaf_type_id: 8888 }
            },
            {
              id: 13,
              type: 20,
              title: '章节测验一',
              create_time: 1795000000000,
              content: { leaf_type_id: 5501 }
            },
            {
              id: 14,
              type: 20,
              title: '章节测验二',
              create_time: 1795000000000,
              content: { leaf_type_id: 5502 }
            },
            {
              id: 15,
              type: 5,
              title: '期末考试',
              courseware_id: 6601,
              create_time: 1795000000000
            },
            {
              id: 16,
              type: 9,
              title: '课程公告',
              courseware_id: 7701,
              create_time: 1795000000000
            }
          ]
        }
      });
    }
    if (url.includes('/logs/learn/102')) {
      return JSON.stringify({
        data: {
          activities: [
            {
              id: 21,
              type: 19,
              title: '物理作业',
              create_time: 1795000000000,
              content: { leaf_id: 2201, leaf_type_id: 9000, sku_id: 333 }
            }
          ]
        }
      });
    }
    if (url.includes('/logs/learn/103')) {
      return JSON.stringify({
        data: {
          activities: [
            {
              id: 31,
              type: 19,
              title: '裸数字进度作业',
              create_time: 1795000000000,
              content: { leaf_id: 3301, sku_id: 444 }
            }
          ]
        }
      });
    }
    if (url.includes('/course/chapter')) {
      if (url.includes('cid=101')) {
        return JSON.stringify({
          data: {
            course_chapter: [
              {
                section_leaf_list: [
                  { id: 11010, name: '作业一' },
                  { id: 55010, name: '章节测验一' }
                ]
              }
            ]
          }
        });
      }
      return JSON.stringify({ data: { course_chapter: [] } });
    }
    throw new Error(`unexpected url: ${url}`);
  };
  NetworkClient.postJson = async (url, _cookie, _referer, body) => {
    requestedUrls.push(url);
    postedPayloads.push({ url, body: JSON.parse(body) });
    if (url.includes('cid=101')) {
      return JSON.stringify({
        data: {
          leaf_schedules: {
            11010: { done: 1, total: 3 },
            1102: { done: 2, total: 2 },
            55010: { done: 1, total: 0 },
            5502: { done: 0, total: 1 },
            6601: 1
          }
        }
      });
    }
    if (url.includes('cid=102')) {
      return JSON.stringify({ data: { leaf_schedules: { 2201: { done: 0, total: 2 } } } });
    }
    return JSON.stringify({ data: { leaf_schedules: { 3301: 2 } } });
  };

  const multiRes = await svc.syncYkt(
    'sessionid=test; csrftoken=test',
    0,
    0,
    [],
    {},
    {},
    'https://pro.yuketang.cn/'
  );
  assert.strictEqual(multiRes.effectiveTerm, 202602);
  assert.strictEqual(multiRes.detectedUniversityId, 8801);
  assert.ok(requestedUrls.every((u) => u.startsWith('https://pro.yuketang.cn/')));
  assert.ok(requestedUrls.some((u) => u.includes('/logs/learn/101') && u.includes('uv_id=8801')));
  assert.ok(requestedUrls.some((u) => u.includes('/logs/learn/102') && u.includes('uv_id=8802')));
  assert.ok(requestedUrls.some((u) => u.includes('/logs/learn/103') && u.includes('uv_id=8801')));
  assert.ok(requestedUrls.some((u) => u.includes('/course/chapter?cid=101') && u.includes('uv_id=8801')));
  assert.ok(requestedUrls.some((u) => u.includes('/course/chapter?cid=102') && u.includes('uv_id=8802')));
  const post102 = postedPayloads.find((p) => p.url.includes('cid=102'));
  assert.strictEqual(post102.body.uv_id, 8802);

  const byTitle = {};
  for (const item of multiRes.items) {
    byTitle[item.title] = item;
  }
  // type=19 使用 chapterLeaf.id (11010) 与 skuId (777)，严禁使用 leaf_type_id (9999)
  assert.strictEqual(
    byTitle['作业一'].sourceUrl,
    'https://pro.yuketang.cn/v2/web/cloud/student/exercise/101/11010/777'
  );
  assert.strictEqual(byTitle['作业一'].status, TodoStatus.InProgress);
  // type=19 缺少 sku_id 时回落 studentLogUrl，使用该课 effectiveUvId (8801)
  assert.strictEqual(
    byTitle['无SKU作业'].sourceUrl,
    'https://pro.yuketang.cn/v2/web/studentLog/101?university_id=8801&platform_id=3&classroom_id=101'
  );
  assert.strictEqual(byTitle['无SKU作业'].status, TodoStatus.Completed);
  // type=20 同时有 leafTypeId 与 leafId
  assert.strictEqual(
    byTitle['章节测验一'].sourceUrl,
    'https://pro.yuketang.cn/v2/web/exam/101/5501?leaf_id=55010'
  );
  assert.strictEqual(byTitle['章节测验一'].status, TodoStatus.Completed);
  // type=20 仅有 leafTypeId
  assert.strictEqual(
    byTitle['章节测验二'].sourceUrl,
    'https://pro.yuketang.cn/v2/web/exam/101/5502'
  );
  assert.strictEqual(byTitle['章节测验二'].status, TodoStatus.NotStarted);
  // type=5 考试 & type=9 公告 & 裸数字进度维持 Unknown
  assert.strictEqual(byTitle['期末考试'].sourceUrl, 'https://pro.yuketang.cn/v2/web/exam/101/6601');
  assert.strictEqual(byTitle['期末考试'].status, TodoStatus.Unknown);
  assert.strictEqual(
    byTitle['课程公告'].sourceUrl,
    'https://pro.yuketang.cn/v2/web/noticeView/101/7701?identity=0&type=9'
  );
  assert.strictEqual(byTitle['裸数字进度作业'].status, TodoStatus.Unknown);

  // 2.3 增量复用旧缓存时自动修复老缓存中的坏链（不拉章节树也会用 content.leaf_id 修复）
  const staleCachedItem = new TodoItem();
  staleCachedItem.id = 'hw-102-2201';
  staleCachedItem.kind = TodoKind.Homework;
  staleCachedItem.title = '物理作业';
  staleCachedItem.classroomId = 102;
  staleCachedItem.sourceUrl = 'https://changjiang.yuketang.cn/v2/web/exercise/102/9000/333';
  const repairedRes = await svc.syncYkt(
    'sessionid=test; csrftoken=test',
    202602,
    0,
    [staleCachedItem],
    { '102': multiRes.courseSignatures['102'] },
    { '102': Date.now() },
    'https://huanghe.yuketang.cn'
  );
  const repaired102 = repairedRes.items.find((item) => item.id === 'hw-102-2201');
  assert.strictEqual(
    repaired102.sourceUrl,
    'https://huanghe.yuketang.cn/v2/web/cloud/student/exercise/102/2201/333'
  );

  // 5. AppStore.ets 静态/逻辑校验：代际隔离、防旧会话回写、重登闭环及客观失效提示
  const root = path.resolve(__dirname, '..');
  const appStoreSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/viewmodel/AppStore.ets'), 'utf8');
  assert.ok(appStoreSrc.includes('yktSessionGeneration'), 'AppStore 应包含 yktSessionGeneration 代际隔离');
  assert.ok(appStoreSrc.includes('lastExpiredYktSessionId'), 'AppStore 应包含 lastExpiredYktSessionId 防旧会话回写');
  assert.ok(appStoreSrc.includes('adoptYktSessionAndRefresh'), 'AppStore 应包含 adoptYktSessionAndRefresh 闭环');
  assert.ok(appStoreSrc.includes('雨课堂服务端会话已失效'), 'AppStore 应使用客观的雨课堂失效提示文案');

  const loginViewSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/view/AccountLoginView.ets'), 'utf8');
  assert.ok(loginViewSrc.includes("clearSourceCookies('ykt')"), 'AccountLoginView 打开失效雨课堂页时应清理旧 Cookie');
  assert.ok(loginViewSrc.includes('adoptYktSessionAndRefresh'), 'AccountLoginView 应调用 adoptYktSessionAndRefresh');

  NetworkClient.postJson = realPostJson;
  console.log('雨课堂同步与无原生加密库签名测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
