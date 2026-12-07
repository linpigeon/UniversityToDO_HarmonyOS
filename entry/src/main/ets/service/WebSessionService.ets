import { webview } from '@kit.ArkWeb';
import {
  decodeOriginCookies,
  encodeOriginCookies,
  extractOrigin,
  normalizeCookiePairs
} from './CookieJar';

export class WebSessionService {
  private static applyCookieToUrl(url: string, cookie: string): void {
    for (const pair of cookie.split(';')) {
      const separator = pair.indexOf('=');
      if (separator <= 0) {
        continue;
      }
      const name = pair.substring(0, separator).trim();
      const value = pair.substring(separator + 1).trim();
      if (name.length === 0) {
        continue;
      }
      try {
        webview.WebCookieManager.configCookieSync(url, `${name}=${value}; Path=/`, false, true);
      } catch (_) {
      }
    }
  }

  static restore(urls: string[], cookie: string): void {
    if (cookie.trim().length === 0) {
      return;
    }
    const bucketed = decodeOriginCookies(cookie);
    if (bucketed !== null) {
      for (const url of urls) {
        const origin = extractOrigin(url);
        const domainCookie = origin.length > 0 ? (bucketed[origin] ?? '') : '';
        if (domainCookie.length === 0) {
          continue;
        }
        WebSessionService.applyCookieToUrl(url, domainCookie);
      }
      return;
    }
    for (const url of urls) {
      WebSessionService.applyCookieToUrl(url, cookie);
    }
  }

  static capture(urls: string[]): string {
    const buckets: Record<string, string> = {};
    for (const url of urls) {
      const origin = extractOrigin(url) || url.trim();
      if (origin.length === 0) {
        continue;
      }
      try {
        const cookie = webview.WebCookieManager.fetchCookieSync(url);
        const normalized = normalizeCookiePairs(cookie);
        if (normalized.length > 0) {
          buckets[origin] = buckets[origin]
            ? normalizeCookiePairs(`${buckets[origin]}; ${normalized}`)
            : normalized;
        }
      } catch (_) {
      }
    }
    return encodeOriginCookies(buckets);
  }

  static clear(urls: string[]): void {
    for (const url of urls) {
      try {
        const cookie = webview.WebCookieManager.fetchCookieSync(url);
        for (const pair of cookie.split(';')) {
          const separator = pair.indexOf('=');
          if (separator <= 0) {
            continue;
          }
          const name = pair.substring(0, separator).trim();
          if (name.length === 0) {
            continue;
          }
          try {
            webview.WebCookieManager.configCookieSync(url, `${name}=; Max-Age=0; Path=/`);
          } catch (_) {
          }
        }
      } catch (_) {
      }
    }
    WebSessionService.flush();
  }

  static flush(): void {
    try {
      webview.WebCookieManager.saveCookieSync();
    } catch (_) {
    }
  }
}
