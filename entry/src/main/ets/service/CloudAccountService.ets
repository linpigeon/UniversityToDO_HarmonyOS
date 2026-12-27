import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { deviceInfo } from '@kit.BasicServicesKit';
import { normalizeCloudSyncUrl } from './CloudSyncService';

export const DEFAULT_CLOUD_SERVER_URL: string = 'https://sync.pigeon-lin.top';
export const MAX_AVATAR_BYTES: number = 256 * 1024;
export const MAX_SHOWN_NOTIFICATION_IDS: number = 256;

export class CloudDeviceIdentity {
  deviceId: string = '';
  deviceName: string = 'HarmonyOS 设备';
  platform: string = 'harmonyos';
  osInfo: string = 'HarmonyOS';
  appVersion: string = '1.9.0';
}

export function detectCloudDeviceIdentity(deviceId: string, customDeviceName: string = '',
  appVersion: string = '1.9.0'): CloudDeviceIdentity {
  const identity = new CloudDeviceIdentity();
  identity.deviceId = deviceId.trim();
  identity.platform = 'harmonyos';
  identity.appVersion = appVersion.trim().length > 0 ? appVersion.trim() : '1.9.0';

  const rawCustom = customDeviceName.trim();
  let detectedName = rawCustom === '未知设备' ? '' : rawCustom;
  let detectedOs = 'HarmonyOS';
  try {
    if (detectedName.length === 0) {
      const marketName = typeof deviceInfo.marketName === 'string' ? deviceInfo.marketName.trim() : '';
      const productModel = typeof deviceInfo.productModel === 'string' ? deviceInfo.productModel.trim() : '';
      detectedName = marketName.length > 0 ? marketName : productModel;
    }
    const osFullName = typeof deviceInfo.osFullName === 'string' ? deviceInfo.osFullName.trim() : '';
    if (osFullName.length > 0) {
      detectedOs = osFullName;
    }
  } catch (_) {
  }
  identity.deviceName = detectedName.length > 0 ? detectedName.substring(0, 64) : 'HarmonyOS 设备';
  identity.osInfo = detectedOs.substring(0, 64);
  return identity;
}

export class CloudAuthInfo {
  ok: boolean = false;
  passwordAuth: boolean = false;
  registrationMode: string = '';
  supportsRegistrationTicket: boolean = false;
  supportsPairCode: boolean = false;
  legacyTokensEnabled: boolean = false;
  hasUsers: boolean = false;
}

export class CloudRegisterResult {
  status: string = 'pending';
  userId: string = '';
  role: string = '';
  token: string = '';
  deviceId: string = '';
  deviceName: string = '';
  registrationTicket: string = '';
  message: string = '';
}

export class CloudClaimResult {
  status: string = 'pending';
  userId: string = '';
  role: string = '';
  token: string = '';
  deviceId: string = '';
  deviceName: string = '';
  message: string = '';
}

export class CloudLoginResult {
  userId: string = '';
  role: string = '';
  displayName: string = '';
  subtitle: string = '';
  hasAvatar: boolean = false;
  avatarUpdatedAt: number = 0;
  token: string = '';
  deviceId: string = '';
  deviceName: string = '';
  authType: string = '';
}

export class CloudPairCodeResult {
  pairCode: string = '';
  expiresAt: number = 0;
  expiresInSeconds: number = 300;
}

export class CloudProfile {
  displayName: string = '';
  subtitle: string = '';
  hasAvatar: boolean = false;
  avatarUpdatedAt: number = 0;
}

export class CloudAvatarDownload {
  status: string = 'missing';
  bytes: Uint8Array | null = null;
  etag: string = '';
  mimeType: string = '';
}

export class CloudDeviceItem {
  deviceId: string = '';
  deviceName: string = '';
  platform: string = '';
  osInfo: string = '';
  appVersion: string = '';
  createdAt: number = 0;
  lastSeenAt: number = 0;
  lastIp: string = '';
  isCurrent: boolean = false;
  sseOnline: boolean = false;
  hasPushRegistration: boolean = false;
}

export class CloudMeResult {
  userId: string = '';
  role: string = '';
  displayName: string = '';
  subtitle: string = '';
  hasAvatar: boolean = false;
  avatarUpdatedAt: number = 0;
  authType: string = '';
  hasPassword: boolean = false;
  device: CloudDeviceItem | null = null;
}

export class CloudPendingRegistration {
  serverUrl: string = '';
  username: string = '';
  deviceId: string = '';
  deviceName: string = '';
  registrationTicket: string = '';
  createdAtMs: number = 0;

