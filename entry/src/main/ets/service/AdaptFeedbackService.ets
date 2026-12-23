import { http } from '@kit.NetworkKit';

export const DEFAULT_FEEDBACK_BASE_URL: string = 'https://feeback.pigeon-lin.top';
export const MAX_SANITIZED_HTML_CHARS: number = 900000;

export class AdaptFeedbackRequest {
  schoolName: string = '';
  category: string = 'schedule';
  pageUrl: string = '';
  parserNote: string = '';
  userNote: string = '';
  contact: string = '';
  appVersion: string = '';
  platform: string = 'HarmonyOS';
  frameCount: number = 1;
  redactionSummary: string = '';
  html: string = '';
}

export class AdaptFeedbackResponse {
  ok: boolean = false;
  id: number = 0;
  ticketNo: string = '';
  schoolName: string = '';
  category: string = '';
  pageUrl: string = '';
  status: string = '';
  message: string = '';
  error: string = '';
}

export class AdaptRedactionResult {
  sanitizedHtml: string = '';
  sanitizedUrl: string = '';
  summary: string = '';
  totalRedactions: number = 0;
  frameCount: number = 1;

  constructor(
    sanitizedHtml: string = '',
    sanitizedUrl: string = '',
    summary: string = '',
    totalRedactions: number = 0,
    frameCount: number = 1
  ) {
    this.sanitizedHtml = sanitizedHtml;
    this.sanitizedUrl = sanitizedUrl;
    this.summary = summary;
    this.totalRedactions = totalRedactions;
    this.frameCount = frameCount;
  }
}

class SanitizedUrlResult {
  url: string = '';
  stripped: number = 0;

  constructor(url: string, stripped: number) {
    this.url = url;
    this.stripped = stripped;
  }
}

