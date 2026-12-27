import { http } from '@kit.NetworkKit';
import { DEFAULT_YKT_BASE_URL, LocalState, normalizeYktBaseUrl } from '../model/AppSettings';
import { ScheduleFile } from '../model/Schedule';
import { TodoItem } from '../model/TodoItem';

export class CloudPushUtility {
  electricityAccount: string = '';
  electricityLowThreshold: number = 20;
  notifyElectricityLowBalance: boolean = true;
  notifyWaterBill: boolean = true;
}

export class CloudPushReminderRules {
  notifyOnNewHomework: boolean = true;
  notifyDueSoon: boolean = true;
  dueSoonMinutes: number = 60;
  notifyOverdue: boolean = true;
  overdueDigestTime: string = '08:00';
  classReminderMinutes: number = 15;
  courseLiveViewEnabled: boolean = true;
}

export const VALID_CLOUD_PUSH_CATEGORIES: string[] = [
  'auto', 'huawei_direct', 'huawei_relay', 'android_pull', 'webhook', 'sse_only'
];

export function normalizeCloudPushCategory(value: string): string {
  const lowered = value.trim().toLowerCase();
  return VALID_CLOUD_PUSH_CATEGORIES.indexOf(lowered) >= 0 ? lowered : 'auto';
}

export function normalizeCloudPushProfile(value: string): string {
  const trimmed = value.trim();
  return /^[A-Za-z0-9._-]{1,32}$/.test(trimmed) ? trimmed : '';
}

export class CloudPushExternalChannel {
  type: string = '';
  url: string = '';
  token: string = '';
  name: string = '';
  enabled: boolean = true;
}

export class CloudPushDevicePatch {
  pushEnabled?: boolean;
  pushCategory?: string;
  pushProfile?: string;
  enableSseNotifications?: boolean;
  channels?: CloudPushExternalChannel[];
}

export class CloudPushRegistration {
  contractVersion: number = 3;
  pushToken: string = '';
  pushEnabled: boolean = true;
  pushCategory: string = 'auto';
  pushProfile: string = '';
  enableSseNotifications: boolean = true;
  sessions: Record<string, string> = {};
  term: number = 202601;
  universityId: number = 3214;
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL;
  termStartDate: string = '';
  utility: CloudPushUtility = new CloudPushUtility();
  reminders: CloudPushReminderRules = new CloudPushReminderRules();
  todos: TodoItem[] = [];
  schedule: ScheduleFile = new ScheduleFile();
  localState: LocalState = new LocalState();
  channels: CloudPushExternalChannel[] = [];
}

interface CloudPushErrorResponse {
  error?: string;
}

