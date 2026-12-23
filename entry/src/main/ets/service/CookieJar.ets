export const ORIGIN_COOKIE_PREFIX: string = 'UT_ORIGIN_COOKIES_V1:';
export const DEFAULT_PORTAL_URL: string = 'https://my.zcst.edu.cn/_web/sopplus/sopplus/index.html';
export const LEGACY_OA_URL: string = 'https://oa.zcst.edu.cn';
export const CAMPUS_SSO_DOMAINS: string[] = [
  'zcst.edu.cn',
  'sos.zcst.edu.cn',
  'my.zcst.edu.cn',
  'mapp.zcst.edu.cn',
  'work.zcst.edu.cn',
  'mucp.zcst.edu.cn'
];
export const CAMPUS_SSO_URLS: string[] = [
  'https://my.zcst.edu.cn/',
  'https://sos.zcst.edu.cn/',
  'https://mapp.zcst.edu.cn/',
  'https://work.zcst.edu.cn/',
  'https://mucp.zcst.edu.cn/'
];

const TRUSTED_CAMPUS_REDIRECT_HOSTS: string[] = [
  'my.zcst.edu.cn',
  'sos.zcst.edu.cn',
  'mapp.zcst.edu.cn',
  'work.zcst.edu.cn',
  'mucp.zcst.edu.cn'
];

export class ParsedSetCookie {
  name: string = '';
  value: string = '';
  domain: string = '';
  path: string = '/';
  secure: boolean = false;
  httpOnly: boolean = false;
  expired: boolean = false;
}

export class OriginCookieMergeResult {
  stored: string = '';
  changed: boolean = false;
}

export function migratePortalUrl(raw: string): string {
  const trimmed = (raw ?? '').trim();
  if (trimmed.length === 0) {
    return '';
  }
  const normalized = trimmed.replace(/\/+$/, '').toLowerCase();
  if (normalized === 'https://oa.zcst.edu.cn' || normalized === 'http://oa.zcst.edu.cn') {
    return DEFAULT_PORTAL_URL;
  }
  return trimmed;
}

export function resolvePortalUrl(raw: string): string {
  const migrated = migratePortalUrl(raw);
  return migrated.length > 0 ? migrated : DEFAULT_PORTAL_URL;
}

