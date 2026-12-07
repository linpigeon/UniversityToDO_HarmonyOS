require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
let failChapter = false;
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.CryptoArchitectureKit') throw new Error('同步不应依赖设备加密库');
  if (name === './NetworkClient') return {
    NetworkClient: {
      get: async (url) => {
        if (url.includes('/courses/list')) return JSON.stringify({ data: { list: [{ classroom_id: 1, name: '雨课堂测试课', term: 202601 }] } });
        if (url.includes('/classroom_archive')) return JSON.stringify({ data: { classrooms: [] } });
        if (url.includes('/logs/learn/1')) return JSON.stringify({ data: { activities: [{ id: 123, type: 19, title: '测试作业', create_time: 1795000000000, content: { leaf_id: 456, score_d: 1796000000000 } }] } });
        if (url.includes('/course/chapter')) {
          if (failChapter) throw new Error('chapter failed');
          return JSON.stringify({ data: { course_chapter: [] } });
        }
        throw new Error(url);
      },
      postJson: async () => JSON.stringify({ data: { leaf_schedules: { 456: { done: 0, total: 1 } } } })
    },
    cookieValue: (cookie, name) => name === 'csrftoken' ? 'test' : 'session'
  };
  return original.call(this, name, ...args);
};
const { SyncService } = require('../entry/src/main/ets/service/SyncService.ets');
const { TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');
(async () => {
  const result = await new SyncService().syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], {}, {});
  assert.strictEqual(result.canReplace, true);
  assert.strictEqual(result.items.length, 1);
  assert.strictEqual(result.items[0].id, 'hw-1-456');
  assert.strictEqual(result.items[0].title, '测试作业');
  assert.strictEqual(result.items[0].status, TodoStatus.NotStarted);
  assert.match(result.courseSignatures['1'], /^[0-9a-f]{8}$/);
  failChapter = true;
  const failedResult = await new SyncService().syncYkt('sessionid=test; csrftoken=test', 202601, 3214, [], {}, {});
  assert.strictEqual(failedResult.courseSignatures['1'], undefined);
  console.log('雨课堂同步与无原生加密库签名测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
