require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');

const webCookies = {};
const originalLoad = Module._load;
Module._load = function (name, ...args) {
  if (name === '@kit.RemoteCommunicationKit') {
    return { rcp: {} };
  }
  if (name === '@kit.ArkWeb') {
    return {
      webview: {
        WebCookieManager: {
          fetchCookieSync(url) {
            return webCookies[url] || '';
          },
          configCookieSync() {},
          saveCookieSync() {}
        }
      }
    };
  }
  if (name.startsWith('@kit.')) {
    return {};
  }
  return originalLoad.call(this, name, ...args);
};

const {
  DEFAULT_PORTAL_URL,
  LEGACY_OA_URL,
  CAMPUS_SSO_DOMAINS,
  CAMPUS_SSO_URLS,
  migratePortalUrl,
  resolvePortalUrl,
  extractHost,
  isCampusSsoHost,
  isTrustedCampusRedirectHost,
  isPollutedJwUrl,
  isPollutedSsoUrl,
  parseSetCookieHeader,
  encodeOriginCookies,
  decodeOriginCookies,
  mergeOriginCookies,
  mergeSetCookiesIntoOriginStore,
  cookieForUrl
} = require('../entry/src/main/ets/service/CookieJar.ets');
const { WebSessionService } = require('../entry/src/main/ets/service/WebSessionService.ets');
const {
  KEEP_ALIVE_INTERVAL_MS,
  PORTAL_CHECK_USER_URL,
  PORTAL_MAX_REDIRECT_HOPS,
  KeepAliveService,
  looksLikeJwLoginPage,
  looksLikeSsoLoginPage,
  resolveRedirectUrl,
  jwKeepAliveUrl,
  hasCookieForOrigin
} = require('../entry/src/main/ets/service/KeepAliveService.ets');
const { AppSettings } = require('../entry/src/main/ets/model/AppSettings.ets');

assert.strictEqual(KEEP_ALIVE_INTERVAL_MS, 10 * 60 * 1000);
assert.strictEqual(PORTAL_MAX_REDIRECT_HOPS, 6);
assert.strictEqual(CAMPUS_SSO_DOMAINS.length, 6);
assert.strictEqual(CAMPUS_SSO_URLS.length, 5);

// 1. migratePortalUrl / resolvePortalUrl & AppSettings migration
assert.strictEqual(migratePortalUrl(''), '');
assert.strictEqual(migratePortalUrl('   '), '');
assert.strictEqual(migratePortalUrl(LEGACY_OA_URL), DEFAULT_PORTAL_URL);
assert.strictEqual(migratePortalUrl('https://oa.zcst.edu.cn/'), DEFAULT_PORTAL_URL);
assert.strictEqual(migratePortalUrl('http://OA.ZCST.EDU.CN///'), DEFAULT_PORTAL_URL);
assert.strictEqual(migratePortalUrl('https://custom.zcst.edu.cn/home'), 'https://custom.zcst.edu.cn/home');
assert.strictEqual(resolvePortalUrl(''), DEFAULT_PORTAL_URL);
assert.strictEqual(resolvePortalUrl('https://oa.zcst.edu.cn/'), DEFAULT_PORTAL_URL);
assert.strictEqual(resolvePortalUrl('https://my.zcst.edu.cn/portal'), 'https://my.zcst.edu.cn/portal');
assert.strictEqual(AppSettings.from({ portalUrl: 'https://oa.zcst.edu.cn/' }).portalUrl, DEFAULT_PORTAL_URL);
assert.strictEqual(AppSettings.from({ portalUrl: '' }).portalUrl, '');
assert.strictEqual(AppSettings.from({}).portalUrl, '');
assert.strictEqual(AppSettings.from({ portalUrl: 'https://work.zcst.edu.cn/' }).portalUrl, 'https://work.zcst.edu.cn/');

// 2. Host & URL pollution checks
assert.strictEqual(extractHost('HTTPS://My.ZCST.Edu.CN:8443/path?x=1'), 'my.zcst.edu.cn');
for (const domain of CAMPUS_SSO_DOMAINS) {
  assert.strictEqual(isCampusSsoHost(domain), true, `${domain} should be campus SSO host`);
  assert.strictEqual(isCampusSsoHost(`.${domain.toUpperCase()}`), true);
}
assert.strictEqual(isCampusSsoHost('jw.zcst.edu.cn'), false);
assert.strictEqual(isCampusSsoHost('evil.com'), false);
assert.strictEqual(isCampusSsoHost('zcst.edu.cn.evil.com'), false);

