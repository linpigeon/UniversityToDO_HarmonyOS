import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import {
  AppSettings,
  DEFAULT_YKT_BASE_URL,
  isValidJwUrl,
  isValidYktBaseUrl,
  LocalState,
  normalizeUpdateSource,
  normalizeYktBaseUrl,
  setMarker
} from '../model/AppSettings';
import {
  NamedTimetable,
  PeriodScheduleProfile,
  PeriodSlot,
  ScheduleFile,
  ScheduleItem,
  ScheduleOverride,
  ScheduleOverrideType,
  WeekParity
} from '../model/Schedule';
import { normalizeTags, TodoItem, TodoKind, TodoPriority, TodoStatus } from '../model/TodoItem';

export const CLOUD_SYNC_PROTOCOL_VERSION: number = 1;
export const DEFAULT_CLOUD_SYNC_URL: string = 'https://sync.pigeon-lin.top';
export const KIND_MANUAL_TODO: string = 'manual_todo';
export const KIND_LOCAL_FLAG: string = 'local_flag';
export const KIND_SCHEDULE: string = 'schedule';
export const SCHEDULE_RECORD_ID: string = 'periods-bundle';
export const KIND_OVERVIEW_CARDS: string = 'overview_cards';
export const OVERVIEW_CARDS_RECORD_ID: string = 'default';
const PAIRING_PREFIX: string = 'utodo-sync://v1?';

export class CloudSyncPairing {
  url: string = '';
  token: string = '';
}

export class CloudSyncHealth {
  ok: boolean = false;
  protocol: number = 1;
  userId: string = '';
  serverRev: number = 0;
  serverTimeMs: number = 0;
}

export class CloudSseNotificationItem {
  seq: number = 0;
  id: string = '';
  kind: string = '';
  title: string = '';
  body: string = '';
  createdAt: number = 0;
  sourceDeviceId: string = '';
}

export class CloudSyncEventPayload {
  serverRev: number = 0;
  updatedBy: string = '';
  kinds: string[] = [];
  serverTimeMs: number = 0;
  displayName: string = '';
  subtitle: string = '';
  hasAvatar: boolean = false;
  avatarUpdatedAt: number = 0;
  deviceId: string = '';
  reason: string = '';
  notifications: CloudSseNotificationItem[] = [];
}

export class CloudSyncEventStreamHandle {
  private closed: boolean = false;
  private onCloseAction: () => void;

  constructor(onCloseAction: () => void) {
    this.onCloseAction = onCloseAction;
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.onCloseAction();
  }
}

export class CloudSyncManualTodoPayload {
  title: string = '';
  dueAtMs: number | null = null;
  remindAtMs: number | null = null;
  priority: string = 'normal';
  tags: string[] = [];
  note: string = '';
}

export class CloudSyncLocalFlagPayload {
  enabled: boolean = false;
}

export class CloudSyncPeriodSlotPayload {
  period: number = 1;
  startTime: string = '08:00';
  endTime: string = '08:45';
}

export class CloudSyncScheduleItemPayload {
  id: string = '';
  name: string = '';
  teacher: string = '';
  location: string = '';
  weekday: number = 1;
  startPeriod: number = 1;
  endPeriod: number = 2;
  startWeek: number = 1;
  endWeek: number = 20;
  weekParity: number = 0;
  startTime: string = '08:00';
  endTime: string = '09:40';
  term: number = 0;
  customColor: string = '';
  credit: number = 0;
  note: string = '';
}

export class CloudSyncScheduleOverridePayload {
  id: string = '';
  type: number = 0;
  date: string = '';
  scheduleItemId: string = '';
  targetWeekday: number = 0;
  newStartPeriod: number = 0;
  newEndPeriod: number = 0;
  newLocation: string = '';
  newTeacher: string = '';
  note: string = '';
}

export class CloudSyncNamedTimetablePayload {
  id: string = '';
  name: string = '';
  term: number = 0;
  termStartDate: string = '';
  totalWeeks: number = 20;
  items: Object[] = [];
  overrides: Object[] = [];
}

export class CloudSyncSchedulePayload {
  termStartDate: string = '';
  periods: CloudSyncPeriodSlotPayload[] = [];
  periodSchedules: Object[] = [];
  totalWeeks: number | null = null;
  activeTimetableId: string | null = null;
  items: Object[] | null = null;
  overrides: Object[] | null = null;
  timetables: Object[] | null = null;
}

export class CloudSyncAppConfigPayload {
  campusProfile: string = 'general';
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL;
  universityId: number = 0;
  term: number = 0;
  termStartDate: string = '';
  schoolOaUrl: string = '';
  jwLoginUrl: string = '';
  enableChaoxing: boolean = true;
  enablePigai: boolean = true;
  enableJwAcademic: boolean = true;
  enableUtilityModule: boolean = false;
  enableZcstCampusServices: boolean = false;
  themeModeIndex: number = 2;
  wallpaperOpacityPercent: number = 40;
  listGroupModeIndex: number = 0;
  listSortModeIndex: number = 0;
  autoRefreshMinutes: number = 30;
  classReminderMinutes: number = 15;
  notifyOnNewHomework: boolean = true;
  notifyDueSoon: boolean = true;
  dueSoonMinutes: number = 60;
  notifyOverdueDaily: boolean = true;
  overdueDailyTime: string = '08:00';
  electricityAccount: string = '';
  electricityLowThreshold: number = 20;
  updateSource: string = 'auto';
}

export class CloudSyncOverviewCardsPayload {
  cards: Object[] = [];
  widgetMiniCards: string[] | null = null;
  appConfig: Record<string, Object | null> | null = null;
}

export class CloudSyncScope {
  manualTodos: boolean = true;
  periodSchedules: boolean = true;
  appConfig: boolean = true;
}

export class CloudSyncPendingEntry {
  kind: string = '';
  id: string = '';
  baseRev: number = 0;
  updatedAtMs: number = 0;
  deleted: boolean = false;
  manualTodo: CloudSyncManualTodoPayload | null = null;
  flagEnabled: boolean | null = null;
  schedule: CloudSyncSchedulePayload | null = null;
  overviewCards: CloudSyncOverviewCardsPayload | null = null;
}

export class CloudSyncLocalState {
  schemaVersion: number = 1;
  cursorRev: number = 0;
  lastSyncedAtMs: number = 0;
  initialSeeded: boolean = false;
  recordRevs: Record<string, number> = {};
  pending: Record<string, CloudSyncPendingEntry> = {};

  static from(raw: CloudSyncLocalState): CloudSyncLocalState {
    const state = new CloudSyncLocalState();
    state.schemaVersion = raw.schemaVersion ?? 1;
    state.cursorRev = typeof raw.cursorRev === 'number' && raw.cursorRev >= 0 ? Math.floor(raw.cursorRev) : 0;
    state.lastSyncedAtMs = typeof raw.lastSyncedAtMs === 'number' ? Math.floor(raw.lastSyncedAtMs) : 0;
    state.initialSeeded = raw.initialSeeded === true;
    state.recordRevs = raw.recordRevs ? copyNumberRecord(raw.recordRevs) : {};
    state.pending = raw.pending ? copyPendingRecord(raw.pending) : {};
    return state;
  }
}

export class CloudSyncWireChange {
  kind: string = '';
  id: string = '';
  baseRev: number = 0;
  updatedAtMs: number = 0;
  deleted: boolean = false;
  payload: Object | null = null;
}

export class CloudSyncRequestBody {
  protocol: number = CLOUD_SYNC_PROTOCOL_VERSION;
  cursorRev: number = 0;
  changes: CloudSyncWireChange[] = [];
}

export class CloudSyncAck {
  kind: string = '';
  id: string = '';
  rev: number = 0;
  accepted: boolean = false;
}

export class CloudSyncRemoteChange {
  kind: string = '';
  id: string = '';
  rev: number = 0;
  updatedAtMs: number = 0;
  updatedBy: string = '';
  deleted: boolean = false;
  payload: Record<string, Object | null> | null = null;
}

export class CloudSyncResponseBody {
  protocol: number = 1;
  serverRev: number = 0;
  serverTimeMs: number = 0;
  changes: CloudSyncRemoteChange[] = [];
  acks: CloudSyncAck[] = [];
}

export class CloudSyncOutcome {
  succeeded: boolean = false;
  manualTodosChanged: boolean = false;
  localStateChanged: boolean = false;
  scheduleChanged: boolean = false;
  pulledTermStartDate: string | null = null;
  pulledPeriods: PeriodSlot[] | null = null;
  pulledPeriodSchedules: PeriodScheduleProfile[] | null = null;
  remoteIncludedScheduleCourses: boolean = false;
  pulledScheduleItems: ScheduleItem[] | null = null;
  pulledScheduleOverrides: ScheduleOverride[] | null = null;
  pulledTotalWeeks: number | null = null;
  pulledActiveTimetableId: string | null = null;
  pulledTimetables: NamedTimetable[] | null = null;
  appConfigChanged: boolean = false;
  pulledAppConfig: Record<string, Object | null> | null = null;
  pushedCount: number = 0;
  pulledCount: number = 0;
  serverRev: number = 0;
  message: string = '';
}

function copyNumberRecord(src: Record<string, number>): Record<string, number> {
  const out: Record<string, number> = {};
  const keys = Object.keys(src);
  for (const key of keys) {
    const val = src[key];
    if (typeof val === 'number' && Number.isFinite(val)) {
      out[key] = Math.floor(val);
    }
  }
  return out;
}

