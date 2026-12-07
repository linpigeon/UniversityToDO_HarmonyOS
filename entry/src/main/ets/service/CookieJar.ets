export const ORIGIN_COOKIE_PREFIX: string = 'UT_ORIGIN_COOKIES_V1:';

export function extractOrigin(url: string): string {
  const match = /^(https?):\/\/([^/?#]+)/i.exec(url.trim());
  if (match === null) {
    return '';
  }
  return `${match[1].toLowerCase()}://${match[2].toLowerCase()}`;
}

export function normalizeCookiePairs(raw: string): string {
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
  return Object.keys(values).map((name: string): string => `${name}=${values[name]}`).join('; ');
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
  return origin.length > 0 && map[origin] ? map[origin] : '';
}
