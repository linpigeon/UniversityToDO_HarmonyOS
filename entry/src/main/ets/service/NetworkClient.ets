import { http } from '@kit.NetworkKit';

export class HttpResult {
  status: number = 0;
  body: string = '';
}

interface ApiErrorResponse {
  errcode?: number;
  error_code?: number;
  errorcode?: number;
  errmsg?: string;
  errormsg?: string;
  msg?: string;
  detail?: string;
  success?: boolean;
}

export class NetworkClient {
  private static readonly userAgent: string =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static async get(url: string, cookie: string, referer: string, extraHeaders?: Record<string, string>): Promise<string> {
    return NetworkClient.request(url, http.RequestMethod.GET, cookie, referer, '', extraHeaders);
  }

  static async postJson(url: string, cookie: string, referer: string, body: string,
    extraHeaders?: Record<string, string>): Promise<string> {
    return NetworkClient.request(url, http.RequestMethod.POST, cookie, referer, body, extraHeaders);
  }

  static async postForm(url: string, cookie: string, referer: string, body: string,
    extraHeaders?: Record<string, string>): Promise<string> {
    const headers: Record<string, string> = { 'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8' };
    if (extraHeaders) {
      Object.keys(extraHeaders).forEach((key: string) => {
        headers[key] = extraHeaders[key];
      });
    }
    return NetworkClient.request(url, http.RequestMethod.POST, cookie, referer, body, headers);
  }

  private static checkApiError(result: string): void {
    let response: ApiErrorResponse;
    try {
      response = JSON.parse(result) as ApiErrorResponse;
    } catch (error) {
      return;
    }
    const code = response.errcode ?? response.error_code ?? response.errorcode;
    if (code === 401002 || code === 401 || result.indexOf('Cookie has no sessionid') >= 0) {
      throw new Error('登录态已失效，请重新登录');
    }
    if (response.success === false || (code !== undefined && code !== 0)) {
      throw new Error(response.errmsg ?? response.errormsg ?? response.msg ?? response.detail ?? `接口错误（${code}）`);
    }
  }

  private static async request(url: string, method: http.RequestMethod, cookie: string, referer: string,
    body: string, extraHeaders?: Record<string, string>): Promise<string> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': NetworkClient.userAgent,
        'Referer': referer,
        'Cookie': cookie,
        'Accept': 'application/json, text/plain, */*'
      };
      if (body.length > 0) {
        headers['Content-Type'] = 'application/json;charset=UTF-8';
      }
      if (extraHeaders) {
        Object.keys(extraHeaders).forEach((key: string) => {
          headers[key] = extraHeaders[key];
        });
      }
      const response = await client.request(url, {
        method: method,
        header: headers,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 30000,
        readTimeout: 45000
      });
      const result = response.result as string;
      if (response.responseCode === 401 || result.indexOf('Cookie has no sessionid') >= 0) {
        throw new Error('登录态已失效，请重新登录');
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`请求失败（HTTP ${response.responseCode}）`);
      }
      NetworkClient.checkApiError(result);
      return result;
    } finally {
      client.destroy();
    }
  }
}

export function cookieValue(cookie: string, name: string): string {
  const parts = cookie.split(';');
  for (const part of parts) {
    const pair = part.trim().split('=');
    if (pair[0] === name) {
      return pair.slice(1).join('=').trim();
    }
  }
  return '';
}