  static from(raw: CloudPendingRegistration): CloudPendingRegistration {
    const out = new CloudPendingRegistration();
    out.serverUrl = typeof raw.serverUrl === 'string' ? raw.serverUrl.trim() : '';
    out.username = typeof raw.username === 'string' ? raw.username.trim() : '';
    out.deviceId = typeof raw.deviceId === 'string' ? raw.deviceId.trim() : '';
    out.deviceName = typeof raw.deviceName === 'string' ? raw.deviceName.trim() : '';
    out.registrationTicket = typeof raw.registrationTicket === 'string' ? raw.registrationTicket.trim() : '';
    out.createdAtMs = typeof raw.createdAtMs === 'number' && Number.isFinite(raw.createdAtMs)
      ? Math.floor(raw.createdAtMs) : 0;
    return out;
  }
}

export class CloudNotificationItem {
  seq: number = 0;
  id: string = '';
  kind: string = '';
  title: string = '';
  body: string = '';
  createdAt: number = 0;
  sourceDeviceId: string = '';
}

export function isSingleDevicePrivateNotification(id: string, kind: string): boolean {
  const cleanId = id.trim();
  const lowerKind = kind.trim().toLowerCase();
  if (cleanId.startsWith('test-push:') || lowerKind === 'test') {
    return true;
  }
  if (lowerKind === 'session_expired' || /session[-_]?expired/i.test(cleanId)) {
    return true;
  }
  return false;
}

export function shouldAcceptCloudNotification(item: CloudNotificationItem, currentDeviceId: string): boolean {
  if (!isSingleDevicePrivateNotification(item.id, item.kind)) {
    return true;
  }
  const sourceId = item.sourceDeviceId.trim();
  const targetId = currentDeviceId.trim();
  if (sourceId.length > 0 && targetId.length > 0 && sourceId !== targetId) {
    return false;
  }
  return true;
}

export class CloudNotificationsResponse {
  latestSeq: number = 0;
  serverTimeMs: number = 0;
  items: CloudNotificationItem[] = [];
}

export class CloudNotificationInboxState {
  lastSeq: number = 0;
  shownIds: string[] = [];

  static from(raw: CloudNotificationInboxState): CloudNotificationInboxState {
    const out = new CloudNotificationInboxState();
    out.lastSeq = typeof raw.lastSeq === 'number' && Number.isFinite(raw.lastSeq) && raw.lastSeq >= 0
      ? Math.floor(raw.lastSeq) : 0;
    if (Array.isArray(raw.shownIds)) {
      const cleaned: string[] = [];
      for (const entry of raw.shownIds) {
        if (typeof entry === 'string' && entry.trim().length > 0 && cleaned.indexOf(entry) < 0) {
          cleaned.push(entry);
        }
      }
      out.shownIds = cleaned.length > MAX_SHOWN_NOTIFICATION_IDS
        ? cleaned.slice(cleaned.length - MAX_SHOWN_NOTIFICATION_IDS)
        : cleaned;
    }
    return out;
  }
}

export function collectUnseenNotifications(
  state: CloudNotificationInboxState,
  incoming: CloudNotificationItem[],
  latestSeq?: number,
  currentDeviceId: string = ''
): CloudNotificationItem[] {
  const unseen: CloudNotificationItem[] = [];
  let maxSeq = state.lastSeq;
  if (typeof latestSeq === 'number' && Number.isFinite(latestSeq) && latestSeq > maxSeq) {
    maxSeq = Math.floor(latestSeq);
  }
  const filterDeviceId = currentDeviceId.trim();
  for (const item of incoming) {
    if (typeof item.seq === 'number' && Number.isFinite(item.seq) && item.seq > maxSeq) {
      maxSeq = Math.floor(item.seq);
    }
    const id = item.id.trim();
    if (id.length === 0) {
      continue;
    }
    if (filterDeviceId.length > 0 && !shouldAcceptCloudNotification(item, filterDeviceId)) {
      continue;
    }
    if (state.shownIds.indexOf(id) >= 0) {
      continue;
    }
    state.shownIds.push(id);
    unseen.push(item);
  }
  state.lastSeq = maxSeq;
  if (state.shownIds.length > MAX_SHOWN_NOTIFICATION_IDS) {
    state.shownIds = state.shownIds.slice(state.shownIds.length - MAX_SHOWN_NOTIFICATION_IDS);
  }
  return unseen;
}

