require('../tools/test-runtime.cjs');
const assert = require('assert');
const { AppSettings } = require('../entry/src/main/ets/model/AppSettings.ets');
const settings = AppSettings.from({
  autoCheckUpdates: true,
  wallpaperTransparency: 65,
  electricityLowBalanceThreshold: 26,
  notifyElectricityLowBalance: false,
  showWaterHistory: true,
  notifyWaterBill: false,
  watchBundleName: 'com.example.universityreminder.merged',
  watchFingerprint: 'abc',
  cloudPushEnabled: true,
  cloudPushUrl: 'https://push.example.com',
  cloudPushDeviceId: 'device-test'
});
assert.strictEqual(settings.autoCheckUpdates, true);
assert.strictEqual(settings.wallpaperTransparency, 65);
assert.strictEqual(settings.electricityLowBalanceThreshold, 26);
assert.strictEqual(settings.notifyElectricityLowBalance, false);
assert.strictEqual(settings.showWaterHistory, true);
assert.strictEqual(settings.notifyWaterBill, false);
assert.strictEqual(settings.watchFingerprint, 'abc');
assert.strictEqual(settings.cloudPushEnabled, true);
assert.strictEqual(settings.cloudPushUrl, 'https://push.example.com');
assert.strictEqual(settings.cloudPushDeviceId, 'device-test');
assert.strictEqual(settings.term, 202601);
assert.strictEqual(new AppSettings().autoCheckUpdates, false);
assert.strictEqual(new AppSettings().cloudPushEnabled, false);
assert.strictEqual(new AppSettings().cloudPushUrl, '');
assert.strictEqual(new AppSettings().notifyWaterBill, true);
assert.strictEqual(new AppSettings().immersiveGlassEnabled, true);
assert.strictEqual(settings.immersiveGlassEnabled, true);
assert.strictEqual(AppSettings.from({ immersiveGlassEnabled: false }).immersiveGlassEnabled, false);
console.log('设置模型兼容测试通过');
