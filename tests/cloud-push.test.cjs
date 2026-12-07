require('../tools/test-runtime.cjs');
const assert = require('assert');
const Module = require('module');
const calls = [];
let responseCode = 200;
let responseBody = '{"ok":true}';
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { PUT: 'PUT', DELETE: 'DELETE', POST: 'POST' },
        HttpDataType: { STRING: 'STRING' },
        createHttp: () => ({
          request: async (url, options) => {
            calls.push({ url, options });
            return { responseCode, result: responseCode === 200 ? responseBody : '{"error":"denied"}' };
          },
          destroy: () => {}
        })
      }
    };
  }
  return original.call(this, name, ...args);
};
const {
  CloudPushRegistration,
  CloudPushService,
  hasCloudPushSource,
  normalizeCloudPushUrl,
  parseCloudPushPollResult
} = require('../entry/src/main/ets/service/CloudPushService.ets');

(async () => {
  assert.strictEqual(normalizeCloudPushUrl(' https://push.example.com/ '), 'https://push.example.com');
  assert.strictEqual(normalizeCloudPushUrl('http://127.0.0.1:8080/'), 'http://127.0.0.1:8080');
  assert.strictEqual(hasCloudPushSource(false, false, ''), false);
  assert.strictEqual(hasCloudPushSource(false, false, 'student-1'), true);
  assert.strictEqual(hasCloudPushSource(false, true, ''), true);
  assert.strictEqual(hasCloudPushSource(true, false, ''), true);
  assert.strictEqual(hasCloudPushSource(false, false, '', true), true);
  assert.strictEqual(hasCloudPushSource(false, false, '', false), false);
  assert.throws(() => normalizeCloudPushUrl('http://push.example.com'), /https/);
  assert.throws(() => normalizeCloudPushUrl('https://user@push.example.com'), /无效/);

  const registration = new CloudPushRegistration();
  registration.pushToken = 'token';
  registration.termStartDate = '2026-09-01';
  registration.sessions.ykt = 'cookie';
  registration.sessions.water = 'water-cookie';
  registration.utility.electricityAccount = 'student-1';
  registration.utility.electricityLowThreshold = 15;
  registration.utility.notifyElectricityLowBalance = true;
  registration.utility.notifyWaterBill = false;
  registration.reminders.dueSoonMinutes = 30;
  registration.reminders.classReminderMinutes = 10;
  registration.todos = [{ id: 'manual-1', title: '测试待办' }];
  registration.schedule.items = [{ id: 'class-1', name: '测试课程' }];
  registration.localState.done = ['manual-1'];
  await CloudPushService.register('https://push.example.com', 'device-1', 'a'.repeat(32), registration);
  assert.strictEqual(calls[0].url, 'https://push.example.com/v1/devices/device-1');
  assert.strictEqual(calls[0].options.method, 'PUT');
  assert.strictEqual(calls[0].options.header.Authorization, `Bearer ${'a'.repeat(32)}`);
  assert.deepStrictEqual(JSON.parse(calls[0].options.extraData).sessions, { ykt: 'cookie', water: 'water-cookie' });
  const utility = JSON.parse(calls[0].options.extraData).utility;
  assert.strictEqual(utility.electricityAccount, 'student-1');
  assert.strictEqual(utility.electricityLowThreshold, 15);
  assert.strictEqual(utility.notifyElectricityLowBalance, true);
  assert.strictEqual(utility.notifyWaterBill, false);
  const payload = JSON.parse(calls[0].options.extraData);
  assert.strictEqual(payload.contractVersion, 2);
  assert.strictEqual(payload.termStartDate, '2026-09-01');
  assert.strictEqual(payload.reminders.dueSoonMinutes, 30);
  assert.strictEqual(payload.reminders.classReminderMinutes, 10);
  assert.strictEqual(payload.todos[0].title, '测试待办');
  assert.strictEqual(payload.schedule.items[0].name, '测试课程');
  assert.deepStrictEqual(payload.localState.done, ['manual-1']);
  const pollNormal = await CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32));
  assert.strictEqual(pollNormal.skipped, false);
  assert.strictEqual(pollNormal.pushError, '');
  assert.strictEqual(calls[1].url, 'https://push.example.com/v1/devices/device-1/poll');
  assert.strictEqual(calls[1].options.readTimeout, 45000);
  assert.strictEqual(calls[1].options.extraData, '{}');

  responseBody = '{"skipped":true}';
  const pollSkipped = await CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32));
  assert.strictEqual(pollSkipped.skipped, true);
  assert.strictEqual(pollSkipped.pushError, '');

  responseBody = '{"id":"device-1","pushError":"  Push Kit Token 无效（80300007）  "}';
  const pollErr = await CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32));
  assert.strictEqual(pollErr.skipped, false);
  assert.strictEqual(pollErr.pushError, 'Push Kit Token 无效（80300007）');
  responseBody = '{"ok":true}';

  const parsedBad = parseCloudPushPollResult('{malformed-json');
  assert.strictEqual(parsedBad.skipped, false);
  assert.strictEqual(parsedBad.pushError, '');
  const parsedArray = parseCloudPushPollResult('[]');
  assert.strictEqual(parsedArray.skipped, false);
  assert.strictEqual(parsedArray.pushError, '');

  await CloudPushService.remove('https://push.example.com', 'device-1', 'a'.repeat(32));
  assert.strictEqual(calls[4].options.method, 'DELETE');
  responseCode = 401;
  await assert.rejects(CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32)), /HTTP 401：denied/);
  console.log('云推送地址校验、注册、轮询和删除测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
