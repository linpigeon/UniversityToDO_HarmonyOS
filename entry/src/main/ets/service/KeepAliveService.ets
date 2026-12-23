import { rcp } from '@kit.RemoteCommunicationKit';
import {
  cookieForUrl,
  decodeOriginCookies,
  extractHost,
  extractOrigin,
  isCampusSsoHost,
  isTrustedCampusRedirectHost,
  mergeSetCookiesIntoOriginStore
} from './CookieJar';

export const KEEP_ALIVE_INTERVAL_MS: number = 10 * 60 * 1000;
export const PORTAL_CHECK_USER_URL: string =
  'https://my.zcst.edu.cn/_web/fusionportal/checkUser.jsp?_p=YXM9MSZwPTEmbT1OJg__';
export const PORTAL_MAX_REDIRECT_HOPS: number = 6;
export const BROWSER_USER_AGENT: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

export class KeepAliveHttpResponse {
  statusCode: number = 0;
  location: string = '';
  setCookies: string[] = [];
  body: string = '';
}

export type KeepAliveTransport = (url: string, cookieHeader: string) => Promise<KeepAliveHttpResponse>;

export class KeepAliveProbeResult {
  outcome: string = 'idle';
  message: string = '';
  updatedCookie: string = '';
  cookieRotated: boolean = false;
}

function isRedirectStatus(statusCode: number): boolean {
  return statusCode === 301 || statusCode === 302 || statusCode === 303 ||
    statusCode === 307 || statusCode === 308;
}

export function looksLikeJwLoginPage(html: string): boolean {
  const lower = (html ?? '').toLowerCase();
  if (lower.length === 0) {
    return false;
  }
  if (lower.indexOf('login_slogin') >= 0 ||
    lower.indexOf('name="dlsfbxyzm"') >= 0 ||
    lower.indexOf('zfdun_captcha') >= 0) {
    return true;
  }
  return lower.indexOf('id="csrftoken"') >= 0 && lower.indexOf('id="yhm"') >= 0;
}

export function looksLikeSsoLoginPage(html: string): boolean {
  const lower = (html ?? '').toLowerCase();
  if (lower.length === 0) {
    return false;
  }
  return lower.indexOf('请输入学工号') >= 0 || lower.indexOf('sos.zcst.edu.cn/login') >= 0;
}

export function resolveRedirectUrl(baseUrl: string, location: string): string {
  const loc = (location ?? '').trim();
  if (loc.length === 0) {
    return '';
  }
  if (/^https?:\/\//i.test(loc)) {
    return loc;
  }
  const baseOrigin = extractOrigin(baseUrl);
  if (baseOrigin.length === 0) {
    return '';
  }
  if (loc.startsWith('//')) {
    const schemeEnd = baseOrigin.indexOf(':');
    const scheme = schemeEnd > 0 ? baseOrigin.substring(0, schemeEnd) : 'https';
    return `${scheme}:${loc}`;
  }
  if (loc.startsWith('/')) {
    return `${baseOrigin}${loc}`;
  }
  const cleanBase = baseUrl.split('#')[0];
  if (loc.startsWith('?')) {
    const qIdx = cleanBase.indexOf('?');
    const pathPart = qIdx >= 0 ? cleanBase.substring(0, qIdx) : cleanBase;
    return `${pathPart}${loc}`;
  }
  if (loc.startsWith('#')) {
    return `${cleanBase}${loc}`;
  }
  const qIdx = cleanBase.indexOf('?');
  const baseNoQuery = qIdx >= 0 ? cleanBase.substring(0, qIdx) : cleanBase;
  const pathAfterOrigin = baseNoQuery.substring(baseOrigin.length);
  const lastSlash = pathAfterOrigin.lastIndexOf('/');
  const dirPath = lastSlash >= 0 ? pathAfterOrigin.substring(0, lastSlash + 1) : '/';
  const rawSegments = `${dirPath}${loc}`.split('/');
  const resolvedSegments: string[] = [];
  for (let i = 0; i < rawSegments.length; i++) {
    const seg = rawSegments[i];
    if (seg === '.' || (seg === '' && i < rawSegments.length - 1)) {
      continue;
    }
    if (seg === '..') {
      if (resolvedSegments.length > 0) {
        resolvedSegments.pop();
      }
      continue;
    }
    resolvedSegments.push(seg);
  }
  return `${baseOrigin}/${resolvedSegments.join('/')}`;
}