assert.strictEqual(isTrustedCampusRedirectHost('my.zcst.edu.cn'), true);
assert.strictEqual(isTrustedCampusRedirectHost('sos.zcst.edu.cn'), true);
assert.strictEqual(isTrustedCampusRedirectHost('mapp.zcst.edu.cn'), true);
assert.strictEqual(isTrustedCampusRedirectHost('work.zcst.edu.cn'), true);
assert.strictEqual(isTrustedCampusRedirectHost('mucp.zcst.edu.cn'), true);
assert.strictEqual(isTrustedCampusRedirectHost('zcst.edu.cn'), false);
assert.strictEqual(isTrustedCampusRedirectHost('jw.zcst.edu.cn'), false);
assert.strictEqual(isTrustedCampusRedirectHost('evil.example.com'), false);

assert.strictEqual(isPollutedJwUrl('https://jw.zcst.edu.cn/jwglxt/xtgl/login_slogin.html'), true);
assert.strictEqual(isPollutedJwUrl('https://jw.zcst.edu.cn/jwglxt/xtgl/login_logout.html'), true);
assert.strictEqual(isPollutedJwUrl('https://sos.zcst.edu.cn/login?service=https://jw.zcst.edu.cn'), true);
assert.strictEqual(isPollutedJwUrl('https://jw.zcst.edu.cn/jwglxt/xtgl/index_initMenu.html'), false);

assert.strictEqual(isPollutedSsoUrl('https://sos.zcst.edu.cn/login?service=https://my.zcst.edu.cn/'), true);
assert.strictEqual(isPollutedSsoUrl('https://sos.zcst.edu.cn/authserver/LOGIN'), true);
assert.strictEqual(isPollutedSsoUrl('https://sos.zcst.edu.cn/logout'), false);
assert.strictEqual(isPollutedSsoUrl('https://my.zcst.edu.cn/_web/sopplus/sopplus/index.html'), false);

// 3. Cookie incremental merge, Set-Cookie merge & shared zcst.edu.cn domain
const initialWater = encodeOriginCookies({
  'https://mapp.zcst.edu.cn': 'JSESSIONID=water1; route=r1',
  'https://sos.zcst.edu.cn': 'CASTGC=tgt1'
});
const mergedPortal = mergeOriginCookies(initialWater, {
  'https://my.zcst.edu.cn': 'JSESSIONID=portal1; portal_sid=p1'
});
const decodedMerged = decodeOriginCookies(mergedPortal);
assert.ok(decodedMerged);
assert.strictEqual(decodedMerged['https://mapp.zcst.edu.cn'], 'JSESSIONID=water1; route=r1');
assert.strictEqual(decodedMerged['https://sos.zcst.edu.cn'], 'CASTGC=tgt1');
assert.strictEqual(decodedMerged['https://my.zcst.edu.cn'], 'JSESSIONID=portal1; portal_sid=p1');

// Legacy single-origin flat string preserves old origin when merging new origin
const legacyMerged = mergeOriginCookies('JSESSIONID=waterLegacy', {
  'https://my.zcst.edu.cn': 'JSESSIONID=portalNew'
}, 'https://mapp.zcst.edu.cn');
const decodedLegacy = decodeOriginCookies(legacyMerged);
assert.ok(decodedLegacy);
assert.strictEqual(decodedLegacy['https://mapp.zcst.edu.cn'], 'JSESSIONID=waterLegacy');
assert.strictEqual(decodedLegacy['https://my.zcst.edu.cn'], 'JSESSIONID=portalNew');

// Set-Cookie merge: updates, filters untrusted hosts, deletes expired (Max-Age=0 / empty)
const parsed1 = parseSetCookieHeader('JSESSIONID=new; Domain=.zcst.edu.cn; Path=/; Secure; HttpOnly', 'my.zcst.edu.cn');
assert.ok(parsed1);
assert.strictEqual(parsed1.domain, 'zcst.edu.cn');
assert.strictEqual(parsed1.secure, true);
assert.strictEqual(parsed1.httpOnly, true);
assert.strictEqual(parsed1.expired, false);

const parsedExpired = parseSetCookieHeader('old_tok=x; Max-Age=0; Path=/', 'my.zcst.edu.cn');
assert.ok(parsedExpired && parsedExpired.expired === true);

