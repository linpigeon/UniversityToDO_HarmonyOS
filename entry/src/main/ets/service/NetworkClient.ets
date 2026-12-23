import { http } from '@kit.NetworkKit';

export class HttpResult {
  status: number = 0;
  body: string = '';
}

export function sanitizeEndpointPath(url: string): string {
  const trimmed = url.trim();
  if (trimmed.length === 0) {
    return '/';
  }
  const noHash = trimmed.split('#')[0];
  const noQuery = noHash.split('?')[0];
  const schemeIndex = noQuery.indexOf('://');
  let path = noQuery;
  if (schemeIndex >= 0) {
    const slashIndex = noQuery.indexOf('/', schemeIndex + 3);
    path = slashIndex >= 0 ? noQuery.substring(slashIndex) : '/';
  }
  return path.length > 0 ? path : '/';
}

export function sanitizeDiagnosticMessage(raw: string): string {
  if (raw.length === 0) {
    return '';
  }
  let cleaned = raw
    .replace(/(?:sessionid|csrftoken|cookie|token|authorization|password|pwd)\s*[:=]\s*[^\s;,&]+/gi, '[redacted]')
    .replace(/\s+/g, '_')
    .replace(/^_+|_+$/g, '');
  if (cleaned.length > 80) {
    cleaned = cleaned.substring(0, 80);
  }
  return cleaned;
}

export class AuthExpiredError extends Error {
  httpStatus: number = 0;
  endpointPath: string = '';
  errcode: number = 0;
  serverMessage: string = '';

  constructor(
    message: string = '登录态已失效，请重新登录',
    httpStatus: number = 0,
    endpointPath: string = '',
    errcode: number = 0,
    serverMessage: string = ''
  ) {
    super(message);
    this.name = 'AuthExpiredError';
    this.httpStatus = httpStatus;
    this.endpointPath = endpointPath;
    this.errcode = errcode;
    this.serverMessage = serverMessage;
  }

  diagnosticDetail(): string {
    const parts: string[] = [];
    if (this.endpointPath.length > 0) {
      parts.push(`endpoint=${this.endpointPath}`);
    }
    if (this.httpStatus > 0) {
      parts.push(`http=${this.httpStatus}`);
    }
    if (this.errcode !== 0) {
      parts.push(`errcode=${this.errcode}`);
    }
    if (this.serverMessage.length > 0) {
      parts.push(`errmsg=${this.serverMessage}`);
    }
    return parts.length > 0 ? `detail=${parts.join(' ')}` : '';
  }
}

export function isAuthExpiredError(error: Object): boolean {
  return error instanceof AuthExpiredError ||
    (error instanceof Error && error.message.indexOf('登录态') >= 0);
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

  private static isAuthExpiredText(result: string): boolean {
    return result.indexOf('Cookie has no sessionid') >= 0 ||
      result.toLowerCase().indexOf('session not exists') >= 0;
  }

  private static parseApiErrorResponse(result: string): ApiErrorResponse | null {
    try {
      return JSON.parse(result) as ApiErrorResponse;
    } catch (_) {
      return null;
    }
  }

  private static checkApiError(result: string, url: string, httpStatus: number): void {
    const response = NetworkClient.parseApiErrorResponse(result);
    if (response === null) {
      if (httpStatus === 401 || NetworkClient.isAuthExpiredText(result)) {
        throw new AuthExpiredError(
          '登录态已失效，请重新登录',
          httpStatus,
          sanitizeEndpointPath(url),
          0,
          sanitizeDiagnosticMessage(result)
        );
      }
      return;
    }
    const code = response.errcode ?? response.error_code ?? response.errorcode;
    const rawMsg = response.errmsg ?? response.errormsg ?? response.msg ?? response.detail ?? '';
    if (httpStatus === 401 || code === 401000 || code === 401002 || code === 401 ||
      NetworkClient.isAuthExpiredText(result)) {
      throw new AuthExpiredError(
        '登录态已失效，请重新登录',
        httpStatus,
        sanitizeEndpointPath(url),
        code ?? 0,
        sanitizeDiagnosticMessage(rawMsg.length > 0 ? rawMsg : result)
      );
    }
    if (response.success === false || (code !== undefined && code !== 0)) {
      throw new Error(rawMsg.length > 0 ? rawMsg : `接口错误（${code}）`);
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
      const result = (response.result as string) ?? '';
      if (response.responseCode === 401 || NetworkClient.isAuthExpiredText(result)) {
        const parsed = NetworkClient.parseApiErrorResponse(result);
        const code = parsed?.errcode ?? parsed?.error_code ?? parsed?.errorcode ?? 0;
        const rawMsg = parsed?.errmsg ?? parsed?.errormsg ?? parsed?.msg ?? parsed?.detail ?? result;
        throw new AuthExpiredError(
          '登录态已失效，请重新登录',
          response.responseCode,
          sanitizeEndpointPath(url),
          code,
          sanitizeDiagnosticMessage(rawMsg)
        );
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`请求失败（HTTP ${response.responseCode}）`);
      }
      NetworkClient.checkApiError(result, url, response.responseCode);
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