export function jwKeepAliveUrl(jwUrl: string): string {
  const origin = extractOrigin(jwUrl);
  if (!origin.startsWith('https://')) {
    return '';
  }
  return `${origin}/xtgl/index_initMenu.html`;
}

export function hasCookieForOrigin(stored: string, origin: string): boolean {
  const normOrigin = extractOrigin(origin) || origin.trim().toLowerCase();
  if (normOrigin.length === 0 || stored.trim().length === 0) {
    return false;
  }
  const map = decodeOriginCookies(stored);
  if (map === null) {
    return normOrigin === 'https://mapp.zcst.edu.cn' && stored.trim().length > 0;
  }
  const val = map[normOrigin] ?? '';
  return val.trim().length > 0;
}

function readSingleHeader(headers: rcp.ResponseHeaders, key: string): string {
  const value = headers[key];
  if (typeof value === 'string') {
    return value;
  }
  if (Array.isArray(value) && value.length > 0 && typeof value[0] === 'string') {
    return value[0];
  }
  return '';
}

function readMultiHeader(headers: rcp.ResponseHeaders, key: string): string[] {
  const value = headers[key];
  if (typeof value === 'string') {
    return value.length > 0 ? [value] : [];
  }
  if (Array.isArray(value)) {
    const list: string[] = [];
    for (const item of value) {
      if (typeof item === 'string' && item.length > 0) {
        list.push(item);
      }
    }
    return list;
  }
  return [];
}

export async function defaultNoRedirectTransport(url: string, cookieHeader: string): Promise<KeepAliveHttpResponse> {
  const session = rcp.createSession({
    requestConfiguration: {
      transfer: {
        autoRedirect: false,
        timeout: {
          connectMs: 10000,
          transferMs: 12000
        }
      }
    }
  });
  try {
    const headers: rcp.RequestHeaders = {
      'user-agent': BROWSER_USER_AGENT,
      'accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
    };
    if (cookieHeader.trim().length > 0) {
      headers['cookie'] = cookieHeader.trim();
    }
    const request = new rcp.Request(url, 'GET', headers);
    const response = await session.fetch(request);
    const result = new KeepAliveHttpResponse();
    result.statusCode = response.statusCode;
    result.location = readSingleHeader(response.headers, 'location');
    result.setCookies = readMultiHeader(response.headers, 'set-cookie');
    try {
      result.body = response.toString() ?? '';
    } catch (_) {
      result.body = '';
    }
    return result;
  } finally {
    session.close();
  }
}

export class KeepAliveService {
  static async probeJwSession(
    jwUrl: string,
    storedCookie: string,
    transport?: KeepAliveTransport
  ): Promise<KeepAliveProbeResult> {
    const result = new KeepAliveProbeResult();
    const probeUrl = jwKeepAliveUrl(jwUrl);
    const jwOrigin = extractOrigin(jwUrl);
    const jwHost = extractHost(probeUrl);
    const cookie = cookieForUrl(storedCookie, probeUrl);
    if (probeUrl.length === 0 || jwHost.length === 0 || cookie.length === 0) {
      result.outcome = 'skipped';
      return result;
    }

    const send = transport ?? defaultNoRedirectTransport;
    let resp: KeepAliveHttpResponse;
    try {
      resp = await send(probeUrl, cookie);
    } catch (_) {
      result.outcome = 'transient_error';
      result.message = '教务系统：网络波动，稍后重试保活';
      return result;
    }

    if (resp.statusCode === 200 && !looksLikeJwLoginPage(resp.body)) {
      const merged = mergeSetCookiesIntoOriginStore(
        storedCookie,
        jwOrigin,
        resp.setCookies,
        (host: string): boolean => host === jwHost
      );
      result.outcome = 'alive';
      result.message = '教务系统：会话保活正常';
      if (merged.changed && merged.stored.length > 0) {
        result.updatedCookie = merged.stored;
        result.cookieRotated = true;
      }
      return result;
    }

    if (isRedirectStatus(resp.statusCode) || resp.statusCode === 401 || resp.statusCode === 403 ||
      looksLikeJwLoginPage(resp.body)) {
      result.outcome = 'expired';
      result.message = '教务系统：登录已过期，请重新登录';
      return result;
    }

    result.outcome = 'transient_error';
    result.message = '教务系统：网络波动，稍后重试保活';
    return result;
  }

