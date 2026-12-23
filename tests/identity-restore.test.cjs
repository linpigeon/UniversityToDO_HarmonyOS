require('../tools/test-runtime.cjs');
const assert = require('assert');
const { selectIdentityName } = require('../entry/src/main/ets/service/IdentitySelection.ets');
const { finishRestore } = require('../entry/src/main/ets/service/RestoreCompletion.ets');
assert.strictEqual(selectIdentityName('', { jw: '教务姓名', ykt: '雨课堂姓名' }, { ykt: true }), '教务姓名');
assert.strictEqual(selectIdentityName('自定义', { jw: '教务姓名' }, {}), '自定义');
assert.strictEqual(selectIdentityName('', { ykt: '失效账号', chaoxing: '学习通姓名' }, { ykt: false, chaoxing: true }), '学习通姓名');
assert.strictEqual(selectIdentityName('', { ykt: '失效账号' }, { ykt: false }), 'UniversityToDo');
assert.strictEqual(selectIdentityName('', { ykt: '失效账号' }, { ykt: false }, 'lin'), 'lin');
assert.strictEqual(selectIdentityName('自定义昵称', {}, {}, 'lin'), '自定义昵称');
assert.strictEqual(selectIdentityName('', { jw: '教务姓名' }, {}, 'lin'), '教务姓名');
(async () => {
  let reminders = false;
  const warnings = await finishRestore(async () => { throw Error('系统故障'); }, async () => { reminders = true; return '通知未启用'; });
  assert.ok(reminders);
  assert.strictEqual(warnings.length, 2);
  assert.strictEqual((await finishRestore(async () => '', async () => '')).length, 0);
  console.log('身份选择与恢复收尾测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
