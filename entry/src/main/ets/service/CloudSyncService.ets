import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { LocalState, setMarker } from '../model/AppSettings';
import { PeriodSlot } from '../model/Schedule';
import { normalizeTags, TodoItem, TodoKind, TodoPriority, TodoStatus } from '../model/TodoItem';

export const CLOUD_SYNC_PROTOCOL_VERSION: number = 1;
export const DEFAULT_CLOUD_SYNC_URL: string = 'https://sync.pigeon-lin.top';
export const KIND_MANUAL_TODO: string = 'manual_todo';
export const KIND_LOCAL_FLAG: string = 'local_flag';
export const KIND_SCHEDULE: string = 'schedule';
export const SCHEDULE_RECORD_ID: string = 'periods-bundle';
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

export class CloudSyncSchedulePayload {
  termStartDate: string = '';
  periods: CloudSyncPeriodSlotPayload[] = [];
  periodSchedules: Object[] = [];
}

export class CloudSyncScope {
  manualTodos: boolean = true;
  periodSchedules: boolean = true;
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
      entry.schedule = sp;
    }
    if (entry.kind.length > 0 && entry.id.length > 0) {
      out[key] = entry;
    }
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

export function scheduleToSyncPayload(termStartDate: string, periods: PeriodSlot[]): CloudSyncSchedulePayload {
  const payload = new CloudSyncSchedulePayload();
  payload.termStartDate = termStartDate.trim();
  payload.periods = periods.map((slot: PeriodSlot): CloudSyncPeriodSlotPayload => {
    const dto = new CloudSyncPeriodSlotPayload();
    dto.period = slot.period;
    dto.startTime = slot.startTime;
    dto.endTime = slot.endTime;
    return dto;
  });
  // 留空 periodSchedules：让桌面/Android 端把默认节次合并进 periodSchedules[0] 并保留额外错峰方案
  payload.periodSchedules = [];
  return payload;
}

export function recordScheduleUpsert(state: CloudSyncLocalState, termStartDate: string,
  periods: PeriodSlot[], nowMs: number = Date.now()): void {
  const key = cloudSyncRecordKey(KIND_SCHEDULE, SCHEDULE_RECORD_ID);
  const entry = new CloudSyncPendingEntry();
  entry.kind = KIND_SCHEDULE;
  entry.id = SCHEDULE_RECORD_ID;
  entry.baseRev = state.recordRevs[key] ?? 0;
  entry.updatedAtMs = Math.floor(nowMs);
  entry.deleted = false;
  entry.schedule = scheduleToSyncPayload(termStartDate, periods);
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
  return false;
}

export function seedInitialPending(state: CloudSyncLocalState, manualTodos: TodoItem[],
  localState: LocalState, nowMs: number = Date.now(),
  termStartDate: string = '', periods: PeriodSlot[] = [], scope: CloudSyncScope = new CloudSyncScope()): void {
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

  if (scope.periodSchedules && (periods.length > 0 || termStartDate.trim().length > 0)) {
    const skey = cloudSyncRecordKey(KIND_SCHEDULE, SCHEDULE_RECORD_ID);
    if (state.pending[skey] === undefined) {
      const entry = new CloudSyncPendingEntry();
      entry.kind = KIND_SCHEDULE;
      entry.id = SCHEDULE_RECORD_ID;
      entry.baseRev = 0;
      entry.updatedAtMs = ts;
      entry.deleted = false;
      entry.schedule = scheduleToSyncPayload(termStartDate, periods);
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
