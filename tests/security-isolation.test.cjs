require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const vm = require('vm');

const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name === '@ohos.zlib') return {};
  if (name.startsWith('@kit.')) return {};
  return originalLoad.call(this, name, ...args);
};

const {
  ORIGIN_COOKIE_PREFIX,
  extractOrigin,
  normalizeCookiePairs,
  encodeOriginCookies,
  decodeOriginCookies,
  cookieForUrl
} = require('../entry/src/main/ets/service/CookieJar.ets');
const { BackupService } = require('../entry/src/main/ets/service/BackupService.ets');
const { RESTORE_EPOCH, putIfCurrent } = require('../entry/src/main/ets/data/StorageMigration.ets');
const { AcademicService } = require('../entry/src/main/ets/service/AcademicService.ets');

// 1. CookieJar multi-origin isolation
assert.strictEqual(extractOrigin('HTTPS://Mapp.ZCST.edu.cn/a/b?x=1#top'), 'https://mapp.zcst.edu.cn');
assert.strictEqual(extractOrigin('http://i.chaoxing.com:8080/home'), 'http://i.chaoxing.com:8080');
assert.strictEqual(extractOrigin('about:blank'), '');
assert.strictEqual(extractOrigin(''), '');

assert.strictEqual(normalizeCookiePairs(' a=1 ; ; =bad; b=2; a=3 ; invalid '), 'a=3; b=2');

assert.strictEqual(encodeOriginCookies({}), '');
assert.strictEqual(encodeOriginCookies({ 'https://mapp.zcst.edu.cn': '   ' }), '');

const singleOrigin = encodeOriginCookies({
  'https://mapp.zcst.edu.cn': 'JSESSIONID=water123; route=abc'
});
assert.strictEqual(singleOrigin, 'JSESSIONID=water123; route=abc');
assert.strictEqual(singleOrigin.startsWith(ORIGIN_COOKIE_PREFIX), false);

const multiOrigin = encodeOriginCookies({
  'https://mapp.zcst.edu.cn': 'JSESSIONID=water123; route=abc',
  'https://sos.zcst.edu.cn': 'TGC=secret-sso-ticket; CASTGC=t1'
});
assert.strictEqual(multiOrigin.startsWith(ORIGIN_COOKIE_PREFIX), true);

const decoded = decodeOriginCookies(multiOrigin);
assert.ok(decoded !== null);
assert.strictEqual(decoded['https://mapp.zcst.edu.cn'], 'JSESSIONID=water123; route=abc');
assert.strictEqual(decoded['https://sos.zcst.edu.cn'], 'TGC=secret-sso-ticket; CASTGC=t1');

assert.strictEqual(decodeOriginCookies('JSESSIONID=legacy'), null);
assert.deepStrictEqual(decodeOriginCookies(`${ORIGIN_COOKIE_PREFIX}{not-valid-json`), {});
assert.deepStrictEqual(decodeOriginCookies(`${ORIGIN_COOKIE_PREFIX}[]`), {});

// Strict isolation: never leaks sos.zcst.edu.cn cookies to mapp.zcst.edu.cn or vice versa
const waterUrl = 'https://mapp.zcst.edu.cn/_web/_apps/lightapp/waterCharges/mobile/permit/pc/pub/index.jsp';
const ssoUrl = 'https://sos.zcst.edu.cn/login';
const mappCookie = cookieForUrl(multiOrigin, waterUrl);
assert.strictEqual(mappCookie, 'JSESSIONID=water123; route=abc');
assert.strictEqual(mappCookie.includes('TGC'), false);
assert.strictEqual(mappCookie.includes(ORIGIN_COOKIE_PREFIX), false);

const ssoCookie = cookieForUrl(multiOrigin, ssoUrl);
assert.strictEqual(ssoCookie, 'TGC=secret-sso-ticket; CASTGC=t1');
assert.strictEqual(ssoCookie.includes('water123'), false);

assert.strictEqual(cookieForUrl(multiOrigin, 'https://other.example.com/'), '');
assert.strictEqual(cookieForUrl('JSESSIONID=legacy', waterUrl), 'JSESSIONID=legacy');
assert.strictEqual(cookieForUrl('   ', waterUrl), '');

