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
        RequestMethod: { PUT: 'PUT', PATCH: 'PATCH', DELETE: 'DELETE', POST: 'POST' },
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
  CloudPushDevicePatch,
  CloudPushExternalChannel,
  CloudPushRegistration,
  CloudPushService,
  hasCloudPushSource,
  normalizeCloudPushCategory,
  normalizeCloudPushProfile,
  normalizeCloudPushUrl,
  parseCloudPushPollResult
} = require('../entry/src/main/ets/service/CloudPushService.ets');

(async () => {
  assert.strictEqual(normalizeCloudPushUrl(' https://push.example.com/ '), 'https://push.example.com');
  assert.strictEqual(normalizeCloudPushUrl('https://push.example.com:8443/'), 'https://push.example.com:8443');
  assert.strictEqual(normalizeCloudPushUrl('http://127.0.0.1:8080/'), 'http://127.0.0.1:8080');
  assert.strictEqual(normalizeCloudPushCategory('HUAWEI_DIRECT'), 'huawei_direct');
  assert.strictEqual(normalizeCloudPushCategory('invalid-cat'), 'auto');
  assert.strictEqual(normalizeCloudPushProfile(' release '), 'release');
  assert.strictEqual(normalizeCloudPushProfile('bad profile!'), '');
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
  registration.yktBaseUrl = 'https://pro.yuketang.cn/';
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
  assert.strictEqual(payload.contractVersion, 3);
  assert.strictEqual(payload.pushEnabled, true);
  assert.strictEqual(payload.pushCategory, 'auto');
  assert.strictEqual(payload.enableSseNotifications, true);
  assert.strictEqual(Object.prototype.hasOwnProperty.call(payload, 'pushProfile'), false);
  assert.strictEqual(payload.termStartDate, '2026-09-01');
  assert.strictEqual(payload.yktBaseUrl, 'https://pro.yuketang.cn');
  assert.strictEqual(payload.reminders.dueSoonMinutes, 30);
  assert.strictEqual(payload.reminders.classReminderMinutes, 10);
  assert.strictEqual(payload.todos[0].title, '测试待办');
  assert.strictEqual(payload.schedule.items[0].name, '测试课程');
  assert.deepStrictEqual(payload.localState.done, ['manual-1']);

  const dottedReg = new CloudPushRegistration();
  dottedReg.pushToken = 'token-2';
  dottedReg.pushCategory = 'huawei_relay';
  dottedReg.pushProfile = 'release';
  dottedReg.pushEnabled = false;
  dottedReg.enableSseNotifications = false;
  await CloudPushService.register('https://push.example.com:8443', 'harmony.dev_1', 'a'.repeat(32), dottedReg);
  const dottedCall = calls[calls.length - 1];
  assert.strictEqual(dottedCall.url, 'https://push.example.com:8443/v1/devices/harmony.dev_1');
  const dottedPayload = JSON.parse(dottedCall.options.extraData);
  assert.strictEqual(dottedPayload.contractVersion, 3);
  assert.strictEqual(dottedPayload.pushCategory, 'huawei_relay');
  assert.strictEqual(dottedPayload.pushProfile, 'release');
  assert.strictEqual(dottedPayload.pushEnabled, false);
  assert.strictEqual(dottedPayload.enableSseNotifications, false);

  const patch = new CloudPushDevicePatch();
  patch.pushEnabled = false;
  patch.pushCategory = 'sse_only';
  patch.pushProfile = 'debug';
  patch.enableSseNotifications = true;
  await CloudPushService.patchDeviceSettings('https://push.example.com:8443', 'harmony.dev_1', 'a'.repeat(32), patch);
  const patchCall = calls[calls.length - 1];
  assert.strictEqual(patchCall.url, 'https://push.example.com:8443/v1/devices/harmony.dev_1');
  assert.strictEqual(patchCall.options.method, 'PATCH');
  const patchBody = JSON.parse(patchCall.options.extraData);
  assert.strictEqual(patchBody.pushEnabled, false);
  assert.strictEqual(patchBody.pushCategory, 'sse_only');
  assert.strictEqual(patchBody.pushProfile, 'debug');
  assert.strictEqual(patchBody.enableSseNotifications, true);
  assert.strictEqual(Object.prototype.hasOwnProperty.call(patchBody, 'channels'), false);

  const channelReg = new CloudPushRegistration();
  channelReg.pushToken = 'token-3';
  const ch = new CloudPushExternalChannel();
  ch.type = 'ntfy';
  ch.url = 'https://ntfy.sh/utodo-test';
  ch.token = 'tk_123';
  ch.name = '鸿蒙端 ntfy';
  ch.enabled = true;
  channelReg.channels = [ch];
  await CloudPushService.register('https://push.example.com', 'device-ch', 'a'.repeat(32), channelReg);
  const channelRegBody = JSON.parse(calls[calls.length - 1].options.extraData);
  assert.strictEqual(channelRegBody.channels.length, 1);
  assert.strictEqual(channelRegBody.channels[0].type, 'ntfy');
  assert.strictEqual(channelRegBody.channels[0].url, 'https://ntfy.sh/utodo-test');
  assert.strictEqual(channelRegBody.channels[0].token, 'tk_123');

  const clearPatch = new CloudPushDevicePatch();
  clearPatch.channels = [];
  await CloudPushService.patchDeviceSettings('https://push.example.com', 'device-ch', 'a'.repeat(32), clearPatch);
  const clearPatchBody = JSON.parse(calls[calls.length - 1].options.extraData);
  assert.deepStrictEqual(clearPatchBody.channels, []);
  const pollNormal = await CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32));
  assert.strictEqual(pollNormal.skipped, false);
  assert.strictEqual(pollNormal.pushError, '');
  const pollCall = calls[calls.length - 1];
  assert.strictEqual(pollCall.url, 'https://push.example.com/v1/devices/device-1/poll');
  assert.strictEqual(pollCall.options.readTimeout, 45000);
  assert.strictEqual(pollCall.options.extraData, '{}');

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
  assert.strictEqual(calls[calls.length - 1].options.method, 'DELETE');
  responseCode = 401;
  await assert.rejects(CloudPushService.poll('https://push.example.com', 'device-1', 'a'.repeat(32)), /HTTP 401：denied/);
  console.log('云推送 v3 协议、地址校验、注册、PATCH 策略、轮询和删除测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