function copyPendingRecord(src: Record<string, CloudSyncPendingEntry>): Record<string, CloudSyncPendingEntry> {
  const out: Record<string, CloudSyncPendingEntry> = {};
  const keys = Object.keys(src);
  for (const key of keys) {
    const raw = src[key];
    if (!raw || typeof raw !== 'object') {
      continue;
    }
    const entry = new CloudSyncPendingEntry();
    entry.kind = raw.kind ?? '';
    entry.id = raw.id ?? '';
    entry.baseRev = typeof raw.baseRev === 'number' ? Math.floor(raw.baseRev) : 0;
    entry.updatedAtMs = typeof raw.updatedAtMs === 'number' ? Math.floor(raw.updatedAtMs) : 0;
    entry.deleted = raw.deleted === true;
    if (raw.manualTodo && typeof raw.manualTodo === 'object') {
      const p = new CloudSyncManualTodoPayload();
      p.title = raw.manualTodo.title ?? '';
      p.dueAtMs = typeof raw.manualTodo.dueAtMs === 'number' ? Math.floor(raw.manualTodo.dueAtMs) : null;
      p.remindAtMs = typeof raw.manualTodo.remindAtMs === 'number' ? Math.floor(raw.manualTodo.remindAtMs) : null;
      p.priority = raw.manualTodo.priority ?? 'normal';
      p.tags = Array.isArray(raw.manualTodo.tags) ? normalizeTags(raw.manualTodo.tags) : [];
      p.note = raw.manualTodo.note ?? '';
      entry.manualTodo = p;
    }
    entry.flagEnabled = typeof raw.flagEnabled === 'boolean' ? raw.flagEnabled : null;
    if (raw.schedule && typeof raw.schedule === 'object') {
      const sp = new CloudSyncSchedulePayload();
      sp.termStartDate = typeof raw.schedule.termStartDate === 'string' ? raw.schedule.termStartDate : '';
      sp.periods = [];
      if (Array.isArray(raw.schedule.periods)) {
        for (const s of raw.schedule.periods) {
          if (!s || typeof s !== 'object') continue;
          const slot = new CloudSyncPeriodSlotPayload();
          slot.period = typeof s.period === 'number' ? Math.floor(s.period) : sp.periods.length + 1;
          slot.startTime = typeof s.startTime === 'string' ? s.startTime : '08:00';
          slot.endTime = typeof s.endTime === 'string' ? s.endTime : '08:45';
          sp.periods.push(slot);
        }
      }
      sp.periodSchedules = Array.isArray(raw.schedule.periodSchedules) ? raw.schedule.periodSchedules : [];
      sp.totalWeeks = typeof raw.schedule.totalWeeks === 'number' && Number.isFinite(raw.schedule.totalWeeks)
        ? Math.floor(raw.schedule.totalWeeks) : null;
      sp.activeTimetableId = typeof raw.schedule.activeTimetableId === 'string'
        ? raw.schedule.activeTimetableId : null;
      sp.items = Array.isArray(raw.schedule.items) ? raw.schedule.items.slice(0, 400) : null;
      sp.overrides = Array.isArray(raw.schedule.overrides) ? raw.schedule.overrides.slice(0, 200) : null;
      sp.timetables = Array.isArray(raw.schedule.timetables) ? raw.schedule.timetables.slice(0, 12) : null;
      entry.schedule = sp;
    }
    if (raw.overviewCards && typeof raw.overviewCards === 'object') {
      const ov = new CloudSyncOverviewCardsPayload();
      ov.cards = Array.isArray(raw.overviewCards.cards) ? raw.overviewCards.cards : [];
      if (Array.isArray(raw.overviewCards.widgetMiniCards)) {
        const mini: string[] = [];
        for (const w of raw.overviewCards.widgetMiniCards) {
          if (typeof w === 'string') {
            mini.push(w);
          }
        }
        ov.widgetMiniCards = mini;
      }
      if (raw.overviewCards.appConfig !== null && raw.overviewCards.appConfig !== undefined &&
        typeof raw.overviewCards.appConfig === 'object' && !Array.isArray(raw.overviewCards.appConfig)) {
        ov.appConfig = copyObjectRecord(raw.overviewCards.appConfig as Record<string, Object | null>);
      }
      entry.overviewCards = ov;
    }
    if (entry.kind.length > 0 && entry.id.length > 0) {
      out[key] = entry;
    }
  }
  return out;
}

function copyObjectRecord(src: Record<string, Object | null>): Record<string, Object | null> {
  const out: Record<string, Object | null> = {};
  for (const k of Object.keys(src)) {
    out[k] = src[k];
  }
  return out;
}