const setCookieRes = mergeSetCookiesIntoOriginStore(
  mergedPortal,
  'https://my.zcst.edu.cn',
  [
    'portal_sid=p2; Path=/; HttpOnly',
    'JSESSIONID=; Max-Age=0; Path=/',
    'shared_tk=root123; Domain=.zcst.edu.cn; Path=/',
    'bad_jw=1; Domain=jw.zcst.edu.cn; Path=/'
  ],
  isCampusSsoHost
);
assert.strictEqual(setCookieRes.changed, true);
const afterSetCookie = decodeOriginCookies(setCookieRes.stored);
assert.ok(afterSetCookie);
assert.strictEqual(afterSetCookie['https://my.zcst.edu.cn'], 'portal_sid=p2');
assert.strictEqual(afterSetCookie['https://mapp.zcst.edu.cn'], 'JSESSIONID=water1; route=r1');
assert.strictEqual(afterSetCookie['https://zcst.edu.cn'], 'shared_tk=root123');
assert.strictEqual(afterSetCookie['https://jw.zcst.edu.cn'], undefined);

// cookieForUrl joins zcst.edu.cn shared cookie with exact origin cookie (exact wins on conflict)
const withConflict = mergeOriginCookies(setCookieRes.stored, {
  'https://zcst.edu.cn': 'shared_tk=root123; route=rootRoute'
});
const mappHeader = cookieForUrl(withConflict, 'https://mapp.zcst.edu.cn/test');
assert.strictEqual(mappHeader, 'shared_tk=root123; route=r1; JSESSIONID=water1');
assert.strictEqual(cookieForUrl(withConflict, 'https://other.example.com/'), '');

// WebSessionService.captureIncremental anti-pollution
webCookies['https://my.zcst.edu.cn/'] = 'JSESSIONID=empty_unauth';
assert.strictEqual(
  WebSessionService.captureIncremental(
    CAMPUS_SSO_URLS,
    mergedPortal,
    'https://sos.zcst.edu.cn/login?service=https://my.zcst.edu.cn/',
    isPollutedSsoUrl,
    'https://mapp.zcst.edu.cn'
  ),
  ''
);
const capturedClean = WebSessionService.captureIncremental(
  CAMPUS_SSO_URLS,
  mergedPortal,
  'https://my.zcst.edu.cn/_web/sopplus/sopplus/index.html',
  isPollutedSsoUrl,
  'https://mapp.zcst.edu.cn'
);
const decodedCaptured = decodeOriginCookies(capturedClean);
assert.ok(decodedCaptured);
assert.strictEqual(decodedCaptured['https://mapp.zcst.edu.cn'], 'JSESSIONID=water1; route=r1');
assert.strictEqual(decodedCaptured['https://my.zcst.edu.cn'], 'JSESSIONID=empty_unauth; portal_sid=p1');

// 4. Pure URL / HTML helpers
assert.strictEqual(jwKeepAliveUrl('https://jw.zcst.edu.cn/jwglxt/xtgl/login_slogin.html'),
  'https://jw.zcst.edu.cn/xtgl/index_initMenu.html');
assert.strictEqual(jwKeepAliveUrl('http://jw.zcst.edu.cn/'), '');
assert.strictEqual(resolveRedirectUrl('https://my.zcst.edu.cn/a/b/c.jsp', '/login?x=1'),
  'https://my.zcst.edu.cn/login?x=1');
assert.strictEqual(resolveRedirectUrl('https://my.zcst.edu.cn/a/b/c.jsp', '//sos.zcst.edu.cn/login'),
  'https://sos.zcst.edu.cn/login');
assert.strictEqual(resolveRedirectUrl('https://my.zcst.edu.cn/a/b/c.jsp', '../d/e.jsp'),
  'https://my.zcst.edu.cn/a/d/e.jsp');
assert.strictEqual(looksLikeJwLoginPage('<form action="login_slogin.html">'), true);
assert.strictEqual(looksLikeJwLoginPage('<input name="dlsfbxyzm" />'), true);
assert.strictEqual(looksLikeJwLoginPage('<div class="zfdun_captcha"></div>'), true);
assert.strictEqual(looksLikeJwLoginPage('<input id="csrftoken"><input id="yhm">'), true);
assert.strictEqual(looksLikeJwLoginPage('<div>教学菜单</div>'), false);
assert.strictEqual(looksLikeSsoLoginPage('请输入学工号'), true);
assert.strictEqual(looksLikeSsoLoginPage('<form action="https://sos.zcst.edu.cn/login">'), true);
assert.strictEqual(looksLikeSsoLoginPage('{"ok":true}'), false);
assert.strictEqual(hasCookieForOrigin('JSESSIONID=water', 'https://sos.zcst.edu.cn'), false);
assert.strictEqual(hasCookieForOrigin(mergedPortal, 'https://sos.zcst.edu.cn'), true);