// 2. BackupService.validateManifest
assert.doesNotThrow(() => BackupService.validateManifest('{"schemaVersion":1,"platform":"HarmonyOS"}'));
assert.doesNotThrow(() => BackupService.validateManifest('{"SchemaVersion":1}'));
assert.throws(() => BackupService.validateManifest('{}'), /缺少 schemaVersion/);
assert.throws(() => BackupService.validateManifest('{"schemaVersion":2}'), /不支持的备份 manifest 版本/);
assert.throws(() => BackupService.validateManifest('{"schemaVersion":0}'), /不支持的备份 manifest 版本/);
assert.throws(() => BackupService.validateManifest('{"schemaVersion":1.5}'), /不支持的备份 manifest 版本/);
assert.throws(() => BackupService.validateManifest('{"schemaVersion":true}'), /不支持的备份 manifest 版本/);
assert.throws(() => BackupService.validateManifest('{"schemaVersion":""}'), /不支持的备份 manifest 版本/);
assert.throws(() => BackupService.validateManifest('not-json'), /不是有效 JSON/);
assert.throws(() => BackupService.validateManifest('[1,2,3]'), /格式无效/);
assert.throws(() => BackupService.validateManifest('null'), /格式无效/);

// 3. StorageMigration.putIfCurrent with RESTORE_EPOCH
class MemoryAtomicKv {
  constructor() {
    this.map = {};
    this.snapshot = null;
  }
  begin() { this.snapshot = { ...this.map }; }
  get(key) { return this.map[key] ?? ''; }
  put(key, value) { this.map[key] = value; }
  remove(key) { delete this.map[key]; }
  commit() { this.snapshot = null; }
  rollback() { this.map = this.snapshot; this.snapshot = null; }
}

const kv = new MemoryAtomicKv();
kv.put(RESTORE_EPOCH, 'epoch-1');
kv.put('settings', '{"theme":1}');
assert.strictEqual(putIfCurrent(kv, 'settings', '{"theme":2}', 'epoch-1'), true);
assert.strictEqual(kv.get('settings'), '{"theme":2}');

// Backup restore bumps RESTORE_EPOCH
kv.put(RESTORE_EPOCH, 'epoch-2');
kv.put('settings', '{"theme":99}');
assert.strictEqual(putIfCurrent(kv, 'settings', '{"theme":3}', 'epoch-1'), false);
assert.strictEqual(kv.get('settings'), '{"theme":99}');

// 4. AcademicService origin guard
const examGuarded = AcademicService.buildExamScript(2026, 1, 'https://jw.zcst.edu.cn/xtgl/login_slogin.html');
const gradeGuarded = AcademicService.buildGradeScript(2026, 1, 'https://jw.zcst.edu.cn/xtgl/login_slogin.html');
assert.ok(examGuarded.includes('const expectedOrigin="https://jw.zcst.edu.cn";'));
assert.ok(gradeGuarded.includes('const expectedOrigin="https://jw.zcst.edu.cn";'));

function runScriptInContext(script, protocol, origin) {
  const sandbox = {
    window: {},
    location: { protocol, origin },
    document: { querySelectorAll: () => [] },
    URLSearchParams,
    fetch: () => Promise.reject(new Error('should not fetch'))
  };
  const ret = vm.runInNewContext(script, sandbox);
  return { ret, result: sandbox.window.__utAcademicResult };
}

// Wrong domain is blocked
const wrongDomainExam = runScriptInContext(examGuarded, 'https:', 'https://evil.example.com');
assert.strictEqual(wrongDomainExam.ret, 'blocked');
assert.strictEqual(wrongDomainExam.result.done, true);
assert.strictEqual(wrongDomainExam.result.ok, false);
assert.ok(wrongDomainExam.result.message.includes('已阻止读取'));

// HTTP downgrade is blocked
const httpGrade = runScriptInContext(gradeGuarded, 'http:', 'http://jw.zcst.edu.cn');
assert.strictEqual(httpGrade.ret, 'blocked');
assert.strictEqual(httpGrade.result.done, true);
assert.strictEqual(httpGrade.result.ok, false);

// Matching HTTPS origin starts normally
const matchedExam = runScriptInContext(examGuarded, 'https:', 'https://jw.zcst.edu.cn');
assert.strictEqual(matchedExam.ret, 'started');

// Omitted expectedOrigin remains compatible
const examUnguarded = AcademicService.buildExamScript(2026, 1);
const gradeUnguarded = AcademicService.buildGradeScript(2026, 1);
assert.ok(examUnguarded.includes('const expectedOrigin="";'));
assert.ok(gradeUnguarded.includes('const expectedOrigin="";'));
const compatExam = runScriptInContext(examUnguarded, 'https:', 'https://any.example.edu.cn');
assert.strictEqual(compatExam.ret, 'started');

console.log('多域名 Cookie 隔离、备份 manifest 校验、RESTORE_EPOCH 写入保护与教务脚本域名守卫测试通过');