export function normalizeCloudSyncUrl(value: string): string {
  const normalized = value.trim().replace(/\/+$/, '');
  if (normalized.length === 0 || normalized.length > 500 || /[\s?#@]/.test(normalized)) {
    throw new Error('云同步服务地址无效');
  }
  const secure = /^https:\/\/(?:[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*|\[[0-9A-Fa-f:]+\])(?::\d{1,5})?(?:\/[A-Za-z0-9._~!$&'()*+,;=:/%-]*)?$/.test(normalized);
  const local = /^http:\/\/(?:localhost|127\.0\.0\.1)(?::\d{1,5})?(?:\/[A-Za-z0-9._~!$&'()*+,;=:/%-]*)?$/.test(normalized);
  if (!secure && !local) {
    throw new Error('云同步服务地址必须使用 https://（本机调试可用 http://127.0.0.1）');
  }
  return normalized;
}

export function buildCloudSyncPairingUri(serverUrl: string, token: string): string {
  const normalized = normalizeCloudSyncUrl(serverUrl);
  const cleanToken = token.trim();
  if (cleanToken.length < 32) {
    throw new Error('同步 Token 至少需要 32 个字符');
  }
  return `${PAIRING_PREFIX}url=${encodeURIComponent(normalized)}&token=${encodeURIComponent(cleanToken)}`;
}

export function parseCloudSyncPairingUri(raw: string): CloudSyncPairing | null {
  const text = raw.trim();
  if (!text.toLowerCase().startsWith(PAIRING_PREFIX)) {
    return null;
  }
  const query = text.substring(PAIRING_PREFIX.length);
  let url = '';
  let token = '';
  for (const part of query.split('&')) {
    const idx = part.indexOf('=');
    if (idx <= 0) {
      continue;
    }
    const key = part.substring(0, idx).trim().toLowerCase();
    const val = decodeURIComponent(part.substring(idx + 1));
    if (key === 'url') {
      url = val;
    } else if (key === 'token') {
      token = val.trim();
    }
  }
  if (url.length === 0 || token.length < 32) {
    return null;
  }
  try {
    const result = new CloudSyncPairing();
    result.url = normalizeCloudSyncUrl(url);
    result.token = token;
    return result;
  } catch (_) {
    return null;
  }
}

export function cloudSyncRecordKey(kind: string, id: string): string {
  return `${kind}|${id}`;
}

export function cloudSyncFlagId(bucket: string, targetId: string): string {
  return `${bucket}:${targetId}`;
}

export function priorityToWire(priority: TodoPriority): string {
  switch (priority) {
    case TodoPriority.Low:
      return 'low';
    case TodoPriority.High:
      return 'high';
    case TodoPriority.Urgent:
      return 'urgent';
    default:
      return 'normal';
  }
}

export function priorityFromWire(value: string): TodoPriority {
  const lowered = value.trim().toLowerCase();
  if (lowered === 'low') {
    return TodoPriority.Low;
  }
  if (lowered === 'high') {
    return TodoPriority.High;
  }
  if (lowered === 'urgent') {
    return TodoPriority.Urgent;
  }
  return TodoPriority.Normal;
}

export function todoToSyncPayload(item: TodoItem): CloudSyncManualTodoPayload {
  const payload = new CloudSyncManualTodoPayload();
  payload.title = item.title.trim();
  payload.dueAtMs = item.dueAt;
  payload.remindAtMs = item.remindAt;
  payload.priority = priorityToWire(item.priority);
  payload.tags = normalizeTags(item.tags);
  payload.note = item.note.trim();
  return payload;
}

export function recordManualUpsert(state: CloudSyncLocalState, item: TodoItem, nowMs: number = Date.now()): void {
  if (item.kind !== TodoKind.Custom || item.id.trim().length === 0) {
    return;
  }
  const key = cloudSyncRecordKey(KIND_MANUAL_TODO, item.id);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_MANUAL_TODO;
  entry.id = item.id;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = Math.floor(nowMs);
  entry.deleted = false;
  entry.manualTodo = todoToSyncPayload(item);
  state.pending[key] = entry;
}

export function recordManualDelete(state: CloudSyncLocalState, id: string, nowMs: number = Date.now()): void {
  if (id.trim().length === 0) {
    return;
  }
  const ts = Math.floor(nowMs);
  const key = cloudSyncRecordKey(KIND_MANUAL_TODO, id);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_MANUAL_TODO;
  entry.id = id;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = ts;
  entry.deleted = true;
  state.pending[key] = entry;

  for (const bucket of ['done', 'star', 'myday']) {
    const fid = cloudSyncFlagId(bucket, id);
    const fkey = cloudSyncRecordKey(KIND_LOCAL_FLAG, fid);
    if (state.recordRevs[fkey] !== undefined || state.pending[fkey] !== undefined) {
      const fEntry = new CloudSyncPendingEntry();
      fEntry.kind = KIND_LOCAL_FLAG;
      fEntry.id = fid;
      fEntry.baseRev = state.recordRevs[fkey] ?? 0;
      fEntry.updatedAtMs = ts;
      fEntry.deleted = false;
      fEntry.flagEnabled = false;
      state.pending[fkey] = fEntry;
    }
  }
}

export function recordLocalFlag(state: CloudSyncLocalState, bucket: string, targetId: string,
  enabled: boolean, nowMs: number = Date.now()): void {
  if (targetId.trim().length === 0) {
    return;
  }
  const fid = cloudSyncFlagId(bucket, targetId);
  const key = cloudSyncRecordKey(KIND_LOCAL_FLAG, fid);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_LOCAL_FLAG;
  entry.id = fid;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = Math.floor(nowMs);
  entry.deleted = false;
  entry.flagEnabled = enabled;
  state.pending[key] = entry;
}

function serializeScheduleItemPayload(item: ScheduleItem): CloudSyncScheduleItemPayload {
  const dto = new CloudSyncScheduleItemPayload();
  dto.id = item.id ?? '';
  dto.name = item.name ?? '';
  dto.teacher = item.teacher ?? '';
  dto.location = item.location ?? '';
  dto.weekday = typeof item.weekday === 'number' && Number.isFinite(item.weekday) ? Math.floor(item.weekday) : 1;
  dto.startPeriod = typeof item.startPeriod === 'number' && Number.isFinite(item.startPeriod)
    ? Math.floor(item.startPeriod) : 1;
  dto.endPeriod = typeof item.endPeriod === 'number' && Number.isFinite(item.endPeriod)
    ? Math.floor(item.endPeriod) : 2;
  dto.startWeek = typeof item.startWeek === 'number' && Number.isFinite(item.startWeek)
    ? Math.floor(item.startWeek) : 1;
  dto.endWeek = typeof item.endWeek === 'number' && Number.isFinite(item.endWeek)
    ? Math.floor(item.endWeek) : 20;
  dto.weekParity = typeof item.weekParity === 'number' && Number.isFinite(item.weekParity)
    ? Math.floor(item.weekParity) : 0;
  dto.startTime = item.startTime ?? '08:00';
  dto.endTime = item.endTime ?? '09:40';
  dto.term = typeof item.term === 'number' && Number.isFinite(item.term) ? Math.floor(item.term) : 0;
  dto.customColor = typeof item.customColor === 'string' ? item.customColor : '';
  dto.credit = typeof item.credit === 'number' && Number.isFinite(item.credit) ? item.credit : 0;
  dto.note = typeof item.note === 'string' ? item.note : '';
  return dto;
}

function serializeScheduleOverridePayload(ov: ScheduleOverride): CloudSyncScheduleOverridePayload {
  const dto = new CloudSyncScheduleOverridePayload();
  dto.id = ov.id ?? '';
  dto.type = typeof ov.type === 'number' && Number.isFinite(ov.type) ? Math.floor(ov.type) : 0;
  dto.date = ov.date ?? '';
  dto.scheduleItemId = ov.scheduleItemId ?? '';
  dto.targetWeekday = typeof ov.targetWeekday === 'number' && Number.isFinite(ov.targetWeekday)
    ? Math.floor(ov.targetWeekday) : 0;
  dto.newStartPeriod = typeof ov.newStartPeriod === 'number' && Number.isFinite(ov.newStartPeriod)
    ? Math.floor(ov.newStartPeriod) : 0;
  dto.newEndPeriod = typeof ov.newEndPeriod === 'number' && Number.isFinite(ov.newEndPeriod)
    ? Math.floor(ov.newEndPeriod) : 0;
  dto.newLocation = ov.newLocation ?? '';
  dto.newTeacher = ov.newTeacher ?? '';
  dto.note = ov.note ?? '';
  return dto;
}

function serializeNamedTimetablePayload(tt: NamedTimetable): CloudSyncNamedTimetablePayload {
  const dto = new CloudSyncNamedTimetablePayload();
  dto.id = tt.id ?? '';
  dto.name = tt.name ?? '';
  dto.term = typeof tt.term === 'number' && Number.isFinite(tt.term) ? Math.floor(tt.term) : 0;
  dto.termStartDate = tt.termStartDate ?? '';
  dto.totalWeeks = typeof tt.totalWeeks === 'number' && Number.isFinite(tt.totalWeeks) && tt.totalWeeks > 0
    ? Math.floor(tt.totalWeeks) : 20;
  dto.items = Array.isArray(tt.items)
    ? tt.items.slice(0, 400).map((item: ScheduleItem): Object => serializeScheduleItemPayload(item))
    : [];
  dto.overrides = Array.isArray(tt.overrides)
    ? tt.overrides.slice(0, 200).map((ov: ScheduleOverride): Object => serializeScheduleOverridePayload(ov))
    : [];
  return dto;
}

export function scheduleToSyncPayload(
  termStartDate: string,
  periods: PeriodSlot[],
  scheduleFile?: ScheduleFile
): CloudSyncSchedulePayload {
  const payload = new CloudSyncSchedulePayload();
  payload.termStartDate = termStartDate.trim();
  payload.periods = periods.map((slot: PeriodSlot): CloudSyncPeriodSlotPayload => {
    const dto = new CloudSyncPeriodSlotPayload();
    dto.period = slot.period;
    dto.startTime = slot.startTime;
    dto.endTime = slot.endTime;
    return dto;
  });
  // 留空 periodSchedules：让桌面/Android 端把默认节次合并进 periodSchedules[0] 并保留额外错峰方案；若本机已配置条件则透传
  payload.periodSchedules = [];
  if (scheduleFile !== undefined) {
    if (Array.isArray(scheduleFile.periodSchedules) && scheduleFile.periodSchedules.length > 0) {
      payload.periodSchedules = scheduleFile.periodSchedules.slice(0, 12).map((ps: PeriodScheduleProfile): Object => {
        const dto = new PeriodScheduleProfile();
        dto.id = ps.id;
        dto.name = ps.name;
        dto.activeWeeks = ps.activeWeeks;
        dto.activeWeekdays = ps.activeWeekdays;
        dto.locationKeywords = ps.locationKeywords;
        dto.periods = ps.periods.map((slot: PeriodSlot): PeriodSlot => PeriodSlot.from(slot));
        return dto;
      });
    }
    payload.activeTimetableId = typeof scheduleFile.activeTimetableId === 'string'
      ? scheduleFile.activeTimetableId : '';
    const activeTt = Array.isArray(scheduleFile.timetables)
      ? scheduleFile.timetables.find((t: NamedTimetable) => t.id === scheduleFile.activeTimetableId)
      : undefined;
    payload.totalWeeks = activeTt && activeTt.totalWeeks > 0 ? Math.floor(activeTt.totalWeeks) : 20;
    payload.items = Array.isArray(scheduleFile.items)
      ? scheduleFile.items.slice(0, 400).map((item: ScheduleItem): Object => serializeScheduleItemPayload(item))
      : [];
    payload.overrides = Array.isArray(scheduleFile.overrides)
      ? scheduleFile.overrides.slice(0, 200).map((ov: ScheduleOverride): Object => serializeScheduleOverridePayload(ov))
      : [];
    payload.timetables = Array.isArray(scheduleFile.timetables)
      ? scheduleFile.timetables.slice(0, 12).map((tt: NamedTimetable): Object => serializeNamedTimetablePayload(tt))
      : [];
  }
  return payload;
}

export function recordScheduleUpsert(
  state: CloudSyncLocalState,
  termStartDate: string,
  periods: PeriodSlot[],
  scheduleOrNow?: ScheduleFile | number,
  nowMs: number = Date.now()
): void {
  let scheduleFile: ScheduleFile | undefined = undefined;
  let ts = nowMs;
  if (typeof scheduleOrNow === 'number') {
    ts = scheduleOrNow;
  } else if (scheduleOrNow !== undefined) {
    scheduleFile = scheduleOrNow;
  }
  const key = cloudSyncRecordKey(KIND_SCHEDULE, SCHEDULE_RECORD_ID);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_SCHEDULE;
  entry.id = SCHEDULE_RECORD_ID;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = Math.floor(ts);
  entry.deleted = false;
  entry.schedule = scheduleToSyncPayload(termStartDate, periods, scheduleFile);
  state.pending[key] = entry;
}

export function buildAppConfigSnapshot(settings: AppSettings): CloudSyncAppConfigPayload {
  const cfg = new CloudSyncAppConfigPayload();
  cfg.campusProfile = settings.campusProfile === 'zcst' ? 'zcst' : 'general';
  cfg.yktBaseUrl = normalizeYktBaseUrl(settings.yktBaseUrl);
  cfg.universityId = typeof settings.universityId === 'number' && Number.isFinite(settings.universityId) && settings.universityId >= 0
    ? Math.floor(settings.universityId) : 0;
  cfg.term = typeof settings.term === 'number' && Number.isFinite(settings.term) && settings.term >= 0
    ? Math.floor(settings.term) : 0;
  cfg.termStartDate = typeof settings.termStartDate === 'string' ? settings.termStartDate.trim() : '';
  cfg.schoolOaUrl = typeof settings.schoolOaUrl === 'string' ? settings.schoolOaUrl.trim() : '';
  cfg.jwLoginUrl = typeof settings.jwUrl === 'string' ? settings.jwUrl.trim() : '';
  cfg.enableChaoxing = settings.enableChaoxing;
  cfg.enablePigai = settings.enablePigai;
  cfg.enableJwAcademic = settings.enableJwAcademic;
  cfg.enableUtilityModule = settings.enableUtilityModule;
  cfg.enableZcstCampusServices = settings.enableZcstCampusServices;
  cfg.themeModeIndex = typeof settings.themeModeIndex === 'number' && Number.isFinite(settings.themeModeIndex)
    ? Math.max(0, Math.min(2, Math.floor(settings.themeModeIndex))) : 2;
  cfg.wallpaperOpacityPercent = typeof settings.wallpaperTransparency === 'number' && Number.isFinite(settings.wallpaperTransparency)
    ? Math.max(0, Math.min(100, Math.round(settings.wallpaperTransparency))) : 40;
  cfg.listGroupModeIndex = typeof settings.listGroupModeIndex === 'number' && Number.isFinite(settings.listGroupModeIndex)
    ? Math.max(0, Math.floor(settings.listGroupModeIndex)) : 0;
  cfg.listSortModeIndex = typeof settings.listSortModeIndex === 'number' && Number.isFinite(settings.listSortModeIndex)
    ? Math.max(0, Math.floor(settings.listSortModeIndex)) : 0;
  cfg.autoRefreshMinutes = typeof settings.autoRefreshMinutes === 'number' && Number.isFinite(settings.autoRefreshMinutes)
    ? Math.max(0, Math.round(settings.autoRefreshMinutes)) : 30;
  cfg.classReminderMinutes = typeof settings.classReminderMinutes === 'number' && Number.isFinite(settings.classReminderMinutes)
    ? Math.max(0, Math.min(120, Math.round(settings.classReminderMinutes))) : 15;
  cfg.notifyOnNewHomework = settings.notifyOnNewHomework;
  cfg.notifyDueSoon = settings.notifyDueSoon;
  cfg.dueSoonMinutes = typeof settings.dueSoonMinutes === 'number' && Number.isFinite(settings.dueSoonMinutes)
    ? Math.max(5, Math.min(1440, Math.round(settings.dueSoonMinutes))) : 60;
  cfg.notifyOverdueDaily = settings.notifyOverdue;
  cfg.overdueDailyTime = typeof settings.overdueDigestTime === 'string' ? settings.overdueDigestTime.trim() : '08:00';
  cfg.electricityAccount = typeof settings.electricityAccount === 'string' ? settings.electricityAccount.trim() : '';
  cfg.electricityLowThreshold = typeof settings.electricityLowBalanceThreshold === 'number' &&
    Number.isFinite(settings.electricityLowBalanceThreshold)
    ? Math.max(0, Math.min(100000, settings.electricityLowBalanceThreshold)) : 20;
  cfg.updateSource = normalizeUpdateSource(settings.updateSource);
  return cfg;
}

function appConfigSnapshotToRecord(cfg: CloudSyncAppConfigPayload): Record<string, Object | null> {
  const out: Record<string, Object | null> = {};
  out['campusProfile'] = cfg.campusProfile;
  out['yktBaseUrl'] = cfg.yktBaseUrl;
  out['universityId'] = cfg.universityId;
  out['term'] = cfg.term;
  out['termStartDate'] = cfg.termStartDate;
  out['schoolOaUrl'] = cfg.schoolOaUrl;
  out['jwLoginUrl'] = cfg.jwLoginUrl;
  out['enableChaoxing'] = cfg.enableChaoxing;
  out['enablePigai'] = cfg.enablePigai;
  out['enableJwAcademic'] = cfg.enableJwAcademic;
  out['enableUtilityModule'] = cfg.enableUtilityModule;
  out['enableZcstCampusServices'] = cfg.enableZcstCampusServices;
  out['themeModeIndex'] = cfg.themeModeIndex;
  out['wallpaperOpacityPercent'] = cfg.wallpaperOpacityPercent;
  out['listGroupModeIndex'] = cfg.listGroupModeIndex;
  out['listSortModeIndex'] = cfg.listSortModeIndex;
  out['autoRefreshMinutes'] = cfg.autoRefreshMinutes;
  out['classReminderMinutes'] = cfg.classReminderMinutes;
  out['notifyOnNewHomework'] = cfg.notifyOnNewHomework;
  out['notifyDueSoon'] = cfg.notifyDueSoon;
  out['dueSoonMinutes'] = cfg.dueSoonMinutes;
  out['notifyOverdueDaily'] = cfg.notifyOverdueDaily;
  out['overdueDailyTime'] = cfg.overdueDailyTime;
  out['electricityAccount'] = cfg.electricityAccount;
  out['electricityLowThreshold'] = cfg.electricityLowThreshold;
  out['updateSource'] = cfg.updateSource;
  return out;
}

export function applyAppConfigSnapshot(target: AppSettings, cfg: Record<string, Object | null>): boolean {
  let changed = false;

  const rawProfile = cfg['campusProfile'];
  if (typeof rawProfile === 'string') {
    const p = rawProfile.trim().toLowerCase();
    if ((p === 'general' || p === 'zcst') && target.campusProfile !== p) {
      target.campusProfile = p;
      changed = true;
    }
  }

  const rawYkt = cfg['yktBaseUrl'];
  if (typeof rawYkt === 'string' && isValidYktBaseUrl(rawYkt)) {
    const normalizedYkt = normalizeYktBaseUrl(rawYkt);
    if (target.yktBaseUrl !== normalizedYkt) {
      target.yktBaseUrl = normalizedYkt;
      changed = true;
    }
  }

  const rawUni = cfg['universityId'];
  if (typeof rawUni === 'number' && Number.isFinite(rawUni) && rawUni >= 0) {
    const nextUni = Math.floor(rawUni);
    if (target.universityId !== nextUni) {
      target.universityId = nextUni;
      changed = true;
    }
  }

  const rawTerm = cfg['term'];
  if (typeof rawTerm === 'number' && Number.isFinite(rawTerm) && rawTerm >= 0) {
    const nextTerm = Math.floor(rawTerm);
    if (target.term !== nextTerm) {
      target.term = nextTerm;
      changed = true;
    }
  }

  const rawStartDate = cfg['termStartDate'];
  if (typeof rawStartDate === 'string') {
    const trimmedDate = rawStartDate.trim();
    if ((trimmedDate.length === 0 || /^\d{4}-\d{2}-\d{2}$/.test(trimmedDate)) && target.termStartDate !== trimmedDate) {
      target.termStartDate = trimmedDate;
      changed = true;
    }
  }

  const rawOa = cfg['schoolOaUrl'];
  if (typeof rawOa === 'string') {
    const trimmedOa = rawOa.trim();
    if ((trimmedOa.length === 0 || isValidJwUrl(trimmedOa)) && target.schoolOaUrl !== trimmedOa) {
      target.schoolOaUrl = trimmedOa;
      changed = true;
    }
  }

  const rawJw = cfg['jwLoginUrl'];
  if (typeof rawJw === 'string') {
    const trimmedJw = rawJw.trim();
    if ((trimmedJw.length === 0 || isValidJwUrl(trimmedJw)) && target.jwUrl !== trimmedJw) {
      target.jwUrl = trimmedJw;
      changed = true;
    }
  }

  if (typeof cfg['enableChaoxing'] === 'boolean' && target.enableChaoxing !== (cfg['enableChaoxing'] as boolean)) {
    target.enableChaoxing = cfg['enableChaoxing'] as boolean;
    changed = true;
  }
  if (typeof cfg['enablePigai'] === 'boolean' && target.enablePigai !== (cfg['enablePigai'] as boolean)) {
    target.enablePigai = cfg['enablePigai'] as boolean;
    changed = true;
  }
  if (typeof cfg['enableJwAcademic'] === 'boolean' && target.enableJwAcademic !== (cfg['enableJwAcademic'] as boolean)) {
    target.enableJwAcademic = cfg['enableJwAcademic'] as boolean;
    changed = true;
  }
  if (typeof cfg['enableUtilityModule'] === 'boolean' && target.enableUtilityModule !== (cfg['enableUtilityModule'] as boolean)) {
    target.enableUtilityModule = cfg['enableUtilityModule'] as boolean;
    changed = true;
  }
  if (typeof cfg['enableZcstCampusServices'] === 'boolean' &&
    target.enableZcstCampusServices !== (cfg['enableZcstCampusServices'] as boolean)) {
    target.enableZcstCampusServices = cfg['enableZcstCampusServices'] as boolean;
    changed = true;
  }

  const rawTheme = cfg['themeModeIndex'];
  if (typeof rawTheme === 'number' && Number.isFinite(rawTheme)) {
    const nextTheme = Math.max(0, Math.min(2, Math.floor(rawTheme)));
    if (target.themeModeIndex !== nextTheme) {
      target.themeModeIndex = nextTheme;
      changed = true;
    }
  }

  const rawOpacity = cfg['wallpaperOpacityPercent'];
  if (typeof rawOpacity === 'number' && Number.isFinite(rawOpacity)) {
    const nextOpacity = Math.max(0, Math.min(100, Math.round(rawOpacity)));
    if (target.wallpaperTransparency !== nextOpacity) {
      target.wallpaperTransparency = nextOpacity;
      changed = true;
    }
  }

  const rawGroup = cfg['listGroupModeIndex'];
  if (typeof rawGroup === 'number' && Number.isFinite(rawGroup) && rawGroup >= 0) {
    const nextGroup = Math.floor(rawGroup);
    if (target.listGroupModeIndex !== nextGroup) {
      target.listGroupModeIndex = nextGroup;
      changed = true;
    }
  }

  const rawSort = cfg['listSortModeIndex'];
  if (typeof rawSort === 'number' && Number.isFinite(rawSort) && rawSort >= 0) {
    const nextSort = Math.floor(rawSort);
    if (target.listSortModeIndex !== nextSort) {
      target.listSortModeIndex = nextSort;
      changed = true;
    }
  }

  const rawRefresh = cfg['autoRefreshMinutes'];
  if (typeof rawRefresh === 'number' && Number.isFinite(rawRefresh) && rawRefresh >= 0) {
    const nextRefresh = Math.round(rawRefresh);
    if (target.autoRefreshMinutes !== nextRefresh) {
      target.autoRefreshMinutes = nextRefresh;
      changed = true;
    }
  }

  const rawClassRem = cfg['classReminderMinutes'];
  if (typeof rawClassRem === 'number' && Number.isFinite(rawClassRem) && rawClassRem >= 0) {
    const nextClassRem = Math.max(0, Math.min(120, Math.round(rawClassRem)));
    if (target.classReminderMinutes !== nextClassRem) {
      target.classReminderMinutes = nextClassRem;
      changed = true;
    }
  }

  if (typeof cfg['notifyOnNewHomework'] === 'boolean' &&
    target.notifyOnNewHomework !== (cfg['notifyOnNewHomework'] as boolean)) {
    target.notifyOnNewHomework = cfg['notifyOnNewHomework'] as boolean;
    changed = true;
  }
  if (typeof cfg['notifyDueSoon'] === 'boolean' &&
    target.notifyDueSoon !== (cfg['notifyDueSoon'] as boolean)) {
    target.notifyDueSoon = cfg['notifyDueSoon'] as boolean;
    changed = true;
  }

  const rawDueSoon = cfg['dueSoonMinutes'];
  if (typeof rawDueSoon === 'number' && Number.isFinite(rawDueSoon) && rawDueSoon >= 5) {
    const nextDueSoon = Math.max(5, Math.min(1440, Math.round(rawDueSoon)));
    if (target.dueSoonMinutes !== nextDueSoon) {
      target.dueSoonMinutes = nextDueSoon;
      changed = true;
    }
  }

  if (typeof cfg['notifyOverdueDaily'] === 'boolean' &&
    target.notifyOverdue !== (cfg['notifyOverdueDaily'] as boolean)) {
    target.notifyOverdue = cfg['notifyOverdueDaily'] as boolean;
    changed = true;
  }

  const rawDigest = cfg['overdueDailyTime'];
  if (typeof rawDigest === 'string') {
    const trimmedDigest = rawDigest.trim();
    if (/^\d{2}:\d{2}$/.test(trimmedDigest) && target.overdueDigestTime !== trimmedDigest) {
      target.overdueDigestTime = trimmedDigest;
      changed = true;
    }
  }

  const rawElecAcc = cfg['electricityAccount'];
  if (typeof rawElecAcc === 'string') {
    const trimmedElec = rawElecAcc.trim();
    if (target.electricityAccount !== trimmedElec) {
      target.electricityAccount = trimmedElec;
      changed = true;
    }
  }

  const rawElecThresh = cfg['electricityLowThreshold'];
  if (typeof rawElecThresh === 'number' && Number.isFinite(rawElecThresh) && rawElecThresh >= 0) {
    const nextThresh = Math.max(0, Math.min(100000, rawElecThresh));
    if (target.electricityLowBalanceThreshold !== nextThresh) {
      target.electricityLowBalanceThreshold = nextThresh;
      changed = true;
    }
  }

  const rawUpdateSource = cfg['updateSource'];
  if (typeof rawUpdateSource === 'string') {
    const nextUpdateSource = normalizeUpdateSource(rawUpdateSource);
    if (target.updateSource !== nextUpdateSource) {
      target.updateSource = nextUpdateSource;
      changed = true;
    }
  }

  // 刻意忽略 cloudPushEnabled：每台设备的云推送开关相互独立，绝不跨端覆盖本机设置
  return changed;
}

export function recordAppConfigUpsert(state: CloudSyncLocalState, settings: AppSettings,
  nowMs: number = Date.now()): void {
  const key = cloudSyncRecordKey(KIND_OVERVIEW_CARDS, OVERVIEW_CARDS_RECORD_ID);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_OVERVIEW_CARDS;
  entry.id = OVERVIEW_CARDS_RECORD_ID;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = Math.floor(nowMs);
  entry.deleted = false;
  const ov = new CloudSyncOverviewCardsPayload();
  ov.cards = [];
  ov.widgetMiniCards = null;
  ov.appConfig = appConfigSnapshotToRecord(buildAppConfigSnapshot(settings));
  entry.overviewCards = ov;
  state.pending[key] = entry;
}

function seedBucket(state: CloudSyncLocalState, bucket: string, ids: string[], nowMs: number): void {
  for (const targetId of ids) {
    if (targetId.trim().length === 0) {
      continue;
    }
    const fid = cloudSyncFlagId(bucket, targetId);
    const key = cloudSyncRecordKey(KIND_LOCAL_FLAG, fid);
    if (state.pending[key] !== undefined) {
      continue;
    }
    const entry = new CloudSyncPendingEntry();
    entry.kind = KIND_LOCAL_FLAG;
    entry.id = fid;
    entry.baseRev = 0;
    entry.updatedAtMs = nowMs;
    entry.deleted = false;
    entry.flagEnabled = true;
    state.pending[key] = entry;
  }
}

function isKindAllowed(kind: string, scope: CloudSyncScope): boolean {
  if (kind === KIND_MANUAL_TODO || kind === KIND_LOCAL_FLAG) {
    return scope.manualTodos;
  }
  if (kind === KIND_SCHEDULE) {
    return scope.periodSchedules;
  }
  if (kind === KIND_OVERVIEW_CARDS) {
    return scope.appConfig;
  }
  return false;
}

export function seedInitialPending(state: CloudSyncLocalState, manualTodos: TodoItem[],
  localState: LocalState, nowMs: number = Date.now(),
  termStartDate: string = '', periods: PeriodSlot[] = [], scope: CloudSyncScope = new CloudSyncScope(),
  scheduleFile?: ScheduleFile): void {
  const ts = Math.floor(nowMs);
  if (scope.manualTodos) {
    for (const item of manualTodos) {
      if (item.kind !== TodoKind.Custom || item.id.trim().length === 0) {
        continue;
      }
      const key = cloudSyncRecordKey(KIND_MANUAL_TODO, item.id);
      if (state.pending[key] !== undefined) {
        continue;
      }
      const entry = new CloudSyncPendingEntry();
      entry.kind = KIND_MANUAL_TODO;
      entry.id = item.id;
      entry.baseRev = 0;
      entry.updatedAtMs = ts;
      entry.deleted = false;
      entry.manualTodo = todoToSyncPayload(item);
      state.pending[key] = entry;
    }
    seedBucket(state, 'done', localState.done, ts);
    seedBucket(state, 'read', localState.readAnnouncements, ts);
    seedBucket(state, 'star', localState.starred, ts);
    seedBucket(state, 'myday', localState.inMyDay, ts);
  }

  if (scope.periodSchedules && (periods.length > 0 || termStartDate.trim().length > 0 ||
    (scheduleFile !== undefined && (scheduleFile.items.length > 0 || scheduleFile.overrides.length > 0 ||
      scheduleFile.timetables.length > 0)))) {
    const skey = cloudSyncRecordKey(KIND_SCHEDULE, SCHEDULE_RECORD_ID);
    if (state.pending[skey] === undefined) {
      const entry = new CloudSyncPendingEntry();
      entry.kind = KIND_SCHEDULE;
      entry.id = SCHEDULE_RECORD_ID;
      entry.baseRev = 0;
      entry.updatedAtMs = ts;
      entry.deleted = false;
      entry.schedule = scheduleToSyncPayload(termStartDate, periods, scheduleFile);
      state.pending[skey] = entry;
    }
  }
}

export function buildSyncRequest(state: CloudSyncLocalState,
  scope: CloudSyncScope = new CloudSyncScope()): [CloudSyncRequestBody, Record<string, number>] {
  const entries: CloudSyncPendingEntry[] = [];
  for (const key of Object.keys(state.pending)) {
    const entry = state.pending[key];
    if (isKindAllowed(entry.kind, scope)) {
      entries.push(entry);
    }
  }
  entries.sort((a: CloudSyncPendingEntry, b: CloudSyncPendingEntry) => a.updatedAtMs - b.updatedAtMs);
  const batch = entries.slice(0, 500);

  const req = new CloudSyncRequestBody();
  req.protocol = CLOUD_SYNC_PROTOCOL_VERSION;
  req.cursorRev = state.cursorRev;
  const sentTimestamps: Record<string, number> = {};

  for (const entry of batch) {
    const wire = new CloudSyncWireChange();
    wire.kind = entry.kind;
    wire.id = entry.id;
    wire.baseRev = entry.baseRev;
    wire.updatedAtMs = entry.updatedAtMs;
    wire.deleted = entry.deleted;
    if (!entry.deleted) {
      if (entry.kind === KIND_MANUAL_TODO && entry.manualTodo !== null) {
        wire.payload = entry.manualTodo;
      } else if (entry.kind === KIND_LOCAL_FLAG && entry.flagEnabled !== null) {
        const flagPayload = new CloudSyncLocalFlagPayload();
        flagPayload.enabled = entry.flagEnabled;
        wire.payload = flagPayload;
      } else if (entry.kind === KIND_SCHEDULE && entry.schedule !== null) {
        wire.payload = entry.schedule;
      } else if (entry.kind === KIND_OVERVIEW_CARDS && entry.overviewCards !== null) {
        wire.payload = entry.overviewCards;
      }
    }
    req.changes.push(wire);
    sentTimestamps[cloudSyncRecordKey(entry.kind, entry.id)] = entry.updatedAtMs;
  }

  return [req, sentTimestamps];
}

function readStringField(obj: Record<string, Object | null>, key: string): string {
  const val = obj[key];
  return typeof val === 'string' ? val : '';
}

function readNullableNumberField(obj: Record<string, Object | null>, key: string): number | null {
  const val = obj[key];
  return typeof val === 'number' && Number.isFinite(val) ? Math.floor(val) : null;
}

function readStringArrayField(obj: Record<string, Object | null>, key: string): string[] {
  const val = obj[key];
  if (!Array.isArray(val)) {
    return [];
  }
  const out: string[] = [];
  for (const entry of val as Object[]) {
    if (typeof entry === 'string') {
      out.push(entry);
    }
  }
  return normalizeTags(out);
}

function arraysEqual(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

function applyRemoteManualTodo(manualTodos: TodoItem[], remote: CloudSyncRemoteChange): boolean {
  const idx = manualTodos.findIndex((item: TodoItem) => item.id === remote.id);
  if (remote.deleted) {
    if (idx >= 0) {
      manualTodos.splice(idx, 1);
      return true;
    }
    return false;
  }
  if (!remote.payload) {
    return false;
  }
  const title = readStringField(remote.payload, 'title').trim();
  if (title.length === 0) {
    return false;
  }
  const dueAt = readNullableNumberField(remote.payload, 'dueAtMs');
  const remindAt = readNullableNumberField(remote.payload, 'remindAtMs');
  const priority = priorityFromWire(readStringField(remote.payload, 'priority'));
  const tags = readStringArrayField(remote.payload, 'tags');
  const note = readStringField(remote.payload, 'note').trim();

  if (idx >= 0) {
    const cur = manualTodos[idx];
    const same = cur.title === title && cur.dueAt === dueAt && cur.remindAt === remindAt &&
      cur.priority === priority && cur.note === note && arraysEqual(cur.tags, tags);
    if (same) {
      return false;
    }
    const updated = TodoItem.from(cur);
    updated.title = title;
    updated.dueAt = dueAt;
    updated.remindAt = remindAt;
    updated.priority = priority;
    updated.tags = tags;
    updated.note = note;
    manualTodos[idx] = updated;
    return true;
  }

  if (!remote.id.startsWith('man-')) {
    return false;
  }
  const created = new TodoItem();
  created.id = remote.id;
  created.kind = TodoKind.Custom;
  created.title = title;
  created.status = TodoStatus.NotStarted;
  created.dueAt = dueAt;
  created.remindAt = remindAt;
  created.priority = priority;
  created.tags = tags;
  created.note = note;
  manualTodos.push(created);
  return true;
}

function applyRemoteLocalFlag(localState: LocalState, remote: CloudSyncRemoteChange): boolean {
  const sep = remote.id.indexOf(':');
  if (sep <= 0 || sep >= remote.id.length - 1 || !remote.payload) {
    return false;
  }
  const bucket = remote.id.substring(0, sep);
  const targetId = remote.id.substring(sep + 1);
  const enabledVal = remote.payload['enabled'];
  if (typeof enabledVal !== 'boolean') {
    return false;
  }
  const enabled = enabledVal as boolean;

  if (bucket === 'done') {
    const had = localState.done.indexOf(targetId) >= 0;
    if (had === enabled) return false;
    localState.done = setMarker(localState.done, targetId, enabled);
    return true;
  }
  if (bucket === 'read') {
    const had = localState.readAnnouncements.indexOf(targetId) >= 0;
    if (had === enabled) return false;
    localState.readAnnouncements = setMarker(localState.readAnnouncements, targetId, enabled);
    return true;
  }
  if (bucket === 'star') {
    const had = localState.starred.indexOf(targetId) >= 0;
    if (had === enabled) return false;
    localState.starred = setMarker(localState.starred, targetId, enabled);
    return true;
  }
  if (bucket === 'myday') {
    const had = localState.inMyDay.indexOf(targetId) >= 0;
    if (had === enabled) return false;
    localState.inMyDay = setMarker(localState.inMyDay, targetId, enabled);
    return true;
  }
  return false;
}

function parseRemoteScheduleSlots(rawSlots: Object | null): PeriodSlot[] {
  if (!Array.isArray(rawSlots)) {
    return [];
  }
  const result: PeriodSlot[] = [];
  for (const entry of rawSlots as Object[]) {
    if (!entry || typeof entry !== 'object') {
      continue;
    }
    const obj = entry as Record<string, Object | null>;
    const startTime = readStringField(obj, 'startTime').trim();
    const endTime = readStringField(obj, 'endTime').trim();
    if (!/^\d{2}:\d{2}$/.test(startTime) || !/^\d{2}:\d{2}$/.test(endTime)) {
      continue;
    }
    const slot = new PeriodSlot();
    const p = obj['period'];
    slot.period = typeof p === 'number' && p > 0 ? Math.floor(p) : result.length + 1;
    slot.startTime = startTime;
    slot.endTime = endTime;
    result.push(slot);
  }
  return result;
}

function parseRemoteScheduleItems(rawItems: Object[]): ScheduleItem[] {
  const result: ScheduleItem[] = [];
  for (const entry of rawItems.slice(0, 400)) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      continue;
    }
    const obj = entry as Record<string, Object | null>;
    const id = readStringField(obj, 'id').trim();
    const name = readStringField(obj, 'name').trim();
    if (id.length === 0 || name.length === 0) {
      continue;
    }
    const item = new ScheduleItem();
    item.id = id;
    item.name = name;
    item.teacher = readStringField(obj, 'teacher');
    item.location = readStringField(obj, 'location');
    const wd = obj['weekday'];
    item.weekday = typeof wd === 'number' && Number.isFinite(wd)
      ? Math.max(1, Math.min(7, Math.floor(wd))) : 1;
    const sp = obj['startPeriod'];
    item.startPeriod = typeof sp === 'number' && Number.isFinite(sp)
      ? Math.max(1, Math.min(20, Math.floor(sp))) : 1;
    const ep = obj['endPeriod'];
    item.endPeriod = typeof ep === 'number' && Number.isFinite(ep)
      ? Math.max(item.startPeriod, Math.min(20, Math.floor(ep))) : item.startPeriod;
    const sw = obj['startWeek'];
    item.startWeek = typeof sw === 'number' && Number.isFinite(sw)
      ? Math.max(1, Math.min(60, Math.floor(sw))) : 1;
    const ew = obj['endWeek'];
    item.endWeek = typeof ew === 'number' && Number.isFinite(ew)
      ? Math.max(item.startWeek, Math.min(60, Math.floor(ew))) : Math.max(item.startWeek, 20);
    const wp = obj['weekParity'];
    const parityNum = typeof wp === 'number' && Number.isFinite(wp) ? Math.floor(wp) : 0;
    item.weekParity = parityNum === 1 ? WeekParity.Odd : (parityNum === 2 ? WeekParity.Even : WeekParity.Every);
    const st = readStringField(obj, 'startTime').trim();
    item.startTime = /^\d{2}:\d{2}$/.test(st) ? st : '08:00';
    const et = readStringField(obj, 'endTime').trim();
    item.endTime = /^\d{2}:\d{2}$/.test(et) ? et : '09:40';
    const termVal = obj['term'];
    item.term = typeof termVal === 'number' && Number.isFinite(termVal) && termVal >= 0 ? Math.floor(termVal) : 0;
    item.customColor = readStringField(obj, 'customColor');
    const creditVal = obj['credit'];
    item.credit = typeof creditVal === 'number' && Number.isFinite(creditVal) && creditVal >= 0 ? creditVal : 0;
    item.note = readStringField(obj, 'note');
    result.push(item);
  }
  return result;
}

function parseRemoteScheduleOverrides(rawOverrides: Object[]): ScheduleOverride[] {
  const result: ScheduleOverride[] = [];
  for (const entry of rawOverrides.slice(0, 200)) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      continue;
    }
    const obj = entry as Record<string, Object | null>;
    const id = readStringField(obj, 'id').trim();
    if (id.length === 0) {
      continue;
    }
    const ov = new ScheduleOverride();
    ov.id = id;
    const typeVal = obj['type'];
    const typeNum = typeof typeVal === 'number' && Number.isFinite(typeVal) ? Math.floor(typeVal) : 0;
    ov.type = typeNum === 1 ? ScheduleOverrideType.ModifyCourse
      : (typeNum === 2 ? ScheduleOverrideType.SwapWeekday : ScheduleOverrideType.CancelCourse);
    ov.date = readStringField(obj, 'date');
    ov.scheduleItemId = readStringField(obj, 'scheduleItemId');
    const tw = obj['targetWeekday'];
    ov.targetWeekday = typeof tw === 'number' && Number.isFinite(tw) ? Math.floor(tw) : 0;
    const nsp = obj['newStartPeriod'];
    ov.newStartPeriod = typeof nsp === 'number' && Number.isFinite(nsp) ? Math.floor(nsp) : 0;
    const nep = obj['newEndPeriod'];
    ov.newEndPeriod = typeof nep === 'number' && Number.isFinite(nep) ? Math.floor(nep) : 0;
    ov.newLocation = readStringField(obj, 'newLocation');
    ov.newTeacher = readStringField(obj, 'newTeacher');
    ov.note = readStringField(obj, 'note');
    result.push(ov);
  }
  return result;
}

function parseRemoteNamedTimetables(rawTimetables: Object[]): NamedTimetable[] {
  const result: NamedTimetable[] = [];
  for (const entry of rawTimetables.slice(0, 12)) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      continue;
    }
    const obj = entry as Record<string, Object | null>;
    const id = readStringField(obj, 'id').trim();
    if (id.length === 0) {
      continue;
    }
    const tt = new NamedTimetable();
    tt.id = id;
    tt.name = readStringField(obj, 'name');
    const termVal = obj['term'];
    tt.term = typeof termVal === 'number' && Number.isFinite(termVal) && termVal >= 0 ? Math.floor(termVal) : 0;
    tt.termStartDate = readStringField(obj, 'termStartDate');
    const twVal = obj['totalWeeks'];
    tt.totalWeeks = typeof twVal === 'number' && Number.isFinite(twVal) && twVal > 0
      ? Math.max(1, Math.min(60, Math.floor(twVal))) : 20;
    tt.items = Array.isArray(obj['items']) ? parseRemoteScheduleItems(obj['items'] as Object[]) : [];
    tt.overrides = Array.isArray(obj['overrides'])
      ? parseRemoteScheduleOverrides(obj['overrides'] as Object[]) : [];
    result.push(tt);
  }
  return result;
}

function parseRemotePeriodSchedules(rawProfiles: Object | null): PeriodScheduleProfile[] {
  if (!Array.isArray(rawProfiles)) {
    return [];
  }
  const result: PeriodScheduleProfile[] = [];
  for (const entry of (rawProfiles as Object[]).slice(0, 12)) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      continue;
    }
    const obj = entry as Record<string, Object | null>;
    const profile = new PeriodScheduleProfile();
    const id = readStringField(obj, 'id').trim();
    const name = readStringField(obj, 'name').trim();
    profile.id = id.length > 0 ? id : `profile-${result.length + 1}`;
    profile.name = name.length > 0 ? name : '默认作息';
    profile.activeWeeks = readStringField(obj, 'activeWeeks').trim();
    profile.activeWeekdays = readStringField(obj, 'activeWeekdays').trim();
    profile.locationKeywords = readStringField(obj, 'locationKeywords').trim();
    profile.periods = parseRemoteScheduleSlots(obj['periods'] ?? null);
    result.push(profile);
  }
  return result;
}