export function extractOrigin(url: string): string {
  const match = /^(https?):\/\/([^/?#]+)/i.exec(url.trim());
  if (match === null) {
    return '';
  }
  return `${match[1].toLowerCase()}://${match[2].toLowerCase()}`;
}

export function extractHost(url: string): string {
  const match = /^https?:\/\/([^/?#:]+)/i.exec(url.trim());
  if (match === null) {
    return '';
  }
  return match[1].toLowerCase();
}

export function isCampusSsoHost(host: string): boolean {
  const clean = host.trim().replace(/^\.+/, '').toLowerCase();
  if (clean.length === 0) {
    return false;
  }
  return CAMPUS_SSO_DOMAINS.indexOf(clean) >= 0;
}

export function isTrustedCampusRedirectHost(host: string): boolean {
  const clean = host.trim().replace(/^\.+/, '').toLowerCase();
  if (clean.length === 0) {
    return false;
  }
  return TRUSTED_CAMPUS_REDIRECT_HOSTS.indexOf(clean) >= 0;
}

export function isPollutedJwUrl(url: string): boolean {
  const lower = url.trim().toLowerCase();
  if (lower.length === 0) {
    return false;
  }
  return lower.indexOf('login_slogin') >= 0 ||
    lower.indexOf('login_logout') >= 0 ||
    extractHost(lower) === 'sos.zcst.edu.cn';
}

export function isPollutedSsoUrl(url: string): boolean {
  const lower = url.trim().toLowerCase();
  if (extractHost(lower) !== 'sos.zcst.edu.cn') {
    return false;
  }
  const match = /^https?:\/\/[^/?#]+(\/[^?#]*)?/i.exec(lower);
  const path = match !== null && match[1] ? match[1] : '';
  return path.indexOf('/login') >= 0;
}

function parseCookieMap(raw: string): Record<string, string> {
  const values: Record<string, string> = {};
  for (const pair of raw.split(';')) {
    const separator = pair.indexOf('=');
    if (separator <= 0) {
      continue;
    }
    const name = pair.substring(0, separator).trim();
    const value = pair.substring(separator + 1).trim();
    if (name.length > 0) {
      values[name] = value;
    }
  }
  return values;
}

function serializeCookieMap(values: Record<string, string>): string {
  const keys = Object.keys(values);
  if (keys.length === 0) {
    return '';
  }
  return keys.map((name: string): string => `${name}=${values[name]}`).join('; ');
}

function removeCookieKey(values: Record<string, string>, targetKey: string): Record<string, string> {
  const next: Record<string, string> = {};
  for (const key of Object.keys(values)) {
    if (key !== targetKey) {
      next[key] = values[key];
    }
  }
  return next;
}

export function normalizeCookiePairs(raw: string): string {
  return serializeCookieMap(parseCookieMap(raw));
}

export function parseSetCookieHeader(rawHeader: string, defaultHost: string): ParsedSetCookie | null {
  const parts = rawHeader.split(';');
  if (parts.length === 0) {
    return null;
  }
  const first = parts[0].trim();
  const sep = first.indexOf('=');
  if (sep <= 0) {
    return null;
  }
  const name = first.substring(0, sep).trim();
  if (name.length === 0) {
    return null;
  }
  const value = first.substring(sep + 1).trim();
  const parsed = new ParsedSetCookie();
  parsed.name = name;
  parsed.value = value;
  parsed.domain = defaultHost.trim().replace(/^\.+/, '').toLowerCase();
  parsed.expired = value.length === 0;

  for (let i = 1; i < parts.length; i++) {
    const segment = parts[i].trim();
    if (segment.length === 0) {
      continue;
    }
    const attrSep = segment.indexOf('=');
    const attrName = (attrSep >= 0 ? segment.substring(0, attrSep) : segment).trim().toLowerCase();
    const attrValue = attrSep >= 0 ? segment.substring(attrSep + 1).trim() : '';
    if (attrName === 'domain') {
      const cleanDomain = attrValue.replace(/^\.+/, '').toLowerCase();
      if (cleanDomain.length > 0) {
        parsed.domain = cleanDomain;
      }
    } else if (attrName === 'path') {
      parsed.path = attrValue.length > 0 ? attrValue : '/';
    } else if (attrName === 'secure') {
      parsed.secure = true;
    } else if (attrName === 'httponly') {
      parsed.httpOnly = true;
    } else if (attrName === 'max-age') {
      const maxAge = Number(attrValue);
      if (Number.isFinite(maxAge) && maxAge <= 0) {
        parsed.expired = true;
      }
    }
  }
  return parsed;
}

export function encodeOriginCookies(buckets: Record<string, string>): string {
  const clean: Record<string, string> = {};
  for (const rawKey of Object.keys(buckets)) {
    const origin = extractOrigin(rawKey) || rawKey.trim();
    if (origin.length === 0) {
      continue;
    }
    const rawValue = buckets[rawKey] ?? '';
    const merged = clean[origin] ? `${clean[origin]}; ${rawValue}` : rawValue;
    const normalized = normalizeCookiePairs(merged);
    if (normalized.length > 0) {
      clean[origin] = normalized;
    }
  }
  const keys = Object.keys(clean);
  if (keys.length === 0) {
    return '';
  }
  if (keys.length === 1) {
    return clean[keys[0]];
  }
  return `${ORIGIN_COOKIE_PREFIX}${JSON.stringify(clean)}`;
}

export function decodeOriginCookies(stored: string): Record<string, string> | null {
  const trimmed = stored.trim();
  if (!trimmed.startsWith(ORIGIN_COOKIE_PREFIX)) {
    return null;
  }
  const clean: Record<string, string> = {};
  try {
    const parsed = JSON.parse(trimmed.substring(ORIGIN_COOKIE_PREFIX.length)) as Object;
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return clean;
    }
    const raw = parsed as Record<string, Object | null>;
    for (const rawKey of Object.keys(raw)) {
      const origin = extractOrigin(rawKey) || rawKey.trim();
      const value = raw[rawKey];
      if (origin.length === 0 || typeof value !== 'string') {
        continue;
      }
      const normalized = normalizeCookiePairs(value);
      if (normalized.length > 0) {
        clean[origin] = normalized;
      }
    }
  } catch (_) {
    return {};
  }
  return clean;
}

function decodeBucketsMap(existingStored: string, legacyDefaultOrigin: string): Record<string, Record<string, string>> {
  const buckets: Record<string, Record<string, string>> = {};
  const decoded = decodeOriginCookies(existingStored);
  if (decoded !== null) {
    for (const origin of Object.keys(decoded)) {
      const pairs = parseCookieMap(decoded[origin]);
      if (Object.keys(pairs).length > 0) {
        buckets[origin] = pairs;
      }
    }
    return buckets;
  }
  const trimmed = existingStored.trim();
  if (trimmed.length > 0) {
    const fallbackOrigin = extractOrigin(legacyDefaultOrigin) || legacyDefaultOrigin.trim();
    if (fallbackOrigin.length > 0) {
      const pairs = parseCookieMap(trimmed);
      if (Object.keys(pairs).length > 0) {
        buckets[fallbackOrigin] = pairs;
      }
    }
  }
  return buckets;
}

function serializeBucketsMap(buckets: Record<string, Record<string, string>>): string {
  const encodedInput: Record<string, string> = {};
  for (const origin of Object.keys(buckets)) {
    const serialized = serializeCookieMap(buckets[origin]);
    if (serialized.length > 0) {
      encodedInput[origin] = serialized;
    }
  }
  return encodeOriginCookies(encodedInput);
}

export function mergeOriginCookies(
  existingStored: string,
  incomingBuckets: Record<string, string>,
  legacyDefaultOrigin: string = ''
): string {
  const buckets = decodeBucketsMap(existingStored, legacyDefaultOrigin);
  for (const rawOrigin of Object.keys(incomingBuckets)) {
    const origin = extractOrigin(rawOrigin) || rawOrigin.trim();
    if (origin.length === 0) {
      continue;
    }
    const incomingPairs = parseCookieMap(incomingBuckets[rawOrigin] ?? '');
    const incomingKeys = Object.keys(incomingPairs);
    if (incomingKeys.length === 0) {
      continue;
    }
    const current = buckets[origin] ?? {};
    for (const name of incomingKeys) {
      current[name] = incomingPairs[name];
    }
    buckets[origin] = current;
  }
  return serializeBucketsMap(buckets);
}

export function mergeSetCookiesIntoOriginStore(
  existingStored: string,
  defaultOrigin: string,
  setCookieHeaders: string[],
  hostFilter?: (host: string) => boolean
): OriginCookieMergeResult {
  const result = new OriginCookieMergeResult();
  const buckets = decodeBucketsMap(existingStored, defaultOrigin);
  const defaultHost = extractHost(defaultOrigin);
  let changed = false;

  for (const rawHeader of setCookieHeaders) {
    const parsed = parseSetCookieHeader(rawHeader, defaultHost);
    if (parsed === null) {
      continue;
    }
    const targetHost = parsed.domain.length > 0 ? parsed.domain : defaultHost;
    if (targetHost.length === 0) {
      continue;
    }
    if (hostFilter !== undefined && !hostFilter(targetHost)) {
      continue;
    }
    const targetOrigin = `https://${targetHost}`;
    const current = buckets[targetOrigin];
    if (parsed.expired) {
      if (current !== undefined && current[parsed.name] !== undefined) {
        const nextMap = removeCookieKey(current, parsed.name);
        if (Object.keys(nextMap).length > 0) {
          buckets[targetOrigin] = nextMap;
        } else {
          buckets[targetOrigin] = {};
        }
        changed = true;
      }
      continue;
    }
    const targetMap = current ?? {};
    if (targetMap[parsed.name] !== parsed.value) {
      targetMap[parsed.name] = parsed.value;
      buckets[targetOrigin] = targetMap;
      changed = true;
    }
  }

  result.changed = changed;
  result.stored = serializeBucketsMap(buckets);
  return result;
}

export function cookieForUrl(stored: string, url: string): string {
  const trimmed = stored.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const map = decodeOriginCookies(trimmed);
  if (map === null) {
    return trimmed;
  }
  const origin = extractOrigin(url);
  const exactCookie = origin.length > 0 && map[origin] ? map[origin] : '';
  const host = extractHost(url);
  const sharedOrigin = 'https://zcst.edu.cn';
  if (host.length > 0 && (host === 'zcst.edu.cn' || host.endsWith('.zcst.edu.cn')) &&
    origin !== sharedOrigin && map[sharedOrigin]) {
    return exactCookie.length > 0
      ? normalizeCookiePairs(`${map[sharedOrigin]}; ${exactCookie}`)
      : map[sharedOrigin];
  }
  return exactCookie;
}
