import { parsePigaiTasks } from './SourceParsers';
export class LoginResponse {
  status: number = 0;
  body: string = '';
  cookies: string = '';
}
export interface LoginTransport {
  post(url: string, body: string, referer: string): Promise<LoginResponse>;
  get(url: string, cookie: string, referer: string): Promise<LoginResponse>;
}
interface ChaoxingResponse { status?: boolean; msg2?: string; }

export function extractCookies(raw: string): string {
  const ignored: string[] = ['path', 'domain', 'expires', 'max-age', 'samesite', 'priority', 'secure', 'httponly'];
  const cookies: Map<string, string> = new Map<string, string>();
  const source = raw.replace(/set-cookie\s*:\s*/gi, '');
  const pattern = /(?:^|[;,\r\n])\s*([^=;,\s]+)=([^;,\r\n]*)/g;
  let lastCookieName = '';
  let match = pattern.exec(source);
  while (match !== null) {
    const name = match[1].trim();
    const value = match[2].trim();
    const lower = name.toLowerCase();
    if (lower === 'max-age') {
      const age = Number(value);
      if (Number.isFinite(age) && age <= 0 && lastCookieName.length > 0) {
        cookies.delete(lastCookieName);
        lastCookieName = '';
      }
    } else if (ignored.indexOf(lower) < 0 && name.length > 0) {
      lastCookieName = name;
      if (value.length === 0) {
        cookies.delete(name);
      } else {
        cookies.set(name, value);
      }
    }
    match = pattern.exec(source);
  }
  const pairs: string[] = [];
  cookies.forEach((value: string, name: string): void => {
    pairs.push(`${name}=${value}`);
  });
  return pairs.join('; ');
}

export class DirectLoginCoordinator {
  private transport: LoginTransport;
  private encrypt: (value: string) => Promise<string>;
  constructor(transport: LoginTransport, encrypt: (value: string) => Promise<string>) {
    this.transport = transport; this.encrypt = encrypt;
  }
  async login(source: string, account: string, password: string): Promise<string> {
    const username = account.trim();
    if (username.length === 0 || password.length === 0) throw new Error('请填写账号和密码');
    if (source === 'chaoxing') {
      const referer = 'https://i.chaoxing.com';
      const body = `fid=-1&uname=${encodeURIComponent(username)}&password=${encodeURIComponent(password)}` +
        `&refer=${encodeURIComponent(referer)}`;
      const response = await this.transport.post('https://passport2.chaoxing.com/fanyalogin', body, referer);
      if (response.status < 200 || response.status >= 300) throw new Error(`学习通请求失败（HTTP ${response.status}）`);
      let data: ChaoxingResponse;
      try { data = JSON.parse(response.body) as ChaoxingResponse; }
      catch (_) { throw new Error('学习通需要网页验证，请切换到官方页面'); }
      if (data.status !== true) throw new Error(`${data.msg2 ?? '账密登录未通过'}，请使用官方页面`);
      const cookie = extractCookies(response.cookies);
      if (!/(?:^|;\s*)_uid=/.test(cookie)) throw new Error('登录后未收到 _uid 会话，请使用官方页面');
      return cookie;
    }
    if (source === 'pigai') {
      const encrypted = await this.encrypt(password);
      const body = `username=${encodeURIComponent(username)}&password_encrypt=${encodeURIComponent(encrypted)}` +
        '&remember=1&checkhash=';
      const home = 'https://www.pigai.org/';
      const response = await this.transport.post(`${home}index.php?a=login`, body, home);
      if (response.status < 200 || response.status >= 300) throw new Error(`批改网请求失败（HTTP ${response.status}）`);
      if (/请先登录|登录失败|密码错误|账号或密码/.test(response.body)) throw new Error('账密登录未通过，请使用官方页面');
      const cookie = extractCookies(response.cookies);
      if (cookie.length === 0) throw new Error('登录后未收到会话，请使用官方页面');
      const probe = await this.transport.get(`${home}index.php?c=write&a=waitComplete&bf=4`, cookie, home);
      if (probe.status < 200 || probe.status >= 300) throw new Error('无法验证登录状态，请使用官方页面');
      try { parsePigaiTasks(probe.body); }
      catch (_) { throw new Error('无法验证登录状态，请使用官方页面'); }
      return cookie;
    }
    throw new Error('该平台不支持账密一键登录');
  }
}
