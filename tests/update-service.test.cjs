require('../tools/test-runtime.cjs');
const Module = require('module');
let market = 'new';
let gitCalls = 0;
let gitFail = false;
let marketVersion = '1.5.0';
const marketApi = {
  UpdateAvailableCode: { LATER_VERSION_EXIST: 1 },
  checkAppUpdate: async () => {
    if (market === 'error') throw Error('market');
    return { updateAvailable: market === 'new' ? 1 : 0, versionName: marketVersion };
  }
};
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.AppGalleryKit') return { updateManager: marketApi };
  if (name === '@kit.AbilityKit') return { bundleManager: { BundleFlag: { GET_BUNDLE_INFO_DEFAULT: 0 }, getBundleInfoForSelf: async () => ({ versionName: '1.4.7' }) } };
  if (name.startsWith('@kit.')) return {};
  if (name === './NetworkClient') return { NetworkClient: { get: async () => {
    gitCalls++;
    if (gitFail) throw Error('network');
    return JSON.stringify({ tag_name: 'v1.5.0', assets: [{ name: 'update.hap', browser_download_url: 'https://gitcode.com/gcw_Dt5aZ2Tj/UniversityToDO_HarmonyOS/releases/download/v1.5.0/update.hap' }] });
  } } };
  return original.call(this, name, ...args);
};
const assert = require('assert');
const { checkAppUpdate } = require('../entry/src/main/ets/service/UpdateService.ets');
(async () => {
  const result = await checkAppUpdate({});
  assert.strictEqual(result.source, 'market');
  assert.strictEqual(result.version, '1.5.0');
  assert.strictEqual(gitCalls, 0);
  marketVersion = undefined;
  assert.strictEqual((await checkAppUpdate({})).version, '');
  market = 'none';
  assert.strictEqual((await checkAppUpdate({})).source, 'gitcode');
  market = 'error';
  assert.strictEqual((await checkAppUpdate({})).source, 'gitcode');
  gitFail = true;
  await assert.rejects(checkAppUpdate({}), /两个更新渠道/);
  console.log('应用市场与 GitCode 更新优先级测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