export function applySyncResponse(
  state: CloudSyncLocalState,
  sentTimestamps: Record<string, number>,
  response: CloudSyncResponseBody,
  manualTodos: TodoItem[],
  localState: LocalState,
  nowMs: number = Date.now(),
  scope: CloudSyncScope = new CloudSyncScope()
): CloudSyncOutcome {
  let pushedAccepted = 0;
  for (const ack of response.acks) {
    const key = cloudSyncRecordKey(ack.kind, ack.id);
    if (ack.rev > 0) {
      state.recordRevs[key] = ack.rev;
    }
    if (ack.accepted) {
      pushedAccepted++;
    }
    const cur = state.pending[key];
    const sentTs = sentTimestamps[key];
    if (cur !== undefined && sentTs !== undefined && cur.updatedAtMs === sentTs) {
      const nextPending: Record<string, CloudSyncPendingEntry> = {};
      for (const pKey of Object.keys(state.pending)) {
        if (pKey !== key) {
          nextPending[pKey] = state.pending[pKey];
        }
      }
      state.pending = nextPending;
    }
  }

  let manualChanged = false;
  let localStateChanged = false;
  let scheduleChanged = false;
  let pulledTermStartDate: string | null = null;
  let pulledPeriods: PeriodSlot[] | null = null;
  let pulledPeriodSchedules: PeriodScheduleProfile[] | null = null;
  let remoteIncludedScheduleCourses = false;
  let pulledScheduleItems: ScheduleItem[] | null = null;
  let pulledScheduleOverrides: ScheduleOverride[] | null = null;
  let pulledTotalWeeks: number | null = null;
  let pulledActiveTimetableId: string | null = null;
  let pulledTimetables: NamedTimetable[] | null = null;
  let appConfigChanged = false;
  let pulledAppConfig: Record<string, Object | null> | null = null;
  let pulledCount = 0;

  for (const remote of response.changes) {
    const key = cloudSyncRecordKey(remote.kind, remote.id);
    if (remote.rev > 0) {
      state.recordRevs[key] = remote.rev;
    }
    if (!isKindAllowed(remote.kind, scope)) {
      continue;
    }
    pulledCount++;
    const inFlightPending = state.pending[key];
    if (inFlightPending !== undefined) {
      if (remote.rev > inFlightPending.baseRev) {
        inFlightPending.baseRev = remote.rev;
      }
      continue;
    }
    if (remote.kind === KIND_MANUAL_TODO) {
      if (applyRemoteManualTodo(manualTodos, remote)) {
        manualChanged = true;
      }
    } else if (remote.kind === KIND_LOCAL_FLAG) {
      if (applyRemoteLocalFlag(localState, remote)) {
        localStateChanged = true;
      }
    } else if (remote.kind === KIND_SCHEDULE && remote.id === SCHEDULE_RECORD_ID && !remote.deleted && remote.payload) {
      const remoteDate = readStringField(remote.payload, 'termStartDate').trim();
      if (remoteDate.length === 0 || /^\d{4}-\d{2}-\d{2}$/.test(remoteDate)) {
        pulledTermStartDate = remoteDate;
        scheduleChanged = true;
      }
      const slots = parseRemoteScheduleSlots(remote.payload['periods'] ?? null);
      if (slots.length > 0) {
        pulledPeriods = slots;
        scheduleChanged = true;
      }
      const remotePeriodProfiles = parseRemotePeriodSchedules(remote.payload['periodSchedules'] ?? null);
      if (remotePeriodProfiles.length > 0) {
        pulledPeriodSchedules = remotePeriodProfiles;
        scheduleChanged = true;
      }
      const rawTotalWeeks = remote.payload['totalWeeks'];
      if (typeof rawTotalWeeks === 'number' && Number.isFinite(rawTotalWeeks) && rawTotalWeeks > 0) {
        pulledTotalWeeks = Math.max(1, Math.min(60, Math.floor(rawTotalWeeks)));
        scheduleChanged = true;
      }
      const rawActiveTt = remote.payload['activeTimetableId'];
      if (typeof rawActiveTt === 'string') {
        pulledActiveTimetableId = rawActiveTt;
        scheduleChanged = true;
      }
      const rawItems = remote.payload['items'];
      const rawOverrides = remote.payload['overrides'];
      const rawTimetables = remote.payload['timetables'];
      const hasItemsArray = Array.isArray(rawItems);
      const hasOverridesArray = Array.isArray(rawOverrides);
      const hasTimetablesArray = Array.isArray(rawTimetables);
      if (hasItemsArray || hasOverridesArray || hasTimetablesArray) {
        remoteIncludedScheduleCourses = true;
        scheduleChanged = true;
        if (hasItemsArray) {
          pulledScheduleItems = parseRemoteScheduleItems(rawItems as Object[]);
        }
        if (hasOverridesArray) {
          pulledScheduleOverrides = parseRemoteScheduleOverrides(rawOverrides as Object[]);
        }
        if (hasTimetablesArray) {
          pulledTimetables = parseRemoteNamedTimetables(rawTimetables as Object[]);
        }
      }
    } else if (remote.kind === KIND_OVERVIEW_CARDS && remote.id === OVERVIEW_CARDS_RECORD_ID &&
      !remote.deleted && remote.payload) {
      const rawAppCfg = remote.payload['appConfig'];
      if (rawAppCfg !== null && rawAppCfg !== undefined && typeof rawAppCfg === 'object' &&
        !Array.isArray(rawAppCfg)) {
        pulledAppConfig = copyObjectRecord(rawAppCfg as Record<string, Object | null>);
        appConfigChanged = true;
      }
    }
  }

  if (response.serverRev > state.cursorRev) {
    state.cursorRev = response.serverRev;
  }
  state.initialSeeded = true;
  state.lastSyncedAtMs = Math.floor(nowMs);

  const outcome = new CloudSyncOutcome();
  outcome.succeeded = true;
  outcome.manualTodosChanged = manualChanged;
  outcome.localStateChanged = localStateChanged;
  outcome.scheduleChanged = scheduleChanged;
  outcome.pulledTermStartDate = pulledTermStartDate;
  outcome.pulledPeriods = pulledPeriods;
  outcome.pulledPeriodSchedules = pulledPeriodSchedules;
  outcome.remoteIncludedScheduleCourses = remoteIncludedScheduleCourses;
  outcome.pulledScheduleItems = pulledScheduleItems;
  outcome.pulledScheduleOverrides = pulledScheduleOverrides;
  outcome.pulledTotalWeeks = pulledTotalWeeks;
  outcome.pulledActiveTimetableId = pulledActiveTimetableId;
  outcome.pulledTimetables = pulledTimetables;
  outcome.appConfigChanged = appConfigChanged;
  outcome.pulledAppConfig = pulledAppConfig;
  outcome.pushedCount = pushedAccepted;
  outcome.pulledCount = pulledCount;
  outcome.serverRev = state.cursorRev;
  outcome.message = `同步完成（版本 #${state.cursorRev}，推送 ${pushedAccepted} 条，拉取 ${pulledCount} 条）`;
  return outcome;
}

