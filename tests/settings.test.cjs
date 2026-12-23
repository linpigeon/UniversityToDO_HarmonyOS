require('../tools/test-runtime.cjs');
const assert = require('assert');
const {
  AppSettings,
  DEFAULT_YKT_BASE_URL,
  YKT_BASE_URL_PRESETS,
  isValidJwUrl,
  isValidYktBaseUrl,
  normalizeYktBaseUrl
} = require('../entry/src/main/ets/model/AppSettings.ets');

const settings = AppSettings.from({
  autoCheckUpdates: true,
  wallpaperTransparency: 65,
  electricityLowBalanceThreshold: 26,
  notifyElectricityLowBalance: false,
  showWaterHistory: true,
  notifyWaterBill: false,
  watchBundleName: 'com.CompanyName.UniversityTodos',
  watchFingerprint: 'abc',
  cloudPushEnabled: true,
  cloudPushUrl: 'https://push.example.com',
  cloudPushDeviceId: 'device-test',
  cloudSyncEnabled: true,
  cloudSyncUrl: 'https://sync.example.com:8443',
  cloudSyncDeviceId: 'sync-device-test'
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
assert.strictEqual(settings.cloudSyncEnabled, true);
assert.strictEqual(settings.cloudSyncUrl, 'https://sync.example.com:8443');
assert.strictEqual(settings.cloudSyncDeviceId, 'sync-device-test');

// 新用户通用高校默认值
const fresh = new AppSettings();
assert.strictEqual(fresh.campusProfile, 'general');
assert.strictEqual(fresh.universityId, 0);
assert.strictEqual(fresh.term, 0);
assert.strictEqual(fresh.enableChaoxing, true);
assert.strictEqual(fresh.enablePigai, true);
assert.strictEqual(fresh.enableJwAcademic, true);
assert.strictEqual(fresh.enableUtilityModule, false);
assert.strictEqual(fresh.enableZcstCampusServices, false);
assert.strictEqual(fresh.yktBaseUrl, DEFAULT_YKT_BASE_URL);
assert.strictEqual(fresh.schoolOaUrl, '');
assert.strictEqual(fresh.autoCheckUpdates, false);
assert.strictEqual(fresh.cloudPushEnabled, false);
assert.strictEqual(fresh.cloudPushUrl, '');
assert.strictEqual(fresh.cloudSyncEnabled, false);
assert.strictEqual(fresh.cloudSyncUrl, '');
assert.strictEqual(fresh.cloudSyncDeviceId, '');
assert.strictEqual(fresh.notifyWaterBill, true);
assert.strictEqual(fresh.immersiveGlassEnabled, true);

const emptyFrom = AppSettings.from({});
assert.strictEqual(emptyFrom.campusProfile, 'general');
assert.strictEqual(emptyFrom.universityId, 0);
assert.strictEqual(emptyFrom.term, 0);
assert.strictEqual(emptyFrom.enableUtilityModule, false);
assert.strictEqual(emptyFrom.enableZcstCampusServices, false);
assert.strictEqual(emptyFrom.yktBaseUrl, DEFAULT_YKT_BASE_URL);
assert.strictEqual(AppSettings.from({ cloudSyncUrl: '  ' }).cloudSyncUrl, '');
assert.strictEqual(AppSettings.from({}).cloudSyncEnabled, false);
assert.strictEqual(AppSettings.from({}).cloudSyncDeviceId, '');
assert.strictEqual(settings.immersiveGlassEnabled, true);
assert.strictEqual(AppSettings.from({ immersiveGlassEnabled: false }).immersiveGlassEnabled, false);

// 老珠科配置自动迁移
const zcstByUv = AppSettings.from({ universityId: 3214, term: 202601 });
assert.strictEqual(zcstByUv.campusProfile, 'zcst');
assert.strictEqual(zcstByUv.universityId, 3214);
assert.strictEqual(zcstByUv.term, 202601);
assert.strictEqual(zcstByUv.enableUtilityModule, true);
assert.strictEqual(zcstByUv.enableZcstCampusServices, true);

const zcstByElec = AppSettings.from({ electricityAccount: '20220001' });
assert.strictEqual(zcstByElec.campusProfile, 'zcst');
assert.strictEqual(zcstByElec.enableUtilityModule, true);
assert.strictEqual(zcstByElec.enableZcstCampusServices, true);

const zcstByPortal = AppSettings.from({ portalUrl: 'https://my.zcst.edu.cn/home' });
assert.strictEqual(zcstByPortal.campusProfile, 'zcst');
assert.strictEqual(zcstByPortal.enableUtilityModule, true);
assert.strictEqual(zcstByPortal.enableZcstCampusServices, true);

const zcstByJw = AppSettings.from({ jwUrl: 'https://jw.zcst.edu.cn/' });
assert.strictEqual(zcstByJw.campusProfile, 'zcst');
assert.strictEqual(zcstByJw.enableUtilityModule, true);
assert.strictEqual(zcstByJw.enableZcstCampusServices, true);

// 显式字段优先于老珠科迁移默认值
const zcstExplicitOff = AppSettings.from({ universityId: 3214, enableUtilityModule: false });
assert.strictEqual(zcstExplicitOff.campusProfile, 'zcst');
assert.strictEqual(zcstExplicitOff.enableUtilityModule, false);
assert.strictEqual(zcstExplicitOff.enableZcstCampusServices, true);

const generalExplicit = AppSettings.from({ campusProfile: 'general', universityId: 3214 });
assert.strictEqual(generalExplicit.campusProfile, 'general');
assert.strictEqual(generalExplicit.enableUtilityModule, false);
assert.strictEqual(generalExplicit.enableZcstCampusServices, false);

const modulesCustom = AppSettings.from({
  campusProfile: 'zcst',
  enableChaoxing: false,
  enablePigai: false,
  enableJwAcademic: false,
  enableUtilityModule: false,
  enableZcstCampusServices: false,
  schoolOaUrl: ' https://oa.example.edu.cn/home '
});
assert.strictEqual(modulesCustom.campusProfile, 'zcst');
assert.strictEqual(modulesCustom.enableChaoxing, false);
assert.strictEqual(modulesCustom.enablePigai, false);
assert.strictEqual(modulesCustom.enableJwAcademic, false);
assert.strictEqual(modulesCustom.enableUtilityModule, false);
assert.strictEqual(modulesCustom.enableZcstCampusServices, false);
assert.strictEqual(modulesCustom.schoolOaUrl, 'https://oa.example.edu.cn/home');

// 雨课堂站点预设与校验
assert.strictEqual(DEFAULT_YKT_BASE_URL, 'https://changjiang.yuketang.cn');
assert.strictEqual(YKT_BASE_URL_PRESETS.length, 4);
assert.strictEqual(isValidYktBaseUrl('https://changjiang.yuketang.cn'), true);
assert.strictEqual(isValidYktBaseUrl('https://pro.yuketang.cn/'), true);
assert.strictEqual(isValidYktBaseUrl('https://huanghe.yuketang.cn'), true);
assert.strictEqual(isValidYktBaseUrl('https://www.yuketang.cn'), true);
assert.strictEqual(isValidYktBaseUrl('https://yuketang.cn'), true);
assert.strictEqual(isValidYktBaseUrl('http://changjiang.yuketang.cn'), false);
assert.strictEqual(isValidYktBaseUrl('https://evil-yuketang.cn'), false);
assert.strictEqual(isValidYktBaseUrl('https://yuketang.cn.evil.com'), false);
assert.strictEqual(isValidYktBaseUrl('https://pro. yuketang.cn'), false);
assert.strictEqual(isValidYktBaseUrl('https://evil.com@pro.yuketang.cn'), false);
assert.strictEqual(isValidYktBaseUrl('https://pro.yuketang.cn/web'), false);
assert.strictEqual(isValidYktBaseUrl(''), false);

assert.strictEqual(normalizeYktBaseUrl('  https://PRO.YUKETANG.CN///  '), 'https://pro.yuketang.cn');
assert.strictEqual(normalizeYktBaseUrl('https://evil.com'), DEFAULT_YKT_BASE_URL);
assert.strictEqual(normalizeYktBaseUrl('   '), DEFAULT_YKT_BASE_URL);
assert.strictEqual(AppSettings.from({ yktBaseUrl: 'https://huanghe.yuketang.cn/' }).yktBaseUrl, 'https://huanghe.yuketang.cn');
assert.strictEqual(AppSettings.from({ yktBaseUrl: 'http://bad.example.com' }).yktBaseUrl, DEFAULT_YKT_BASE_URL);

// 教务 / 门户 URL 校验
assert.strictEqual(isValidJwUrl('https://jw.zcst.edu.cn/'), true);
assert.strictEqual(isValidJwUrl('http://jw.example.edu.cn:8080/jwglxt'), true);
assert.strictEqual(isValidJwUrl('http://10.10.1.5/jw'), true);
assert.strictEqual(isValidJwUrl(''), false);
assert.strictEqual(isValidJwUrl('   '), false);
assert.strictEqual(isValidJwUrl('jw.example.edu.cn'), false);
assert.strictEqual(isValidJwUrl('ftp://jw.example.edu.cn'), false);
assert.strictEqual(isValidJwUrl('javascript:alert(1)'), false);
assert.strictEqual(isValidJwUrl('https://'), false);
assert.strictEqual(isValidJwUrl('https://jw.edu.cn/a b'), false);
assert.strictEqual(isValidJwUrl('https://user@jw.edu.cn'), false);
assert.strictEqual(isValidJwUrl('https://jw.edu.cn?x="><script>'), false);
assert.strictEqual(isValidJwUrl('https://jw.edu.cn:99999'), false);

console.log('设置模型兼容测试通过');