export function detectAvatarMimeType(bytes: Uint8Array): string {
  if (bytes.length === 0) {
    throw new Error('头像文件为空');
  }
  if (bytes.length > MAX_AVATAR_BYTES) {
    throw new Error('头像文件不能超过 256 KB');
  }
  if (bytes.length >= 8 &&
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47 &&
    bytes[4] === 0x0D && bytes[5] === 0x0A && bytes[6] === 0x1A && bytes[7] === 0x0A) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
    bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return 'image/webp';
  }
  throw new Error('仅支持 PNG、JPEG 或 WebP 格式的头像图片');
}

export function isCloudAvatarPath(filePath: string, filesDir: string): boolean {
  const prefix = `${filesDir}/cloud_avatar_`;
  if (!filePath.startsWith(prefix)) {
    return false;
  }
  const suffix = filePath.substring(prefix.length);
  return /^[A-Za-z0-9._-]{1,64}$/.test(suffix);
}

class CloudHttpResult {
  statusCode: number = 0;
  text: string = '';
  bytes: Uint8Array | null = null;
  headers: Record<string, string> = {};
}

function readStr(obj: Record<string, Object | null>, key: string): string {
  const val = obj[key];
  return typeof val === 'string' ? val : '';
}

function readBool(obj: Record<string, Object | null>, key: string, fallback: boolean = false): boolean {
  const val = obj[key];
  return typeof val === 'boolean' ? val : fallback;
}

function readTimestamp(obj: Record<string, Object | null>, key: string): number {
  const val = obj[key];
  if (typeof val === 'number' && Number.isFinite(val)) {
    return Math.floor(val);
  }
  if (typeof val === 'string' && val.trim().length > 0) {
    const parsed = Date.parse(val.trim());
    if (Number.isFinite(parsed)) {
      return Math.floor(parsed);
    }
  }
  return 0;
}

function readObject(obj: Record<string, Object | null>, key: string): Record<string, Object | null> | null {
  const val = obj[key];
  if (val !== null && typeof val === 'object' && !Array.isArray(val)) {
    return val as Record<string, Object | null>;
  }
  return null;
}

function parseJsonObject(text: string): Record<string, Object | null> {
  if (text.trim().length === 0) {
    return {};
  }
  const parsed = JSON.parse(text) as Object;
  if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
    return parsed as Record<string, Object | null>;
  }
  return {};
}

function extractErrorReason(text: string): string {
  try {
    const obj = parseJsonObject(text);
    const err = readStr(obj, 'error').trim();
    if (err.length > 0) {
      return err;
    }
    const msg = readStr(obj, 'message').trim();
    if (msg.length > 0) {
      return msg;
    }
  } catch (_) {
  }
  return '';
}

function parseProfileObject(root: Record<string, Object | null>): CloudProfile {
  const src = readObject(root, 'profile') ?? readObject(root, 'user') ?? root;
  const profile = new CloudProfile();
  profile.displayName = readStr(src, 'displayName');
  profile.subtitle = readStr(src, 'subtitle');
  profile.hasAvatar = readBool(src, 'hasAvatar', false);
  profile.avatarUpdatedAt = readTimestamp(src, 'avatarUpdatedAt');
  return profile;
}

function parseDeviceObject(src: Record<string, Object | null>): CloudDeviceItem {
  const item = new CloudDeviceItem();
  item.deviceId = readStr(src, 'deviceId') || readStr(src, 'id');
  item.deviceName = readStr(src, 'deviceName');
  item.platform = readStr(src, 'platform');
  item.osInfo = readStr(src, 'osInfo');
  item.appVersion = readStr(src, 'appVersion');
  item.createdAt = readTimestamp(src, 'createdAt');
  item.lastSeenAt = readTimestamp(src, 'lastSeenAt');
  item.lastIp = readStr(src, 'lastIp');
  item.isCurrent = readBool(src, 'isCurrent', false);
  item.sseOnline = readBool(src, 'sseOnline', false);
  item.hasPushRegistration = readBool(src, 'hasPushRegistration', false);
  return item;
}

function parseNotificationItemObject(src: Record<string, Object | null>): CloudNotificationItem {
  const item = new CloudNotificationItem();
  item.seq = readTimestamp(src, 'seq');
  item.id = readStr(src, 'id');
  item.kind = readStr(src, 'kind');
  item.title = readStr(src, 'title');
  item.body = readStr(src, 'body');
  item.createdAt = readTimestamp(src, 'createdAt');
  item.sourceDeviceId = readStr(src, 'sourceDeviceId').trim() || readStr(src, 'targetDeviceId').trim();
  return item;
}