function parseHealthResponse(raw: string): CloudSyncHealth {
  const parsed = JSON.parse(raw) as Record<string, Object | null>;
  const health = new CloudSyncHealth();
  health.ok = parsed['ok'] === true;
  health.protocol = typeof parsed['protocol'] === 'number' ? Number(parsed['protocol']) : 1;
  health.userId = typeof parsed['userId'] === 'string' ? String(parsed['userId']) : '';
  health.serverRev = typeof parsed['serverRev'] === 'number' ? Math.floor(Number(parsed['serverRev'])) : 0;
  health.serverTimeMs = typeof parsed['serverTimeMs'] === 'number' ? Math.floor(Number(parsed['serverTimeMs'])) : 0;
  return health;
}

function parseSyncResponse(raw: string): CloudSyncResponseBody {
  const parsed = JSON.parse(raw) as Record<string, Object | null>;
  const resp = new CloudSyncResponseBody();
  resp.protocol = typeof parsed['protocol'] === 'number' ? Number(parsed['protocol']) : 1;
  resp.serverRev = typeof parsed['serverRev'] === 'number' ? Math.floor(Number(parsed['serverRev'])) : 0;
  resp.serverTimeMs = typeof parsed['serverTimeMs'] === 'number' ? Math.floor(Number(parsed['serverTimeMs'])) : 0;

  const rawChanges = parsed['changes'];
  if (Array.isArray(rawChanges)) {
    for (const entry of rawChanges as Object[]) {
      if (!entry || typeof entry !== 'object') continue;
      const obj = entry as Record<string, Object | null>;
      const change = new CloudSyncRemoteChange();
      change.kind = readStringField(obj, 'kind');
      change.id = readStringField(obj, 'id');
      change.rev = typeof obj['rev'] === 'number' ? Math.floor(Number(obj['rev'])) : 0;
      change.updatedAtMs = typeof obj['updatedAtMs'] === 'number' ? Math.floor(Number(obj['updatedAtMs'])) : 0;
      change.updatedBy = readStringField(obj, 'updatedBy');
      change.deleted = obj['deleted'] === true;
      const payloadVal = obj['payload'];
      change.payload = payloadVal !== null && typeof payloadVal === 'object' && !Array.isArray(payloadVal)
        ? payloadVal as Record<string, Object | null>
        : null;
      resp.changes.push(change);
    }
  }

  const rawAcks = parsed['acks'];
  if (Array.isArray(rawAcks)) {
    for (const entry of rawAcks as Object[]) {
      if (!entry || typeof entry !== 'object') continue;
      const obj = entry as Record<string, Object | null>;
      const ack = new CloudSyncAck();
      ack.kind = readStringField(obj, 'kind');
      ack.id = readStringField(obj, 'id');
      ack.rev = typeof obj['rev'] === 'number' ? Math.floor(Number(obj['rev'])) : 0;
      ack.accepted = obj['accepted'] === true;
      resp.acks.push(ack);
    }
  }

  return resp;
}