export function normalizeCloudPushUrl(value: string): string {
  const normalized = value.trim().replace(/\/+$/, '');
  if (normalized.length === 0 || normalized.length > 500 || /[\s?#@]/.test(normalized)) {
    throw new Error('服务端地址无效');
  }
  const secure = /^https:\/\/(?:[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*|\[[0-9A-Fa-f:]+\])(?::\d{1,5})?(?:\/[A-Za-z0-9._~!$&'()*+,;=:/%-]*)?$/.test(normalized);
  const local = /^http:\/\/(?:localhost|127\.0\.0\.1)(?::\d{1,5})?(?:\/[A-Za-z0-9._~!$&'()*+,;=:/%-]*)?$/.test(normalized);
  if (!secure && !local) {
    throw new Error('服务端地址必须使用 https://（本机调试可用 http://127.0.0.1）');
  }
  return normalized;
}

export function hasCloudPushSource(hasHomeworkSession: boolean, hasWaterSession: boolean,
  electricityAccount: string, hasLocalContent: boolean = false): boolean {
  return hasHomeworkSession || hasWaterSession || electricityAccount.trim().length > 0 || hasLocalContent;
}

export class CloudPushPollResult {
  skipped: boolean = false;
  pushError: string = '';
}

export function parseCloudPushPollResult(raw: string): CloudPushPollResult {
  const result = new CloudPushPollResult();
  const trimmed = raw.trim();
  if (trimmed.length === 0) {
    return result;
  }
  try {
    const parsed = JSON.parse(trimmed) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      const root = parsed as Record<string, Object | null>;
      result.skipped = root.skipped === true;
      result.pushError = typeof root.pushError === 'string' ? root.pushError.trim() : '';
    }
  } catch (_) {
  }
  return result;
}

function serializeExternalChannels(channels: CloudPushExternalChannel[]): Object[] {
  const out: Object[] = [];
  for (const ch of channels) {
    if (!ch || typeof ch !== 'object') {
      continue;
    }
    const chType = typeof ch.type === 'string' ? ch.type.trim().toLowerCase() : '';
    const chUrl = typeof ch.url === 'string' ? ch.url.trim() : '';
    if (chType.length === 0 || chUrl.length === 0) {
      continue;
    }
    const dto = new CloudPushExternalChannel();
    dto.type = chType;
    dto.url = chUrl;
    dto.token = typeof ch.token === 'string' ? ch.token.trim() : '';
    dto.name = typeof ch.name === 'string' ? ch.name.trim() : '';
    dto.enabled = ch.enabled !== false;
    out.push(dto);
  }
  return out;
}

export function serializeCloudPushRegistration(registration: CloudPushRegistration): string {
  const payload: Record<string, Object> = {};
  payload['contractVersion'] = registration.contractVersion;
  payload['pushToken'] = registration.pushToken;
  payload['pushEnabled'] = registration.pushEnabled;
  payload['pushCategory'] = normalizeCloudPushCategory(registration.pushCategory);
  const profile = normalizeCloudPushProfile(registration.pushProfile);
  if (profile.length > 0) {
    payload['pushProfile'] = profile;
  }
  payload['enableSseNotifications'] = registration.enableSseNotifications;
  payload['sessions'] = registration.sessions;
  payload['term'] = registration.term;
  payload['universityId'] = registration.universityId;
  if (typeof registration.yktBaseUrl === 'string' && registration.yktBaseUrl.trim().length > 0) {
    payload['yktBaseUrl'] = normalizeYktBaseUrl(registration.yktBaseUrl);
  }
  payload['termStartDate'] = registration.termStartDate;
  payload['utility'] = registration.utility;
  payload['reminders'] = registration.reminders;
  payload['todos'] = registration.todos;
  payload['schedule'] = registration.schedule;
  payload['localState'] = registration.localState;
  if (Array.isArray(registration.channels) && registration.channels.length > 0) {
    const channels = serializeExternalChannels(registration.channels);
    if (channels.length > 0) {
      payload['channels'] = channels;
    }
  }
  return JSON.stringify(payload);
}

export class CloudPushService {
  static async register(url: string, deviceId: string, apiKey: string,
    registration: CloudPushRegistration): Promise<void> {
    await CloudPushService.request(
      url, deviceId, apiKey, http.RequestMethod.PUT, serializeCloudPushRegistration(registration), '');
  }

  static async patchDeviceSettings(url: string, deviceId: string, apiKey: string,
    patch: CloudPushDevicePatch): Promise<void> {
    const body: Record<string, Object> = {};
    if (patch.pushEnabled !== undefined) {
      body['pushEnabled'] = patch.pushEnabled;
    }
    if (patch.pushCategory !== undefined) {
      body['pushCategory'] = normalizeCloudPushCategory(patch.pushCategory);
    }
    if (patch.pushProfile !== undefined) {
      body['pushProfile'] = normalizeCloudPushProfile(patch.pushProfile);
    }
    if (patch.enableSseNotifications !== undefined) {
      body['enableSseNotifications'] = patch.enableSseNotifications;
    }
    if (patch.channels !== undefined) {
      body['channels'] = serializeExternalChannels(patch.channels);
    }
    await CloudPushService.request(url, deviceId, apiKey, http.RequestMethod.PATCH, JSON.stringify(body), '');
  }

  static async remove(url: string, deviceId: string, apiKey: string): Promise<void> {
    await CloudPushService.request(url, deviceId, apiKey, http.RequestMethod.DELETE, '', '');
  }

  static async poll(url: string, deviceId: string, apiKey: string): Promise<CloudPushPollResult> {
    const raw = await CloudPushService.request(url, deviceId, apiKey, http.RequestMethod.POST, '{}', '/poll');
    return parseCloudPushPollResult(raw);
  }

  private static async request(baseUrl: string, deviceId: string, apiKey: string,
    method: http.RequestMethod, body: string, suffix: string): Promise<string> {
    const base = normalizeCloudPushUrl(baseUrl);
    if (!/^[A-Za-z0-9._-]{1,128}$/.test(deviceId)) {
      throw new Error('云推送设备标识无效');
    }
    if (apiKey.length < 32) {
      throw new Error('API 密钥至少需要 32 个字符');
    }
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Authorization': `Bearer ${apiKey}`,
        'Accept': 'application/json',
        'Content-Type': 'application/json;charset=UTF-8'
      };
      const response = await client.request(`${base}/v1/devices/${deviceId}${suffix}`, {
        method: method,
        header: headers,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: suffix === '/poll' ? 45000 : 20000
      });
      if (response.responseCode >= 200 && response.responseCode < 300) {
        return typeof response.result === 'string' ? response.result : '';
      }
      let reason = '';
      try {
        const result = JSON.parse(response.result as string) as CloudPushErrorResponse;
        reason = result.error ?? '';
      } catch (_) {
      }
      throw new Error(`云推送服务返回 HTTP ${response.responseCode}${reason.length > 0 ? `：${reason}` : ''}`);
    } finally {
      client.destroy();
    }
  }
}
