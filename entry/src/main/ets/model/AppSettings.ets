import { migratePortalUrl } from '../service/CookieJar';

export const DEFAULT_YKT_BASE_URL: string = 'https://changjiang.yuketang.cn';

export interface YktBaseUrlPreset {
  label: string;
  url: string;
}

export const YKT_BASE_URL_PRESETS: YktBaseUrlPreset[] = [
  { label: '长江', url: 'https://changjiang.yuketang.cn' },
  { label: '荷塘', url: 'https://pro.yuketang.cn' },
  { label: '黄河', url: 'https://huanghe.yuketang.cn' },
  { label: '标准版', url: 'https://www.yuketang.cn' }
];

export function isValidYktBaseUrl(raw: string): boolean {
  if (typeof raw !== 'string') {
    return false;
  }
  const cleaned = raw.trim().replace(/\/+$/, '');
  if (cleaned.length === 0 || /\s/.test(cleaned)) {
    return false;
  }
  const match = /^https:\/\/([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)$/i.exec(cleaned);
  if (match === null) {
    return false;
  }
  const host = match[1].toLowerCase();
  return host === 'yuketang.cn' || host.endsWith('.yuketang.cn');
}

export function normalizeYktBaseUrl(raw: string): string {
  if (typeof raw !== 'string') {
    return DEFAULT_YKT_BASE_URL;
  }
  const cleaned = raw.trim().replace(/\/+$/, '');
  if (!isValidYktBaseUrl(cleaned)) {
    return DEFAULT_YKT_BASE_URL;
  }
  const match = /^https:\/\/([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)$/i.exec(cleaned);
  if (match === null) {
    return DEFAULT_YKT_BASE_URL;
  }
  return `https://${match[1].toLowerCase()}`;
}

export function isValidJwUrl(raw: string): boolean {
  if (typeof raw !== 'string') {
    return false;
  }
  const trimmed = raw.trim();
  if (trimmed.length === 0 || trimmed.length > 500 || /[\s"'<>`\\]/.test(trimmed)) {
    return false;
  }
  const match = /^https?:\/\/([^/?#]+)(?:[/?#].*)?$/i.exec(trimmed);
  if (match === null) {
    return false;
  }
  const authority = match[1];
  if (authority.length === 0 || authority.indexOf('@') >= 0) {
    return false;
  }
  let host = authority;
  if (authority.startsWith('[')) {
    const closeIdx = authority.indexOf(']');
    if (closeIdx <= 1) {
      return false;
    }
    host = authority.substring(1, closeIdx);
    const rest = authority.substring(closeIdx + 1);
    if (rest.length > 0 && !/^:\d{1,5}$/.test(rest)) {
      return false;
    }
    if (rest.length > 1) {
      const port = Number(rest.substring(1));
      if (!Number.isFinite(port) || port < 1 || port > 65535) {
        return false;
      }
    }
    return /^[0-9A-Fa-f:]+$/.test(host) && host.indexOf(':') >= 0;
  }
  const colonIdx = authority.indexOf(':');
  if (colonIdx >= 0) {
    if (authority.indexOf(':', colonIdx + 1) >= 0) {
      return false;
    }
    host = authority.substring(0, colonIdx);
    const portStr = authority.substring(colonIdx + 1);
    if (!/^\d{1,5}$/.test(portStr)) {
      return false;
    }
    const port = Number(portStr);
    if (!Number.isFinite(port) || port < 1 || port > 65535) {
      return false;
    }
  }
  if (host.length === 0 || host.startsWith('.') || host.endsWith('.') || host.indexOf('..') >= 0) {
    return false;
  }
  return /^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*$/.test(host);
}

export function normalizeUpdateSource(raw: string): string {
  if (typeof raw !== 'string') {
    return 'auto';
  }
  const lowered = raw.trim().toLowerCase();
  if (lowered === 'gitea' || lowered === 'github') {
    return lowered;
  }
  return 'auto';
}

export const VALID_CLOUD_PUSH_EXTERNAL_CHANNEL_TYPES: string[] = [
  'ntfy', 'bark', 'gotify', 'dengdeng', 'wecom', 'feishu', 'dingtalk', 'webhook'
];

export function normalizeCloudPushExternalChannelType(raw: string): string {
  if (typeof raw !== 'string') {
    return '';
  }
  const lowered = raw.trim().toLowerCase();
  return VALID_CLOUD_PUSH_EXTERNAL_CHANNEL_TYPES.indexOf(lowered) >= 0 ? lowered : '';
}

export class AppSettings {
  schemaVersion: number = 1;
  campusProfile: string = 'general';
  enableChaoxing: boolean = true;
  enablePigai: boolean = true;
  enableJwAcademic: boolean = true;
  enableUtilityModule: boolean = false;
  enableZcstCampusServices: boolean = false;
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL;
  schoolOaUrl: string = '';
  universityId: number = 0;
  term: number = 0;
  termStartDate: string = '';
  themeModeIndex: number = 2;
  immersiveGlassEnabled: boolean = true;
  listGroupModeIndex: number = 0;
  listSortModeIndex: number = 0;
  autoRefreshMinutes: number = 30;
  autoCheckUpdates: boolean = false;
  notifyOnNewHomework: boolean = true;
  notifyDueSoon: boolean = true;
  dueSoonMinutes: number = 60;
  notifyOverdue: boolean = true;
  overdueDigestTime: string = '08:00';
  classReminderMinutes: number = 15;
  courseLiveViewEnabled: boolean = true;
  customUserName: string = '';
  customUserSubtitle: string = '';
  hideLocallyDone: boolean = true;
  jwUrl: string = '';
  portalUrl: string = '';
  wallpaperPath: string = '';
  wallpaperTransparency: number = 40;
  electricityAccount: string = '';
  electricityLowBalanceThreshold: number = 20;
  notifyElectricityLowBalance: boolean = true;
  showWaterHistory: boolean = false;
  notifyWaterBill: boolean = true;
  watchBundleName: string = 'com.CompanyName.UniversityTodos';
  watchFingerprint: string = '';
  cloudPushEnabled: boolean = false;
  cloudPushUrl: string = '';
  cloudPushDeviceId: string = '';
  cloudSyncEnabled: boolean = false;
  cloudSyncUrl: string = '';
  cloudSyncDeviceId: string = '';
  cloudSyncIntervalMinutes: number = 5;
  cloudSyncManualTodos: boolean = true;
  cloudSyncPeriodSchedules: boolean = true;
  cloudSyncOnNewItem: boolean = true;
  cloudAccountUserId: string = '';
  cloudAccountRole: string = '';
  cloudAccountAuthType: string = '';
  cloudAccountDeviceName: string = '';
  cloudAvatarPath: string = '';
  cloudAvatarEtag: string = '';
  cloudAvatarUpdatedAt: number = 0;
  cloudPushCategory: string = 'auto';
  cloudPushProfile: string = '';
  updateSource: string = 'auto';
  cloudPushExternalChannelType: string = '';
  cloudPushExternalChannelUrl: string = '';
  cloudPushExternalChannelToken: string = '';

  static from(value: AppSettings): AppSettings {
    const settings = new AppSettings();
    settings.schemaVersion = value.schemaVersion ?? 1;
    const rawProfile = typeof value.campusProfile === 'string' ? value.campusProfile.trim().toLowerCase() : '';
    const hasExplicitProfile = rawProfile === 'general' || rawProfile === 'zcst';
    const hasLegacyZcstTrace =
      value.universityId === 3214 ||
      (typeof value.electricityAccount === 'string' && value.electricityAccount.trim().length > 0) ||
      (typeof value.portalUrl === 'string' && value.portalUrl.toLowerCase().indexOf('zcst.edu.cn') >= 0) ||
      (typeof value.jwUrl === 'string' && value.jwUrl.toLowerCase().indexOf('zcst.edu.cn') >= 0);
    settings.campusProfile = hasExplicitProfile
      ? rawProfile
      : (hasLegacyZcstTrace ? 'zcst' : 'general');
    const defaultZcstEnabled = settings.campusProfile === 'zcst';
    settings.enableChaoxing = typeof value.enableChaoxing === 'boolean' ? value.enableChaoxing : true;
    settings.enablePigai = typeof value.enablePigai === 'boolean' ? value.enablePigai : true;
    settings.enableJwAcademic = typeof value.enableJwAcademic === 'boolean' ? value.enableJwAcademic : true;
    settings.enableUtilityModule = typeof value.enableUtilityModule === 'boolean'
      ? value.enableUtilityModule : defaultZcstEnabled;
    settings.enableZcstCampusServices = typeof value.enableZcstCampusServices === 'boolean'
      ? value.enableZcstCampusServices : defaultZcstEnabled;
    settings.yktBaseUrl = typeof value.yktBaseUrl === 'string' && value.yktBaseUrl.trim().length > 0
      ? normalizeYktBaseUrl(value.yktBaseUrl) : DEFAULT_YKT_BASE_URL;
    settings.schoolOaUrl = typeof value.schoolOaUrl === 'string' ? value.schoolOaUrl.trim() : '';
    settings.universityId = typeof value.universityId === 'number' && Number.isFinite(value.universityId) && value.universityId > 0
      ? Math.floor(value.universityId) : 0;
    settings.term = typeof value.term === 'number' && Number.isFinite(value.term) && value.term > 0
      ? Math.floor(value.term) : 0;
    settings.termStartDate = value.termStartDate ?? '';
    settings.themeModeIndex = value.themeModeIndex ?? 2;
    settings.immersiveGlassEnabled = value.immersiveGlassEnabled ?? true;
    settings.listGroupModeIndex = value.listGroupModeIndex ?? 0;
    settings.listSortModeIndex = value.listSortModeIndex ?? 0;
    settings.autoRefreshMinutes = value.autoRefreshMinutes ?? 30;
    settings.autoCheckUpdates = value.autoCheckUpdates ?? false;
    settings.notifyOnNewHomework = value.notifyOnNewHomework ?? true;
    settings.notifyDueSoon = value.notifyDueSoon ?? true;
    settings.dueSoonMinutes = value.dueSoonMinutes ?? 60;
    settings.notifyOverdue = value.notifyOverdue ?? true;
    settings.overdueDigestTime = value.overdueDigestTime ?? '08:00';
    settings.classReminderMinutes = value.classReminderMinutes ?? 15;
    settings.courseLiveViewEnabled = value.courseLiveViewEnabled ?? true;
    settings.customUserName = value.customUserName ?? '';
    settings.customUserSubtitle = value.customUserSubtitle ?? '';
    settings.hideLocallyDone = value.hideLocallyDone ?? true;
    settings.jwUrl = value.jwUrl ?? '';
    settings.portalUrl = migratePortalUrl(value.portalUrl ?? '');
    settings.wallpaperPath = value.wallpaperPath ?? '';
    settings.wallpaperTransparency = value.wallpaperTransparency ?? 40;
    settings.electricityAccount = value.electricityAccount ?? '';
    settings.electricityLowBalanceThreshold = value.electricityLowBalanceThreshold ?? 20;
    settings.notifyElectricityLowBalance = value.notifyElectricityLowBalance ?? true;
    settings.showWaterHistory = value.showWaterHistory ?? false;
    settings.notifyWaterBill = value.notifyWaterBill ?? true;
    settings.watchBundleName = value.watchBundleName ?? 'com.CompanyName.UniversityTodos';
    settings.watchFingerprint = value.watchFingerprint ?? '';
    settings.cloudPushEnabled = value.cloudPushEnabled ?? false;
    settings.cloudPushUrl = value.cloudPushUrl ?? '';
    settings.cloudPushDeviceId = value.cloudPushDeviceId ?? '';
    settings.cloudSyncEnabled = value.cloudSyncEnabled ?? false;
    settings.cloudSyncUrl = value.cloudSyncUrl ? value.cloudSyncUrl.trim() : '';
    settings.cloudSyncDeviceId = value.cloudSyncDeviceId ?? '';
    settings.cloudSyncIntervalMinutes = typeof value.cloudSyncIntervalMinutes === 'number'
      ? value.cloudSyncIntervalMinutes : 5;
    settings.cloudSyncManualTodos = value.cloudSyncManualTodos ?? true;
    settings.cloudSyncPeriodSchedules = value.cloudSyncPeriodSchedules ?? true;
    settings.cloudSyncOnNewItem = value.cloudSyncOnNewItem ?? true;
    settings.cloudAccountUserId = value.cloudAccountUserId ?? '';
    settings.cloudAccountRole = value.cloudAccountRole ?? '';
    settings.cloudAccountAuthType = value.cloudAccountAuthType ?? '';
    settings.cloudAccountDeviceName = value.cloudAccountDeviceName ?? '';
    settings.cloudAvatarPath = value.cloudAvatarPath ?? '';
    settings.cloudAvatarEtag = value.cloudAvatarEtag ?? '';
    settings.cloudAvatarUpdatedAt = typeof value.cloudAvatarUpdatedAt === 'number' && Number.isFinite(value.cloudAvatarUpdatedAt)
      ? Math.floor(value.cloudAvatarUpdatedAt) : 0;
    settings.cloudPushCategory = typeof value.cloudPushCategory === 'string' && value.cloudPushCategory.trim().length > 0
      ? value.cloudPushCategory.trim() : 'auto';
    settings.cloudPushProfile = typeof value.cloudPushProfile === 'string' ? value.cloudPushProfile.trim() : '';
    settings.updateSource = normalizeUpdateSource(typeof value.updateSource === 'string' ? value.updateSource : '');
    settings.cloudPushExternalChannelType = normalizeCloudPushExternalChannelType(
      typeof value.cloudPushExternalChannelType === 'string' ? value.cloudPushExternalChannelType : '');
    settings.cloudPushExternalChannelUrl = typeof value.cloudPushExternalChannelUrl === 'string'
      ? value.cloudPushExternalChannelUrl.trim() : '';
    settings.cloudPushExternalChannelToken = typeof value.cloudPushExternalChannelToken === 'string'
      ? value.cloudPushExternalChannelToken.trim() : '';
    return settings;
  }

  normalizedAutoRefreshMinutes(): number {
    if (this.autoRefreshMinutes <= 0) {
      return 0;
    }
    return Math.max(5, Math.min(1440, Math.round(this.autoRefreshMinutes)));
  }

  normalizedDueSoonMinutes(): number {
    return Math.max(5, Math.min(1440, Math.round(this.dueSoonMinutes)));
  }

  normalizedClassReminderMinutes(): number {
    return Math.max(0, Math.min(120, Math.round(this.classReminderMinutes)));
  }

  normalizedCloudSyncIntervalMinutes(): number {
    if (this.cloudSyncIntervalMinutes <= 0) {
      return 0;
    }
    return Math.max(1, Math.min(1440, Math.round(this.cloudSyncIntervalMinutes)));
  }
}

export class LocalState {
  schemaVersion: number = 1;
  done: string[] = [];
  readAnnouncements: string[] = [];
  starred: string[] = [];
  inMyDay: string[] = [];

  static from(value: LocalState): LocalState {
    const state = new LocalState();
    state.schemaVersion = value.schemaVersion ?? 1;
    state.done = value.done ?? [];
    state.readAnnouncements = value.readAnnouncements ?? [];
    state.starred = value.starred ?? [];
    state.inMyDay = value.inMyDay ?? [];
    return state;
  }
}

export function contains(values: string[], id: string): boolean {
  return values.indexOf(id) >= 0;
}

export function setMarker(values: string[], id: string, enabled: boolean): string[] {
  const result = values.filter((value: string) => value !== id);
  if (enabled) {
    result.push(id);
  }
  return result;
}