export function parseSseBuffer(
  buffer: string,
  onEvent: (eventName: string, payload: CloudSyncEventPayload) => void
): string {
  const normalized = buffer.replace(/\r\n/g, '\n');
  let rest = normalized;
  while (true) {
    const sep = rest.indexOf('\n\n');
    if (sep < 0) {
      break;
    }
    const block = rest.substring(0, sep);
    rest = rest.substring(sep + 2);
    let eventName = 'message';
    const dataLines: string[] = [];
    for (const rawLine of block.split('\n')) {
      if (rawLine.length === 0 || rawLine.startsWith(':')) {
        continue;
      }
      if (rawLine.startsWith('event:')) {
        eventName = rawLine.substring(6).trim();
      } else if (rawLine.startsWith('data:')) {
        dataLines.push(rawLine.substring(5).trim());
      }
    }
    if (dataLines.length === 0) {
      continue;
    }
    try {
      const parsed = JSON.parse(dataLines.join('\n')) as Record<string, Object | null>;
      const payload = new CloudSyncEventPayload();
      payload.serverRev = typeof parsed['serverRev'] === 'number' ? Math.floor(Number(parsed['serverRev'])) : 0;
      payload.updatedBy = typeof parsed['updatedBy'] === 'string' ? String(parsed['updatedBy']) : '';
      payload.serverTimeMs = typeof parsed['serverTimeMs'] === 'number' ? Math.floor(Number(parsed['serverTimeMs'])) : 0;
      payload.displayName = typeof parsed['displayName'] === 'string' ? String(parsed['displayName']) : '';
      payload.subtitle = typeof parsed['subtitle'] === 'string' ? String(parsed['subtitle']) : '';
      payload.hasAvatar = parsed['hasAvatar'] === true;
      const rawAvatarTs = parsed['avatarUpdatedAt'];
      if (typeof rawAvatarTs === 'number' && Number.isFinite(rawAvatarTs)) {
        payload.avatarUpdatedAt = Math.floor(rawAvatarTs);
      } else if (typeof rawAvatarTs === 'string' && rawAvatarTs.trim().length > 0) {
        const ts = Date.parse(rawAvatarTs.trim());
        payload.avatarUpdatedAt = Number.isFinite(ts) ? Math.floor(ts) : 0;
      }
      payload.deviceId = typeof parsed['deviceId'] === 'string' ? String(parsed['deviceId']) : '';
      payload.reason = typeof parsed['reason'] === 'string' ? String(parsed['reason']) : '';
      const rawKinds = parsed['kinds'];
      if (Array.isArray(rawKinds)) {
        for (const k of rawKinds as Object[]) {
          if (typeof k === 'string') {
            payload.kinds.push(k);
          }
        }
      }
      const rootSourceDeviceId = readStringField(parsed, 'sourceDeviceId').trim() ||
        readStringField(parsed, 'deviceId').trim();
      const rawItems = parsed['items'];
      if (Array.isArray(rawItems)) {
        for (const entry of rawItems as Object[]) {
          if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
            continue;
          }
          const obj = entry as Record<string, Object | null>;
          const item = new CloudSseNotificationItem();
          item.seq = typeof obj['seq'] === 'number' && Number.isFinite(Number(obj['seq']))
            ? Math.floor(Number(obj['seq'])) : 0;
          item.id = readStringField(obj, 'id');
          item.kind = readStringField(obj, 'kind');
          item.title = readStringField(obj, 'title');
          item.body = readStringField(obj, 'body');
          item.sourceDeviceId = readStringField(obj, 'sourceDeviceId').trim() ||
            readStringField(obj, 'deviceId').trim() || rootSourceDeviceId;
          const rawCreated = obj['createdAt'];
          if (typeof rawCreated === 'number' && Number.isFinite(rawCreated)) {
            item.createdAt = Math.floor(rawCreated);
          } else if (typeof rawCreated === 'string' && rawCreated.trim().length > 0) {
            const cTs = Date.parse(rawCreated.trim());
            item.createdAt = Number.isFinite(cTs) ? Math.floor(cTs) : 0;
          }
          payload.notifications.push(item);
        }
      }
      onEvent(eventName, payload);
    } catch (_) {
    }
  }
  return rest;
}