  static async probePortalSession(
    storedCookie: string,
    transport?: KeepAliveTransport
  ): Promise<KeepAliveProbeResult> {
    const result = new KeepAliveProbeResult();
    if (storedCookie.trim().length === 0) {
      result.outcome = 'skipped';
      return result;
    }

    const send = transport ?? defaultNoRedirectTransport;
    let workingCookie = storedCookie.trim();
    let rotated = false;
    let currentUrl = PORTAL_CHECK_USER_URL;

    let resp: KeepAliveHttpResponse;
    try {
      resp = await send(currentUrl, cookieForUrl(workingCookie, currentUrl));
    } catch (_) {
      result.outcome = 'transient_error';
      result.message = '信息门户：网络波动，稍后重试保活';
      return result;
    }

    if (resp.setCookies.length > 0) {
      const merged = mergeSetCookiesIntoOriginStore(
        workingCookie,
        extractOrigin(currentUrl),
        resp.setCookies,
        isCampusSsoHost
      );
      if (merged.changed && merged.stored.length > 0) {
        workingCookie = merged.stored;
        rotated = true;
      }
    }

    if (resp.statusCode === 200) {
      if (looksLikeSsoLoginPage(resp.body)) {
        result.outcome = 'expired';
        result.message = '信息门户：统一认证已过期，请重新登录';
        return result;
      }
      result.outcome = 'alive';
      result.message = '信息门户：会话保活正常';
      if (rotated) {
        result.updatedCookie = workingCookie;
        result.cookieRotated = true;
      }
      return result;
    }

    if (isRedirectStatus(resp.statusCode)) {
      for (let hop = 1; hop <= PORTAL_MAX_REDIRECT_HOPS; hop++) {
        const nextUrl = resolveRedirectUrl(currentUrl, resp.location);
        const nextHost = extractHost(nextUrl);
        if (!nextUrl.startsWith('https://') || !isTrustedCampusRedirectHost(nextHost)) {
          result.outcome = 'expired';
          result.message = '信息门户：统一认证已过期，请重新登录';
          return result;
        }
        if (nextHost === 'sos.zcst.edu.cn' && !hasCookieForOrigin(workingCookie, 'https://sos.zcst.edu.cn')) {
          result.outcome = 'expired';
          result.message = '信息门户：统一认证已过期，请重新登录';
          return result;
        }
        currentUrl = nextUrl;
        try {
          resp = await send(currentUrl, cookieForUrl(workingCookie, currentUrl));
        } catch (_) {
          result.outcome = 'transient_error';
          result.message = '信息门户：网络波动，稍后重试保活';
          return result;
        }

        if (resp.setCookies.length > 0) {
          const merged = mergeSetCookiesIntoOriginStore(
            workingCookie,
            extractOrigin(currentUrl),
            resp.setCookies,
            isCampusSsoHost
          );
          if (merged.changed && merged.stored.length > 0) {
            workingCookie = merged.stored;
            rotated = true;
          }
        }

        if (resp.statusCode === 200) {
          if (nextHost === 'sos.zcst.edu.cn' || looksLikeSsoLoginPage(resp.body)) {
            result.outcome = 'expired';
            result.message = '信息门户：统一认证已过期，请重新登录';
            return result;
          }
          if (nextHost === 'my.zcst.edu.cn') {
            result.outcome = 'refreshed';
            result.message = '信息门户：已通过统一认证自动续期';
            result.updatedCookie = workingCookie;
            result.cookieRotated = true;
            return result;
          }
          result.outcome = 'expired';
          result.message = '信息门户：统一认证已过期，请重新登录';
          return result;
        }

        if (!isRedirectStatus(resp.statusCode)) {
          result.outcome = 'expired';
          result.message = '信息门户：统一认证已过期，请重新登录';
          return result;
        }
      }

      result.outcome = 'expired';
      result.message = '信息门户：统一认证已过期，请重新登录';
      return result;
    }

    if (resp.statusCode === 401 || resp.statusCode === 403 || looksLikeSsoLoginPage(resp.body)) {
      result.outcome = 'expired';
      result.message = '信息门户：统一认证已过期，请重新登录';
      return result;
    }

    result.outcome = 'transient_error';
    result.message = '信息门户：网络波动，稍后重试保活';
    return result;
  }
}