function sanitizeUrlInternal(rawUrl: string): SanitizedUrlResult {
  const text = (rawUrl ?? '').trim();
  if (text.length === 0) {
    return new SanitizedUrlResult('', 0);
  }
  const match = /^([A-Za-z][A-Za-z0-9+.-]*):\/\/([^/?#]*)(\/[^?#]*)?([?#][\s\S]*)?$/.exec(text);
  if (match === null) {
    const qIdx = text.search(/[?#]/);
    if (qIdx >= 0) {
      return new SanitizedUrlResult(text.substring(0, qIdx), 1);
    }
    return new SanitizedUrlResult(text, 0);
  }
  const scheme = match[1].toLowerCase();
  if (scheme !== 'http' && scheme !== 'https') {
    return new SanitizedUrlResult('', 1);
  }
  let authority = match[2];
  const pathPart = match[3] && match[3].length > 0 ? match[3] : '/';
  const queryOrFrag = match[4] ?? '';
  let stripped = queryOrFrag.length > 0 ? 1 : 0;

  const atIdx = authority.lastIndexOf('@');
  if (atIdx >= 0) {
    authority = authority.substring(atIdx + 1);
    stripped = 1;
  }
  if (authority.length === 0) {
    return new SanitizedUrlResult('', 1);
  }
  // Omit default ports :80 for http and :443 for https
  if (scheme === 'http' && authority.endsWith(':80')) {
    authority = authority.substring(0, authority.length - 3);
  } else if (scheme === 'https' && authority.endsWith(':443')) {
    authority = authority.substring(0, authority.length - 4);
  }
  return new SanitizedUrlResult(`${scheme}://${authority}${pathPart}`, stripped);
}

export function sanitizeFeedbackUrl(rawUrl: string): string {
  return sanitizeUrlInternal(rawUrl).url;
}

export function redactHtmlAndUrl(
  rawHtml: string,
  rawUrl: string,
  maskNumericScores: boolean = false
): AdaptRedactionResult {
  let html = rawHtml ?? '';
  const frameMatches = html.match(/<!--\s*FRAME\s*:|<!--__UTODO_FRAME__-->/gi);
  const frameCount = Math.max(1, (frameMatches !== null ? frameMatches.length : 0) + 1);

  const urlResult = sanitizeUrlInternal(rawUrl);
  const safeUrl = urlResult.url;
  const urlStripped = urlResult.stripped;

  let scriptCount = 0;
  let hiddenTokenCount = 0;
  let cookieCount = 0;
  let piiCount = 0;
  let scoreCount = 0;

  // 1) 移除不含业务课表/成绩关键字的常规 <script> 块
  html = html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, (block: string): string => {
    const lower = block.toLowerCase();
    const likelyData = lower.indexOf('kblist') >= 0 ||
      lower.indexOf('kcmc') >= 0 ||
      lower.indexOf('cjlist') >= 0 ||
      lower.indexOf('ksmc') >= 0 ||
      lower.indexOf('taskactivity') >= 0 ||
      lower.indexOf('businesshours') >= 0;
    if (likelyData) {
      return block;
    }
    scriptCount++;
    return '<!-- script removed -->';
  });

  // 2) 移除隐藏表单里的 CSRF / ViewState / Ticket / Password 值
  html = html.replace(
    /(<input\b[^>]*name\s*=\s*["'](?:_csrf|csrf_token|csrfToken|__VIEWSTATE|__EVENTVALIDATION|__VIEWSTATEGENERATOR|authenticity_token|token|ticket|password|passwd|pwd)["'][^>]*value\s*=\s*["'])([^"']+)(["'])/gi,
    (_m: string, p1: string, _p2: string, p3: string): string => {
      hiddenTokenCount++;
      return `${p1}[REDACTED]${p3}`;
    }
  );
  html = html.replace(
    /(<input\b[^>]*value\s*=\s*["'])([^"']+)(["'][^>]*name\s*=\s*["'](?:_csrf|csrf_token|csrfToken|__VIEWSTATE|__EVENTVALIDATION|__VIEWSTATEGENERATOR|authenticity_token|token|ticket|password|passwd|pwd)["'])/gi,
    (_m: string, p1: string, _p2: string, p3: string): string => {
      hiddenTokenCount++;
      return `${p1}[REDACTED]${p3}`;
    }
  );

  // 3) 清洗 Cookie / Session 凭据键值对
  html = html.replace(
    /((?:JSESSIONID|sessionid|csrftoken|CASTGC|MOD_AUTH_CAS|route|BIGipServer[A-Za-z0-9_]*)\s*=\s*)[A-Za-z0-9._\-]{8,}/gi,
    (_m: string, p1: string): string => {
      cookieCount++;
      return `${p1}[REDACTED]`;
    }
  );

  // 4) 脱敏常见 JSON 字段中的个人敏感值
  html = html.replace(
    /(["'](?:xh|xh_id|studentId|studentNo|xm|studentName|sfzh|idCard|sjhm|phone|mobile|email|token|ticket)["']\s*:\s*["'])([^"']{2,64})(["'])/gi,
    (_m: string, p1: string, _p2: string, p3: string): string => {
      piiCount++;
      return `${p1}[REDACTED]${p3}`;
    }
  );

  // 5) 脱敏网页文本中的「学号：xxx」「姓名：xxx」「身份证号：xxx」「手机号：xxx」
  html = html.replace(
    /(学号|姓名|身份证号|手机号|联系电话)(\s*[:：]\s*)([^\s<"'&,;，；]{2,24})/g,
    (_m: string, label: string, sep: string): string => {
      piiCount++;
      const token = label.indexOf('学号') >= 0
        ? '[STUDENT_ID]'
        : (label.indexOf('姓名') >= 0 ? '[NAME]' : '[REDACTED]');
      return `${label}${sep}${token}`;
    }
  );

  // 6) 脱敏 18 位身份证号、11 位手机号、电子邮箱
  html = html.replace(
    /(?<![0-9A-Za-z])[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx](?![0-9A-Za-z])/g,
    (): string => {
      piiCount++;
      return '[ID_REDACTED]';
    }
  );
  html = html.replace(/(?<![0-9])1[3-9]\d{9}(?![0-9])/g, (): string => {
    piiCount++;
    return '[PHONE_REDACTED]';
  });
  html = html.replace(/[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}/g, (): string => {
    piiCount++;
    return '[EMAIL_REDACTED]';
  });

  // 7) 可选：成绩页遮蔽具体数字分数
  if (maskNumericScores) {
    html = html.replace(
      /(<td\b[^>]*>\s*)(?:100(?:\.0+)?|[1-9]?\d(?:\.\d{1,2})?)(\s*<\/td>)/gi,
      (_m: string, p1: string, p2: string): string => {
        scoreCount++;
        return `${p1}85${p2}`;
      }
    );
  }

  if (html.length > MAX_SANITIZED_HTML_CHARS) {
    html = `${html.substring(0, MAX_SANITIZED_HTML_CHARS)}\n<!-- truncated locally at 900KB -->`;
  }

  const details: string[] = [];
  if (urlStripped > 0) details.push('URL查询参数已剥离');
  if (scriptCount > 0) details.push(`已移除无关脚本 ${scriptCount} 段`);
  if (hiddenTokenCount > 0) details.push(`隐藏令牌 ${hiddenTokenCount} 处`);
  if (cookieCount > 0) details.push(`会话凭据 ${cookieCount} 处`);
  if (piiCount > 0) details.push(`个人隐私字段 ${piiCount} 处`);
  if (scoreCount > 0) details.push(`成绩数值 ${scoreCount} 处`);

  const total = urlStripped + hiddenTokenCount + cookieCount + piiCount + scoreCount;
  const summary = details.length > 0
    ? `已本地脱敏：${details.join('，')}`
    : '已本地安全扫描，未检出明显隐私字段';

  return new AdaptRedactionResult(html, safeUrl, summary, total, frameCount);
}

// ---------------- 纯 ArkTS RFC 1952 Gzip 编码 ----------------

function encodeUtf8Bytes(text: string): Uint8Array {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let code = text.charCodeAt(i);
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xc0 | (code >> 6));
      bytes.push(0x80 | (code & 0x3f));
    } else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const next = text.charCodeAt(i + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        const cp = 0x10000 + (((code - 0xd800) << 10) | (next - 0xdc00));
        bytes.push(0xf0 | (cp >> 18));
        bytes.push(0x80 | ((cp >> 12) & 0x3f));
        bytes.push(0x80 | ((cp >> 6) & 0x3f));
        bytes.push(0x80 | (cp & 0x3f));
        i++;
      } else {
        bytes.push(0xef, 0xbf, 0xbd);
      }
    } else {
      bytes.push(0xe0 | (code >> 12));
      bytes.push(0x80 | ((code >> 6) & 0x3f));
      bytes.push(0x80 | (code & 0x3f));
    }
  }
  return new Uint8Array(bytes);
}

let crcTableCache: Uint32Array | null = null;

function getCrc32Table(): Uint32Array {
  if (crcTableCache !== null) {
    return crcTableCache;
  }
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? (0xedb88320 ^ (c >>> 1)) >>> 0 : (c >>> 1);
    }
    table[n] = c >>> 0;
  }
  crcTableCache = table;
  return table;
}

function computeCrc32(data: Uint8Array): number {
  const table = getCrc32Table();
  let crc = 0xffffffff;
  for (let i = 0; i < data.length; i++) {
    crc = (table[(crc ^ data[i]) & 0xff] ^ (crc >>> 8)) >>> 0;
  }
  return (crc ^ 0xffffffff) >>> 0;
}

export function gzipEncodeUtf8(text: string): Uint8Array {
  const raw = encodeUtf8Bytes(text);
  const maxBlock = 65535;
  const blockCount = raw.length === 0 ? 1 : Math.ceil(raw.length / maxBlock);
  const totalLength = 10 + blockCount * 5 + raw.length + 8;
  const out = new Uint8Array(totalLength);

  // RFC 1952 Gzip header (10 bytes)
  out[0] = 0x1f;
  out[1] = 0x8b;
  out[2] = 0x08; // DEFLATE
  out[3] = 0x00; // FLG
  out[4] = 0x00;
  out[5] = 0x00;
  out[6] = 0x00;
  out[7] = 0x00; // MTIME
  out[8] = 0x00; // XFL
  out[9] = 0x03; // OS = Unix

  let pos = 10;
  if (raw.length === 0) {
    out[pos++] = 0x01; // BFINAL=1, BTYPE=00 (stored)
    out[pos++] = 0x00;
    out[pos++] = 0x00;
    out[pos++] = 0xff;
    out[pos++] = 0xff;
  } else {
    let offset = 0;
    while (offset < raw.length) {
      const len = Math.min(maxBlock, raw.length - offset);
      const isFinal = offset + len >= raw.length ? 1 : 0;
      const nlen = (~len) & 0xffff;
      out[pos++] = isFinal;
      out[pos++] = len & 0xff;
      out[pos++] = (len >>> 8) & 0xff;
      out[pos++] = nlen & 0xff;
      out[pos++] = (nlen >>> 8) & 0xff;
      out.set(raw.subarray(offset, offset + len), pos);
      pos += len;
      offset += len;
    }
  }

  const crc = computeCrc32(raw);
  const isize = raw.length >>> 0;
  out[pos++] = crc & 0xff;
  out[pos++] = (crc >>> 8) & 0xff;
  out[pos++] = (crc >>> 16) & 0xff;
  out[pos++] = (crc >>> 24) & 0xff;
  out[pos++] = isize & 0xff;
  out[pos++] = (isize >>> 8) & 0xff;
  out[pos++] = (isize >>> 16) & 0xff;
  out[pos++] = (isize >>> 24) & 0xff;

  return out;
}

interface AdaptFeedbackServerJson {
  ok?: boolean;
  id?: number;
  ticketNo?: string;
  schoolName?: string;
  category?: string;
  pageUrl?: string;
  status?: string;
  message?: string;
  error?: string;
}

export async function submitAdaptFeedback(
  request: AdaptFeedbackRequest,
  baseUrl: string = DEFAULT_FEEDBACK_BASE_URL
): Promise<AdaptFeedbackResponse> {
  const root = baseUrl.trim().length > 0
    ? baseUrl.trim().replace(/\/+$/, '')
    : DEFAULT_FEEDBACK_BASE_URL;
  const endpoint = `${root}/v1/adapt-feedback`;
  const gzBytes = gzipEncodeUtf8(JSON.stringify(request));

  const client = http.createHttp();
  const result = new AdaptFeedbackResponse();
  try {
    const response = await client.request(endpoint, {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json; charset=utf-8',
        'Content-Encoding': 'gzip',
        'Accept': 'application/json'
      },
      extraData: gzBytes.buffer,
      expectDataType: http.HttpDataType.STRING,
      usingCache: false,
      connectTimeout: 25000,
      readTimeout: 25000
    });

    const text = typeof response.result === 'string' ? response.result.trim() : '';
    let parsed: AdaptFeedbackServerJson | null = null;
    if (text.length > 0) {
      try {
        parsed = JSON.parse(text) as AdaptFeedbackServerJson;
      } catch (_) {
      }
    }

    if (response.responseCode >= 200 && response.responseCode < 300 && parsed !== null && parsed.ok === true) {
      result.ok = true;
      result.id = typeof parsed.id === 'number' ? parsed.id : 0;
      result.ticketNo = typeof parsed.ticketNo === 'string' ? parsed.ticketNo : '';
      result.schoolName = typeof parsed.schoolName === 'string' ? parsed.schoolName : request.schoolName;
      result.category = typeof parsed.category === 'string' ? parsed.category : request.category;
      result.pageUrl = typeof parsed.pageUrl === 'string' ? parsed.pageUrl : request.pageUrl;
      result.status = typeof parsed.status === 'string' ? parsed.status : '';
      result.message = typeof parsed.message === 'string' ? parsed.message : '已提交反馈';
      return result;
    }

    result.ok = false;
    result.error = parsed !== null && typeof parsed.error === 'string' && parsed.error.trim().length > 0
      ? parsed.error.trim()
      : `服务器返回 HTTP ${response.responseCode}`;
    return result;
  } catch (error) {
    result.ok = false;
    result.error = `发送失败：${error instanceof Error ? error.message : `${error}`}`;
    return result;
  } finally {
    client.destroy();
  }
}