export class CloudSyncService {
  static async checkHealth(baseUrl: string, token: string): Promise<CloudSyncHealth> {
    const raw = await CloudSyncService.request(baseUrl, token, '', http.RequestMethod.GET, '/v1/health', '');
    return parseHealthResponse(raw);
  }

  static async sync(baseUrl: string, token: string, deviceId: string,
    body: CloudSyncRequestBody): Promise<CloudSyncResponseBody> {
    const raw = await CloudSyncService.request(
      baseUrl, token, deviceId, http.RequestMethod.POST, '/v1/sync', JSON.stringify(body));
    return parseSyncResponse(raw);
  }

  static openEventStream(
    baseUrl: string,
    token: string,
    deviceId: string,
    onConnected: () => void,
    onEvent: (eventName: string, payload: CloudSyncEventPayload) => void,
    onClosed: () => void
  ): CloudSyncEventStreamHandle {
    const base = normalizeCloudSyncUrl(baseUrl);
    const cleanToken = token.trim();
    const cleanDeviceId = deviceId.trim();
    if (cleanToken.length < 32) {
      throw new Error('同步 Token 至少需要 32 个字符');
    }
    if (!/^[A-Za-z0-9._-]{1,128}$/.test(cleanDeviceId)) {
      throw new Error('同步设备标识无效');
    }

    const client = http.createHttp();
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    let buffer = '';
    let connectedNotified = false;
    let finished = false;

    const finish = (): void => {
      if (finished) {
        return;
      }
      finished = true;
      try {
        client.off('dataReceive');
      } catch (_) {
      }
      try {
        client.destroy();
      } catch (_) {
      }
      onClosed();
    };

    client.on('dataReceive', (chunk: ArrayBuffer) => {
      if (finished) {
        return;
      }
      if (!connectedNotified) {
        connectedNotified = true;
        onConnected();
      }
      const text = decoder.decodeToString(new Uint8Array(chunk), { stream: true });
      buffer = parseSseBuffer(buffer + text, onEvent);
    });

    const headers: Record<string, string> = {
      'Authorization': `Bearer ${cleanToken}`,
      'Accept': 'text/event-stream',
      'X-Device-Id': cleanDeviceId
    };
    client.requestInStream(`${base}/v1/events`, {
      method: http.RequestMethod.GET,
      header: headers,
      usingCache: false,
      connectTimeout: 15000,
      readTimeout: 60000
    }).then(() => {
      finish();
    }).catch(() => {
      finish();
    });

    return new CloudSyncEventStreamHandle(() => {
      finish();
    });
  }