function appendIdentityHeaders(headers: Record<string, string>, identity: CloudDeviceIdentity): void {
  if (identity.deviceId.trim().length > 0) {
    headers['X-Device-Id'] = identity.deviceId.trim();
  }
  if (identity.deviceName.trim().length > 0) {
    headers['X-Device-Name'] = identity.deviceName.trim();
  }
  if (identity.platform.trim().length > 0) {
    headers['X-Device-Platform'] = identity.platform.trim();
  }
  if (identity.osInfo.trim().length > 0) {
    headers['X-Device-Os'] = identity.osInfo.trim();
  }
  if (identity.appVersion.trim().length > 0) {
    headers['X-App-Version'] = identity.appVersion.trim();
  }
}

function appendIdentityBody(body: Record<string, Object>, identity: CloudDeviceIdentity): void {
  if (identity.deviceId.trim().length > 0) {
    body['deviceId'] = identity.deviceId.trim();
  }
  if (identity.deviceName.trim().length > 0) {
    body['deviceName'] = identity.deviceName.trim();
  }
  if (identity.platform.trim().length > 0) {
    body['platform'] = identity.platform.trim();
  }
  if (identity.osInfo.trim().length > 0) {
    body['osInfo'] = identity.osInfo.trim();
  }
  if (identity.appVersion.trim().length > 0) {
    body['appVersion'] = identity.appVersion.trim();
  }
}

function validateDeviceIdIfPresent(deviceId: string): string {
  const clean = deviceId.trim();
  if (clean.length > 0 && !/^[A-Za-z0-9._-]{1,128}$/.test(clean)) {
    throw new Error('云账号设备标识无效');
  }
  return clean;
}

function readHeaderIgnoreCase(headers: Record<string, string>, name: string): string {
  const target = name.toLowerCase();
  for (const key of Object.keys(headers)) {
    if (key.toLowerCase() === target) {
      return headers[key];
    }
  }
  return '';
}

function normalizeResponseHeaders(rawHeader: Object | undefined): Record<string, string> {
  const out: Record<string, string> = {};
  if (!rawHeader || typeof rawHeader !== 'object') {
    return out;
  }
  const src = rawHeader as Record<string, Object | null>;
  for (const key of Object.keys(src)) {
    const val = src[key];
    if (typeof val === 'string') {
      out[key] = val;
    } else if (Array.isArray(val) && val.length > 0 && typeof val[0] === 'string') {
      out[key] = String(val[0]);
    }
  }
  return out;
}

function requireToken(token: string): string {
  const clean = token.trim();
  if (clean.length < 32) {
    throw new Error('云账号令牌无效（至少需要 32 个字符）');
  }
  return clean;
}