// 5. KeepAliveService.probeJwSession & probePortalSession
(async () => {
  const jwUrl = 'https://jw.zcst.edu.cn/jwglxt/xtgl/login_slogin.html';

  // JW skipped
  const jwSkipped = await KeepAliveService.probeJwSession(jwUrl, '');
  assert.strictEqual(jwSkipped.outcome, 'skipped');

  // JW 200 alive + Set-Cookie rotation
  const jwAlive = await KeepAliveService.probeJwSession(jwUrl, 'JSESSIONID=old1; route=r1', async (url, cookie) => {
    assert.strictEqual(url, 'https://jw.zcst.edu.cn/xtgl/index_initMenu.html');
    assert.strictEqual(cookie, 'JSESSIONID=old1; route=r1');
    return {
      statusCode: 200,
      location: '',
      setCookies: ['JSESSIONID=new2; Path=/jwglxt; HttpOnly'],
      body: '<ul>我的课表</ul>'
    };
  });
  assert.strictEqual(jwAlive.outcome, 'alive');
  assert.strictEqual(jwAlive.cookieRotated, true);
  assert.strictEqual(jwAlive.updatedCookie, 'JSESSIONID=new2; route=r1');

  // JW 302 -> expired
  const jw302 = await KeepAliveService.probeJwSession(jwUrl, 'JSESSIONID=old1', async () => ({
    statusCode: 302,
    location: 'https://jw.zcst.edu.cn/jwglxt/xtgl/login_slogin.html',
    setCookies: [],
    body: ''
  }));
  assert.strictEqual(jw302.outcome, 'expired');

  // JW 401 -> expired
  const jw401 = await KeepAliveService.probeJwSession(jwUrl, 'JSESSIONID=old1', async () => ({
    statusCode: 401,
    location: '',
    setCookies: [],
    body: ''
  }));
  assert.strictEqual(jw401.outcome, 'expired');

  // JW 200 login page patterns -> expired
  for (const body of ['login_slogin', 'name="dlsfbxyzm"', 'zfdun_captcha', 'id="csrftoken" id="yhm"']) {
    const jwLogin = await KeepAliveService.probeJwSession(jwUrl, 'JSESSIONID=old1', async () => ({
      statusCode: 200,
      location: '',
      setCookies: [],
      body
    }));
    assert.strictEqual(jwLogin.outcome, 'expired');
  }

  // JW network error -> transient_error
  const jwErr = await KeepAliveService.probeJwSession(jwUrl, 'JSESSIONID=old1', async () => {
    throw new Error('timeout');
  });
  assert.strictEqual(jwErr.outcome, 'transient_error');

  // Portal skipped
  const portalSkipped = await KeepAliveService.probePortalSession('');
  assert.strictEqual(portalSkipped.outcome, 'skipped');

  // Portal 200 direct alive + Set-Cookie rotation
  const portalDirect = await KeepAliveService.probePortalSession(mergedPortal, async (url, cookie) => {
    assert.strictEqual(url, PORTAL_CHECK_USER_URL);
    assert.ok(cookie.includes('portal_sid=p1'));
    return {
      statusCode: 200,
      location: '',
      setCookies: ['JSESSIONID=portal_rotated; Path=/'],
      body: '{"status":"ok"}'
    };
  });
  assert.strictEqual(portalDirect.outcome, 'alive');
  assert.strictEqual(portalDirect.cookieRotated, true);
  assert.strictEqual(decodeOriginCookies(portalDirect.updatedCookie)['https://my.zcst.edu.cn'],
    'JSESSIONID=portal_rotated; portal_sid=p1');

  // Portal 302 -> sos.zcst.edu.cn -> 302 ?ticket=ST-xxx -> my.zcst.edu.cn 200 silent refresh
  const hopUrls = [];
  const hopCookies = [];
  const portalOnlySosAndMapp = encodeOriginCookies({
    'https://mapp.zcst.edu.cn': 'JSESSIONID=water_keep',
    'https://sos.zcst.edu.cn': 'TGC=tgt_valid'
  });
  const portalRefreshed = await KeepAliveService.probePortalSession(portalOnlySosAndMapp, async (url, cookie) => {
    hopUrls.push(url);
    hopCookies.push(cookie);
    if (hopUrls.length === 1) {
      return {
        statusCode: 302,
        location: 'https://sos.zcst.edu.cn/login?service=https%3A%2F%2Fmy.zcst.edu.cn%2F_web%2Ffusionportal%2FcheckUser.jsp',
        setCookies: [],
        body: ''
      };
    }
    if (hopUrls.length === 2) {
      assert.strictEqual(cookie, 'TGC=tgt_valid');
      return {
        statusCode: 302,
        location: 'https://my.zcst.edu.cn/_web/fusionportal/checkUser.jsp?ticket=ST-12345',
        setCookies: ['TGC=tgt_rotated; Path=/; HttpOnly'],
        body: ''
      };
    }
    return {
      statusCode: 200,
      location: '',
      setCookies: ['JSESSIONID=portal_fresh; Path=/'],
      body: '{"user":"ok"}'
    };
  });
  assert.strictEqual(portalRefreshed.outcome, 'refreshed');
  assert.strictEqual(portalRefreshed.cookieRotated, true);
  assert.strictEqual(hopUrls.length, 3);
  const refreshedMap = decodeOriginCookies(portalRefreshed.updatedCookie);
  assert.strictEqual(refreshedMap['https://mapp.zcst.edu.cn'], 'JSESSIONID=water_keep');
  assert.strictEqual(refreshedMap['https://sos.zcst.edu.cn'], 'TGC=tgt_rotated');
  assert.strictEqual(refreshedMap['https://my.zcst.edu.cn'], 'JSESSIONID=portal_fresh');

  // Missing sos.zcst.edu.cn cookie -> immediate breaker
  const onlyMyAndMapp = encodeOriginCookies({
    'https://mapp.zcst.edu.cn': 'JSESSIONID=w1',
    'https://my.zcst.edu.cn': 'JSESSIONID=m1'
  });
  let sosCalls = 0;
  const portalMissingSos = await KeepAliveService.probePortalSession(onlyMyAndMapp, async () => {
    sosCalls++;
    return {
      statusCode: 302,
      location: 'https://sos.zcst.edu.cn/login?service=https://my.zcst.edu.cn/',
      setCookies: [],
      body: ''
    };
  });
  assert.strictEqual(portalMissingSos.outcome, 'expired');
  assert.strictEqual(sosCalls, 1);

  // sos.zcst.edu.cn returns 200 login page -> immediate breaker
  const portalSosLogin = await KeepAliveService.probePortalSession(portalOnlySosAndMapp, async (url) => {
    if (url.startsWith('https://my.zcst.edu.cn')) {
      return { statusCode: 302, location: 'https://sos.zcst.edu.cn/login', setCookies: [], body: '' };
    }
    return { statusCode: 200, location: '', setCookies: [], body: '<div>请输入学工号</div>' };
  });
  assert.strictEqual(portalSosLogin.outcome, 'expired');

  // Redirect to untrusted domain -> immediate breaker
  const portalUntrusted = await KeepAliveService.probePortalSession(portalOnlySosAndMapp, async () => ({
    statusCode: 302,
    location: 'https://evil.example.com/phish',
    setCookies: [],
    body: ''
  }));
  assert.strictEqual(portalUntrusted.outcome, 'expired');

  // Exceeding 6 hops -> immediate breaker
  let loopCount = 0;
  const portalLoop = await KeepAliveService.probePortalSession(portalOnlySosAndMapp, async () => {
    loopCount++;
    return {
      statusCode: 302,
      location: 'https://my.zcst.edu.cn/_web/fusionportal/checkUser.jsp?step=' + loopCount,
      setCookies: [],
      body: ''
    };
  });
  assert.strictEqual(portalLoop.outcome, 'expired');
  assert.strictEqual(loopCount, 7);

  // Portal network error -> transient_error
  const portalNetErr = await KeepAliveService.probePortalSession(portalOnlySosAndMapp, async () => {
    throw new Error('ECONNRESET');
  });
  assert.strictEqual(portalNetErr.outcome, 'transient_error');

  console.log('信息门户与双保活单元测试通过');
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