  private static async request(
    baseUrl: string,
    token: string,
    deviceId: string,
    method: http.RequestMethod,
    path: string,
    body: string
  ): Promise<string> {
    const base = normalizeCloudSyncUrl(baseUrl);
    const cleanToken = token.trim();
    if (cleanToken.length < 32) {
      throw new Error('同步 Token 至少需要 32 个字符');
    }
    if (path === '/v1/sync' && !/^[A-Za-z0-9._-]{1,128}$/.test(deviceId.trim())) {
      throw new Error('同步设备标识无效');
    }

    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Authorization': `Bearer ${cleanToken}`,
        'Accept': 'application/json',
        'Content-Type': 'application/json;charset=UTF-8'
      };
      if (deviceId.trim().length > 0) {
        headers['X-Device-Id'] = deviceId.trim();
      }
      const response = await client.request(`${base}${path}`, {
        method: method,
        header: headers,
        extraData: body.length > 0 ? body : undefined,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 20000
      });
      const text = typeof response.result === 'string' ? response.result : '';
      if (response.responseCode < 200 || response.responseCode >= 300) {
        let detail = '';
        try {
          const errObj = JSON.parse(text) as Record<string, Object | null>;
          if (typeof errObj['error'] === 'string') {
            detail = String(errObj['error']);
          }
        } catch (_) {
        }
        throw new Error(detail.length > 0
          ? `HTTP ${response.responseCode}：${detail}`
          : `HTTP ${response.responseCode}`);
      }
      return text;
    } finally {
      client.destroy();
    }
  }
}