export class CloudAccountService {
  private static async sendRequest(
    baseUrl: string,
    method: http.RequestMethod,
    path: string,
    token: string = '',
    deviceId: string = '',
    bodyText: string = '',
    extraHeaders: Record<string, string> = {},
    binaryResponse: boolean = false
  ): Promise<CloudHttpResult> {
    const base = normalizeCloudSyncUrl(baseUrl);
    const cleanDeviceId = validateDeviceIdIfPresent(deviceId);
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Accept': binaryResponse ? 'image/*,application/json' : 'application/json'
      };
      if (token.trim().length > 0) {
        headers['Authorization'] = `Bearer ${token.trim()}`;
      }
      if (cleanDeviceId.length > 0) {
        headers['X-Device-Id'] = cleanDeviceId;
      }
      if (bodyText.length > 0) {
        headers['Content-Type'] = 'application/json;charset=UTF-8';
      }
      for (const k of Object.keys(extraHeaders)) {
        headers[k] = extraHeaders[k];
      }
      const response = await client.request(`${base}${path}`, {
        method: method,
        header: headers,
        extraData: bodyText.length > 0 ? bodyText : undefined,
        expectDataType: binaryResponse ? http.HttpDataType.ARRAY_BUFFER : http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 25000
      });
      const res = new CloudHttpResult();
      res.statusCode = response.responseCode;
      res.headers = normalizeResponseHeaders(response.header as Object | undefined);
      if (binaryResponse) {
        if (response.result instanceof ArrayBuffer) {
          res.bytes = new Uint8Array(response.result);
        } else if (response.result instanceof Uint8Array) {
          res.bytes = response.result;
        } else if (typeof response.result === 'string') {
          res.text = response.result;
        }
      } else {
        res.text = typeof response.result === 'string' ? response.result : '';
      }
      return res;
    } finally {
      client.destroy();
    }
  }

  private static assertSuccess(res: CloudHttpResult): void {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return;
    }
    const reason = extractErrorReason(res.text);
    throw new Error(reason.length > 0 ? `HTTP ${res.statusCode}：${reason}` : `HTTP ${res.statusCode}`);
  }

  static async getAuthInfo(baseUrl: string): Promise<CloudAuthInfo> {
    const res = await CloudAccountService.sendRequest(baseUrl, http.RequestMethod.GET, '/v1/auth/info');
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const info = new CloudAuthInfo();
    info.ok = readBool(root, 'ok', true);
    info.passwordAuth = readBool(root, 'passwordAuth', false);
    info.registrationMode = readStr(root, 'registrationMode');
    info.supportsRegistrationTicket = readBool(root, 'supportsRegistrationTicket', false);
    info.supportsPairCode = readBool(root, 'supportsPairCode', false);
    info.legacyTokensEnabled = readBool(root, 'legacyTokensEnabled', false);
    info.hasUsers = readBool(root, 'hasUsers', false);
    return info;
  }

  static async register(
    baseUrl: string,
    username: string,
    password: string,
    displayName: string,
    note: string,
    identity: CloudDeviceIdentity
  ): Promise<CloudRegisterResult> {
    const cleanUser = username.trim();
    if (cleanUser.length === 0) {
      throw new Error('请输入用户名');
    }
    if (password.length < 6) {
      throw new Error('密码至少需要 6 位');
    }
    const headers: Record<string, string> = {};
    appendIdentityHeaders(headers, identity);
    const body: Record<string, Object> = {};
    body['username'] = cleanUser;
    body['password'] = password;
    if (displayName.trim().length > 0) {
      body['displayName'] = displayName.trim();
    }
    if (note.trim().length > 0) {
      body['note'] = note.trim();
    }
    appendIdentityBody(body, identity);

    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/register', '', identity.deviceId, JSON.stringify(body), headers);
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const userObj = readObject(root, 'user');
    const deviceObj = readObject(root, 'device');
    const result = new CloudRegisterResult();
    const rawStatus = readStr(root, 'status').trim().toLowerCase();
    result.status = rawStatus.length > 0 ? rawStatus : (res.statusCode === 202 ? 'pending' : 'active');
    result.userId = readStr(root, 'userId') || (userObj ? readStr(userObj, 'id') : '');
    result.role = readStr(root, 'role') || (userObj ? readStr(userObj, 'role') : '');
    result.token = readStr(root, 'token');
    result.deviceId = readStr(root, 'deviceId') || (deviceObj ? readStr(deviceObj, 'deviceId') : identity.deviceId);
    result.deviceName = readStr(root, 'deviceName') || (deviceObj ? readStr(deviceObj, 'deviceName') : identity.deviceName);
    result.registrationTicket = readStr(root, 'registrationTicket');
    result.message = readStr(root, 'message');
    return result;
  }

  static async claimRegistration(
    baseUrl: string,
    registrationTicket: string,
    identity: CloudDeviceIdentity
  ): Promise<CloudClaimResult> {
    const cleanTicket = registrationTicket.trim();
    if (cleanTicket.length === 0) {
      throw new Error('缺少注册审批凭证');
    }
    const headers: Record<string, string> = {};
    appendIdentityHeaders(headers, identity);
    const body: Record<string, Object> = {};
    body['registrationTicket'] = cleanTicket;
    appendIdentityBody(body, identity);

    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/register/claim', '', identity.deviceId, JSON.stringify(body), headers);
    const root = parseJsonObject(res.text);
    const result = new CloudClaimResult();
    if (res.statusCode === 202) {
      result.status = 'pending';
      result.message = readStr(root, 'message') || '等待管理员审批';
      return result;
    }
    if (res.statusCode === 403) {
      result.status = 'rejected';
      result.message = readStr(root, 'error') || readStr(root, 'message') || '注册申请已被管理员拒绝';
      return result;
    }
    if (res.statusCode === 404 || res.statusCode === 410) {
      result.status = 'expired';
      result.message = readStr(root, 'error') || readStr(root, 'message') || '注册申请已过期或不存在';
      return result;
    }
    CloudAccountService.assertSuccess(res);
    const userObj = readObject(root, 'user');
    const deviceObj = readObject(root, 'device');
    const rawStatus = readStr(root, 'status').trim().toLowerCase();
    result.status = rawStatus.length > 0 ? rawStatus : 'active';
    result.userId = readStr(root, 'userId') || (userObj ? readStr(userObj, 'id') : '');
    result.role = readStr(root, 'role') || (userObj ? readStr(userObj, 'role') : '');
    result.token = readStr(root, 'token');
    result.deviceId = readStr(root, 'deviceId') || (deviceObj ? readStr(deviceObj, 'deviceId') : identity.deviceId);
    result.deviceName = readStr(root, 'deviceName') || (deviceObj ? readStr(deviceObj, 'deviceName') : identity.deviceName);
    result.message = readStr(root, 'message');
    return result;
  }

  static async login(
    baseUrl: string,
    username: string,
    password: string,
    identity: CloudDeviceIdentity
  ): Promise<CloudLoginResult> {
    const cleanUser = username.trim();
    if (cleanUser.length === 0 || password.length === 0) {
      throw new Error('请输入用户名和密码');
    }
    const headers: Record<string, string> = {};
    appendIdentityHeaders(headers, identity);
    const body: Record<string, Object> = {};
    body['username'] = cleanUser;
    body['password'] = password;
    appendIdentityBody(body, identity);

    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/login', '', identity.deviceId, JSON.stringify(body), headers);
    CloudAccountService.assertSuccess(res);
    return CloudAccountService.parseLoginRoot(parseJsonObject(res.text), identity);
  }

  static async exchangePairCode(
    baseUrl: string,
    pairCode: string,
    identity: CloudDeviceIdentity
  ): Promise<CloudLoginResult> {
    const cleanCode = pairCode.trim();
    if (cleanCode.length === 0) {
      throw new Error('请输入配对码');
    }
    const headers: Record<string, string> = {};
    appendIdentityHeaders(headers, identity);
    const body: Record<string, Object> = {};
    body['pairCode'] = cleanCode;
    appendIdentityBody(body, identity);

    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/pair-exchange', '', identity.deviceId, JSON.stringify(body), headers);
    CloudAccountService.assertSuccess(res);
    return CloudAccountService.parseLoginRoot(parseJsonObject(res.text), identity);
  }

  private static parseLoginRoot(root: Record<string, Object | null>, identity: CloudDeviceIdentity): CloudLoginResult {
    const userObj = readObject(root, 'user');
    const deviceObj = readObject(root, 'device');
    const out = new CloudLoginResult();
    out.userId = readStr(root, 'userId') || (userObj ? readStr(userObj, 'id') : '');
    out.role = readStr(root, 'role') || (userObj ? readStr(userObj, 'role') : '');
    out.displayName = readStr(root, 'displayName') || (userObj ? readStr(userObj, 'displayName') : '');
    out.subtitle = readStr(root, 'subtitle') || (userObj ? readStr(userObj, 'subtitle') : '');
    out.hasAvatar = readBool(root, 'hasAvatar', userObj ? readBool(userObj, 'hasAvatar', false) : false);
    out.avatarUpdatedAt = readTimestamp(root, 'avatarUpdatedAt') ||
      (userObj ? readTimestamp(userObj, 'avatarUpdatedAt') : 0);
    out.token = readStr(root, 'token');
    out.deviceId = readStr(root, 'deviceId') || (deviceObj ? readStr(deviceObj, 'deviceId') : identity.deviceId);
    out.deviceName = readStr(root, 'deviceName') || (deviceObj ? readStr(deviceObj, 'deviceName') : identity.deviceName);
    out.authType = readStr(root, 'authType') || 'password';
    return out;
  }

  static async createPairCode(baseUrl: string, token: string, deviceId: string): Promise<CloudPairCodeResult> {
    const cleanToken = requireToken(token);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/pair-code', cleanToken, deviceId, '{}');
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const out = new CloudPairCodeResult();
    out.pairCode = readStr(root, 'pairCode');
    out.expiresAt = readTimestamp(root, 'expiresAt');
    const expSec = readTimestamp(root, 'expiresInSeconds');
    out.expiresInSeconds = expSec > 0 ? expSec : 300;
    return out;
  }

  static async logout(baseUrl: string, token: string, deviceId: string): Promise<void> {
    const cleanToken = requireToken(token);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/logout', cleanToken, deviceId, '{}');
    CloudAccountService.assertSuccess(res);
  }

  static async changePassword(
    baseUrl: string,
    token: string,
    deviceId: string,
    currentPassword: string,
    newPassword: string,
    revokeOtherSessions: boolean,
    legacyDisplayName: string = ''
  ): Promise<void> {
    const cleanToken = requireToken(token);
    if (newPassword.length < 6) {
      throw new Error('新密码至少需要 6 位');
    }
    const body: Record<string, Object> = {};
    if (currentPassword.length > 0) {
      body['currentPassword'] = currentPassword;
    }
    body['newPassword'] = newPassword;
    body['revokeOtherSessions'] = revokeOtherSessions;
    if (legacyDisplayName.trim().length > 0) {
      body['displayName'] = legacyDisplayName.trim();
    }
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.POST, '/v1/auth/password', cleanToken, deviceId, JSON.stringify(body));
    CloudAccountService.assertSuccess(res);
  }

  static async getMe(
    baseUrl: string,
    token: string,
    deviceId: string,
    identity?: CloudDeviceIdentity
  ): Promise<CloudMeResult> {
    const cleanToken = requireToken(token);
    const resolvedIdentity = identity ?? detectCloudDeviceIdentity(deviceId);
    const headers: Record<string, string> = {};
    appendIdentityHeaders(headers, resolvedIdentity);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.GET, '/v1/auth/me', cleanToken, deviceId, '', headers);
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const userObj = readObject(root, 'user');
    const deviceObj = readObject(root, 'device');
    const out = new CloudMeResult();
    out.userId = readStr(root, 'userId') || (userObj ? readStr(userObj, 'id') : '');
    out.role = readStr(root, 'role') || (userObj ? readStr(userObj, 'role') : '');
    out.displayName = readStr(root, 'displayName') || (userObj ? readStr(userObj, 'displayName') : '');
    out.subtitle = readStr(root, 'subtitle') || (userObj ? readStr(userObj, 'subtitle') : '');
    out.hasAvatar = readBool(root, 'hasAvatar', userObj ? readBool(userObj, 'hasAvatar', false) : false);
    out.avatarUpdatedAt = readTimestamp(root, 'avatarUpdatedAt') ||
      (userObj ? readTimestamp(userObj, 'avatarUpdatedAt') : 0);
    out.authType = readStr(root, 'authType');
    out.hasPassword = readBool(root, 'hasPassword', userObj ? readBool(userObj, 'hasPassword', false) : false);
    out.device = deviceObj ? parseDeviceObject(deviceObj) : null;
    return out;
  }

  static async getProfile(baseUrl: string, token: string, deviceId: string): Promise<CloudProfile> {
    const cleanToken = requireToken(token);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.GET, '/v1/auth/profile', cleanToken, deviceId);
    CloudAccountService.assertSuccess(res);
    return parseProfileObject(parseJsonObject(res.text));
  }

  static async updateProfile(
    baseUrl: string,
    token: string,
    deviceId: string,
    displayName: string,
    subtitle: string
  ): Promise<CloudProfile> {
    const cleanToken = requireToken(token);
    const body: Record<string, Object> = {};
    body['displayName'] = displayName.trim();
    body['subtitle'] = subtitle.trim();
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.PATCH, '/v1/auth/profile', cleanToken, deviceId, JSON.stringify(body));
    CloudAccountService.assertSuccess(res);
    return parseProfileObject(parseJsonObject(res.text));
  }

  static async downloadAvatar(
    baseUrl: string,
    token: string,
    deviceId: string,
    etag: string = ''
  ): Promise<CloudAvatarDownload> {
    const cleanToken = requireToken(token);
    const extraHeaders: Record<string, string> = {};
    if (etag.trim().length > 0) {
      extraHeaders['If-None-Match'] = etag.trim();
    }
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.GET, '/v1/auth/profile/avatar', cleanToken, deviceId, '', extraHeaders, true);
    const out = new CloudAvatarDownload();
    const respEtag = readHeaderIgnoreCase(res.headers, 'etag');
    const respMime = readHeaderIgnoreCase(res.headers, 'content-type');
    if (res.statusCode === 304) {
      out.status = 'not_modified';
      out.etag = respEtag.length > 0 ? respEtag : etag.trim();
      out.mimeType = respMime;
      return out;
    }
    if (res.statusCode === 404) {
      out.status = 'missing';
      return out;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      out.status = 'ok';
      out.bytes = res.bytes;
      out.etag = respEtag;
      out.mimeType = respMime;
      return out;
    }
    let detail = '';
    if (res.text.length > 0) {
      detail = extractErrorReason(res.text);
    } else if (res.bytes !== null && res.bytes.length > 0) {
      try {
        const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        detail = extractErrorReason(decoder.decodeToString(res.bytes));
      } catch (_) {
      }
    }
    throw new Error(detail.length > 0 ? `HTTP ${res.statusCode}：${detail}` : `HTTP ${res.statusCode}`);
  }

  static async uploadAvatar(
    baseUrl: string,
    token: string,
    deviceId: string,
    bytes: Uint8Array
  ): Promise<CloudProfile> {
    const cleanToken = requireToken(token);
    detectAvatarMimeType(bytes);
    const base64 = new util.Base64Helper().encodeToStringSync(bytes);
    const body: Record<string, Object> = {};
    body['dataBase64'] = base64;
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.PUT, '/v1/auth/profile/avatar', cleanToken, deviceId, JSON.stringify(body));
    CloudAccountService.assertSuccess(res);
    return parseProfileObject(parseJsonObject(res.text));
  }

  static async deleteAvatar(baseUrl: string, token: string, deviceId: string): Promise<CloudProfile> {
    const cleanToken = requireToken(token);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.DELETE, '/v1/auth/profile/avatar', cleanToken, deviceId);
    CloudAccountService.assertSuccess(res);
    return parseProfileObject(parseJsonObject(res.text));
  }

  static async listDevices(baseUrl: string, token: string, deviceId: string): Promise<CloudDeviceItem[]> {
    const cleanToken = requireToken(token);
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.GET, '/v1/auth/devices', cleanToken, deviceId);
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const rawDevices = root['devices'];
    const devices: CloudDeviceItem[] = [];
    if (Array.isArray(rawDevices)) {
      for (const entry of rawDevices as Object[]) {
        if (entry !== null && typeof entry === 'object' && !Array.isArray(entry)) {
          devices.push(parseDeviceObject(entry as Record<string, Object | null>));
        }
      }
    }
    return devices;
  }

  static async renameDevice(
    baseUrl: string,
    token: string,
    currentDeviceId: string,
    targetDeviceId: string,
    deviceName: string,
    osInfo: string = '',
    appVersion: string = ''
  ): Promise<CloudDeviceItem> {
    const cleanToken = requireToken(token);
    const cleanName = deviceName.trim();
    if (cleanName.length === 0) {
      throw new Error('设备名称不能为空');
    }
    const cleanTarget = targetDeviceId.trim();
    const isCurrent = cleanTarget.length === 0 || cleanTarget === currentDeviceId.trim();
    const path = isCurrent
      ? '/v1/auth/devices/current'
      : `/v1/auth/devices/${encodeURIComponent(cleanTarget)}`;
    const body: Record<string, Object> = {};
    body['deviceName'] = cleanName;
    if (osInfo.trim().length > 0) {
      body['osInfo'] = osInfo.trim();
    }
    if (appVersion.trim().length > 0) {
      body['appVersion'] = appVersion.trim();
    }
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.PATCH, path, cleanToken, currentDeviceId, JSON.stringify(body));
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const devObj = readObject(root, 'device') ?? root;
    return parseDeviceObject(devObj);
  }

  static async revokeDevice(
    baseUrl: string,
    token: string,
    currentDeviceId: string,
    targetDeviceId: string
  ): Promise<void> {
    const cleanToken = requireToken(token);
    const cleanTarget = targetDeviceId.trim();
    if (cleanTarget.length === 0) {
      throw new Error('目标设备标识不能为空');
    }
    const res = await CloudAccountService.sendRequest(
      baseUrl, http.RequestMethod.DELETE, `/v1/auth/devices/${encodeURIComponent(cleanTarget)}`, cleanToken, currentDeviceId);
    CloudAccountService.assertSuccess(res);
  }

  static async fetchNotifications(
    baseUrl: string,
    token: string,
    deviceId: string,
    sinceSeq: number,
    limit: number = 50
  ): Promise<CloudNotificationsResponse> {
    const cleanToken = requireToken(token);
    const safeSince = Math.max(0, Math.floor(sinceSeq));
    const safeLimit = Math.max(1, Math.min(200, Math.floor(limit)));
    const cleanDevice = deviceId.trim();
    const deviceParam = cleanDevice.length > 0 ? `&deviceId=${encodeURIComponent(cleanDevice)}` : '';
    const res = await CloudAccountService.sendRequest(
      baseUrl,
      http.RequestMethod.GET,
      `/v1/notifications?since=${safeSince}&limit=${safeLimit}${deviceParam}`,
      cleanToken,
      deviceId
    );
    CloudAccountService.assertSuccess(res);
    const root = parseJsonObject(res.text);
    const out = new CloudNotificationsResponse();
    out.latestSeq = readTimestamp(root, 'latestSeq');
    out.serverTimeMs = readTimestamp(root, 'serverTimeMs');
    const rawItems = root['items'];
    if (Array.isArray(rawItems)) {
      for (const entry of rawItems as Object[]) {
        if (entry !== null && typeof entry === 'object' && !Array.isArray(entry)) {
          out.items.push(parseNotificationItemObject(entry as Record<string, Object | null>));
        }
      }
    }
    return out;
  }
}
