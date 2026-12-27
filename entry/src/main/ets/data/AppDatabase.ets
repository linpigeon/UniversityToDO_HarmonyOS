import { common } from '@kit.AbilityKit';
import { preferences, relationalStore } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { RdbKeyValue } from './RdbKeyValue';
import { AtomicKeyValue, MIGRATION_MARKER, migrateLegacy, putIfCurrent, RESTORE_EPOCH } from './StorageMigration';
import { detectFutureSchema } from './SchemaGuard';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppSettings, LocalState } from '../model/AppSettings';
import { TodoItem } from '../model/TodoItem';
import {
  defaultPeriods,
  NamedTimetable,
  PeriodScheduleProfile,
  PeriodSlot,
  ScheduleFile,
  ScheduleItem,
  ScheduleOverride
} from '../model/Schedule';
import { CourseSummary } from '../model/Course';
import { ExamCacheFile, GradeCacheFile } from '../model/Academic';
import { ElectricityCacheFile, ElectricityReminderState, WaterCacheFile } from '../model/Utility';
import { SessionStorage, SessionStore } from '../service/SessionStore';
import { CredentialStore, PlatformCredential } from '../service/CredentialStore';
import { onboardingInitialState } from '../service/OnboardingState';
import { CloudSyncLocalState } from '../service/CloudSyncService';
import { CloudNotificationInboxState, CloudPendingRegistration } from '../service/CloudAccountService';

export class SyncCache {
  schemaVersion: number = 1;
  items: TodoItem[] = [];
  courses: CourseSummary[] = [];
  syncedAt: number = 0;
  knownHomeworkIds: string[] = [];
  courseSignatures: Record<string, string> = {};
  courseFullSyncedAt: Record<string, number> = {};
}

class AssetSessionStorage implements SessionStorage {
  async read(alias: string): Promise<Uint8Array | null> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const results = await asset.query(query);
      if (results.length === 0) {
        return null;
      }
      const secret = results[0].get(asset.Tag.SECRET);
      return secret instanceof Uint8Array ? secret : null;
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) {
        return null;
      }
      throw new Error((error as BusinessError).message);
    }
  }

  async write(alias: string, secret: Uint8Array): Promise<void> {
    const attributes: asset.AssetMap = new Map();
    attributes.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    attributes.set(asset.Tag.SECRET, secret);
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attributes.set(asset.Tag.AUTH_TYPE, asset.AuthType.NONE);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(attributes);
  }

  async remove(alias: string): Promise<void> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    try {
      await asset.remove(query);
    } catch (error) {
      if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) {
        throw new Error((error as BusinessError).message);
      }
    }
  }
}

export class AppDatabase {
  private static readonly DATABASE_NAME: string = 'university_todos.db';
  private store: AtomicKeyValue | null = null;
  private legacyReadOnly: preferences.Preferences | null = null;
  private writeChain: Promise<void> = Promise.resolve();
  private restoreEpoch: string = '';
  private sessions: Record<string, string> = {};
  private sessionStore: SessionStore = new SessionStore(new AssetSessionStorage());
  private credentialStore: CredentialStore = new CredentialStore(this.sessionStore);
  private sessionWarnings: string[] = [];
  private cachedReadOnlyWarning: string | null = null;

  private databaseConfig(): relationalStore.StoreConfig {
    return { name: AppDatabase.DATABASE_NAME, securityLevel: relationalStore.SecurityLevel.S2 };
  }

  initializeSync(context: common.Context): void {
    const path = `${context.getApplicationContext().databaseDir}/entry/rdb/${AppDatabase.DATABASE_NAME}`;
    if (fileIo.accessSync(path)) {
      try {
        const candidate = new RdbKeyValue(relationalStore.getRdbStoreSync(context, this.databaseConfig()));
        if (candidate.get(MIGRATION_MARKER) === '1') {
          this.store = candidate;
          this.restoreEpoch = this.store.get(RESTORE_EPOCH);
          this.cachedReadOnlyWarning = this.computeReadOnlyWarning();
          return;
        }
      } catch (_) {
      }
    }
    this.legacyReadOnly = preferences.getPreferencesSync(context, { name: 'university_todos' });
    this.cachedReadOnlyWarning = this.computeReadOnlyWarning();
  }

  async initializeWidget(context: common.Context): Promise<void> {
    this.initializeSync(context);
  }

  async initialize(context: common.Context): Promise<void> {
    const store = new RdbKeyValue(relationalStore.getRdbStoreSync(context, this.databaseConfig()));
    store.createTable();
    const legacy = preferences.getPreferencesSync(context, { name: 'university_todos' });
    migrateLegacy(store, (key: string): string => {
      const value = legacy.getSync(key, '');
      if (typeof value !== 'string') {
        throw new Error(`旧数据 ${key} 格式无效`);
      }
      return value;
    });
    this.store = store;
    this.restoreEpoch = this.store.get(RESTORE_EPOCH);
    this.cachedReadOnlyWarning = this.computeReadOnlyWarning();
    let legacyFlushed = false;
    for (const source of ['ykt', 'chaoxing', 'pigai', 'jw', 'water']) {
      const sessionKey = `session_${source}`;
      const rawLegacyPref = legacy.getSync(sessionKey, '');
      const legacyPref = typeof rawLegacyPref === 'string' ? rawLegacyPref : '';
      const rdbSession = this.readText(sessionKey);
      const legacySession = rdbSession.length > 0 ? rdbSession : legacyPref;
      let cookie = '';
      let readable = true;
      try {
        cookie = await this.sessionStore.read(source);
      } catch (error) {
        readable = false;
        const message = (error as Error).message ?? '会话读取失败';
        this.sessionWarnings.push(`${this.sourceLabel(source)}：${message}`);
      }
      if (legacySession.length > 0 && readable) {
        try {
          if (cookie.length === 0) {
            await this.sessionStore.write(source, legacySession);
            cookie = legacySession;
          }
          if (rdbSession.length > 0) {
            await this.removeText(sessionKey);
          }
          if (legacyPref.length > 0) {
            try {
              legacy.deleteSync(sessionKey);
              legacyFlushed = true;
            } catch (_) {
            }
          }
        } catch (error) {
          const message = (error as Error).message ?? '会话迁移失败';
          this.sessionWarnings.push(`${this.sourceLabel(source)}：${message}`);
        }
      }
      this.sessions[source] = cookie;
    }
    if (legacyFlushed) {
      try {
        legacy.flushSync();
      } catch (_) {
      }
    }
  }

  async prepareOnboarding(): Promise<boolean> {
    const stored = this.readText('onboarding_state');
    const hasData = this.backupKeys().some((key: string): boolean => this.readText(key).length > 0) ||
      (this.sessions['ykt'] ?? '').length > 0 || (this.sessions['chaoxing'] ?? '').length > 0 ||
      (this.sessions['pigai'] ?? '').length > 0;
    const state = onboardingInitialState(stored, hasData);
    if (stored !== state) {
      await this.writeText('onboarding_state', state);
    }
    return state === 'pending';
  }

  async finishOnboarding(): Promise<void> {
    await this.writeText('onboarding_state', 'done');
  }

  loadIdentity(source: string): string {
    return this.readText(`identity_${source}`);
  }

  saveIdentity(source: string, value: string): Promise<void> {
    return this.writeText(`identity_${source}`, value);
  }

  readCredential(source: string): Promise<PlatformCredential | null> {
    return this.credentialStore.read(source);
  }

  saveCredential(source: string, account: string, password: string): Promise<void> {
    return this.credentialStore.save(source, account, password);
  }

  removeCredential(source: string): Promise<void> {
    return this.credentialStore.remove(source);
  }

  readOnlyWarning(): string {
    if (this.cachedReadOnlyWarning === null) {
      this.cachedReadOnlyWarning = this.computeReadOnlyWarning();
    }
    return this.cachedReadOnlyWarning;
  }

  private computeReadOnlyWarning(): string {
    for (const key of this.backupKeys()) {
      const version = detectFutureSchema(this.readText(key));
      if (version > 1) {
        return `${key} 的数据版本为 ${version}，高于当前支持的版本 1，已进入只读模式`;
      }
    }
    return '';
  }

  private requireWritable(): void {
    const warning = this.readOnlyWarning();
    if (warning.length > 0) {
      throw new Error(warning);
    }
  }

  private readText(key: string): string {
    if (this.store) {
      return this.store.get(key);
    }
    if (this.legacyReadOnly) {
      return this.legacyReadOnly.getSync(key, '') as string;
    }
    return '';
  }

  private writeText(key: string, value: string): Promise<void> {
    const expectedEpoch = this.restoreEpoch;
    const operation = this.writeChain.then((): void => {
      if (!this.store) {
        throw new Error('本地存储尚未初始化');
      }
      this.requireWritable();
      putIfCurrent(this.store, key, value, expectedEpoch);
    });
    this.writeChain = operation.catch((): void => {});
    return operation;
  }

  private removeText(key: string): Promise<void> {
    const expectedEpoch = this.restoreEpoch;
    const operation = this.writeChain.then((): void => {
      if (!this.store) {
        throw new Error('本地存储尚未初始化');
      }
      if (this.store.get(RESTORE_EPOCH) !== expectedEpoch) {
        return;
      }
      this.store.remove(key);
    });
    this.writeChain = operation.catch((): void => {});
    return operation;
  }

  private readObject<T>(key: string, fallback: T): T {
    const text = this.readText(key);
    if (text.length === 0 || detectFutureSchema(text) > 1) {
      return fallback;
    }
    try {
      return JSON.parse(text) as T;
    } catch (_) {
      return fallback;
    }
  }

  loadSettings(): AppSettings {
    return AppSettings.from(this.readObject<AppSettings>('settings', new AppSettings()));
  }

  saveSettings(value: AppSettings): Promise<void> {
    return this.writeText('settings', JSON.stringify(value));
  }

  loadLocalState(): LocalState {
    return LocalState.from(this.readObject<LocalState>('local_state', new LocalState()));
  }

  saveLocalState(value: LocalState): Promise<void> {
    return this.writeText('local_state', JSON.stringify(value));
  }

  loadManualTodos(): TodoItem[] {
    return this.hydrateTodos(this.readObject<TodoItem[]>('manual_todos', []));
  }

  saveManualTodos(items: TodoItem[]): Promise<void> {
    return this.writeText('manual_todos', JSON.stringify(items));
  }

  loadCache(): SyncCache {
    const raw = this.readObject<SyncCache>('sync_cache', new SyncCache());
    const cache = new SyncCache();
    cache.schemaVersion = raw.schemaVersion ?? 1;
    cache.syncedAt = raw.syncedAt ?? 0;
    cache.courses = raw.courses ?? [];
    cache.knownHomeworkIds = raw.knownHomeworkIds ?? [];
    cache.courseSignatures = raw.courseSignatures ?? {};
    cache.courseFullSyncedAt = raw.courseFullSyncedAt ?? {};
    cache.items = this.hydrateTodos(raw.items ?? []);
    return cache;
  }

  saveCache(cache: SyncCache): Promise<void> {
    return this.writeText('sync_cache', JSON.stringify(cache));
  }

  loadSchedule(): ScheduleFile {
    const raw = this.readObject<ScheduleFile>('schedule', new ScheduleFile());
    const file = new ScheduleFile();
    file.schemaVersion = raw.schemaVersion ?? 1;
    file.items = (raw.items ?? []).map((item: ScheduleItem) => ScheduleItem.from(item));
    file.periods = raw.periods && raw.periods.length > 0
      ? raw.periods.map((slot: PeriodSlot) => PeriodSlot.from(slot))
      : defaultPeriods();
    file.overrides = Array.isArray(raw.overrides)
      ? raw.overrides.map((ov: ScheduleOverride) => ScheduleOverride.from(ov))
      : [];
    file.timetables = Array.isArray(raw.timetables)
      ? raw.timetables.map((tt: NamedTimetable) => NamedTimetable.from(tt))
      : [];
    file.activeTimetableId = typeof raw.activeTimetableId === 'string' ? raw.activeTimetableId : '';
    file.periodSchedules = Array.isArray(raw.periodSchedules)
      ? raw.periodSchedules.map((p: PeriodScheduleProfile) => PeriodScheduleProfile.from(p))
      : [];
    return file;
  }

  saveSchedule(file: ScheduleFile): Promise<void> {
    return this.writeText('schedule', JSON.stringify(file));
  }

  loadExamCache(): ExamCacheFile {
    return ExamCacheFile.from(this.readObject<ExamCacheFile>('exams', new ExamCacheFile()));
  }

  saveExamCache(file: ExamCacheFile): Promise<void> {
    return this.writeText('exams', JSON.stringify(file));
  }

  loadGradeCache(): GradeCacheFile {
    return GradeCacheFile.from(this.readObject<GradeCacheFile>('grades', new GradeCacheFile()));
  }

  saveGradeCache(file: GradeCacheFile): Promise<void> {
    return this.writeText('grades', JSON.stringify(file));
  }

  loadElectricityCache(): ElectricityCacheFile {
    return ElectricityCacheFile.from(this.readObject<ElectricityCacheFile>('electricity', new ElectricityCacheFile()));
  }

  saveElectricityCache(file: ElectricityCacheFile): Promise<void> {
    return this.writeText('electricity', JSON.stringify(file));
  }

  loadElectricityReminderState(): ElectricityReminderState {
    return ElectricityReminderState.from(
      this.readObject<ElectricityReminderState>('electricity_reminder', new ElectricityReminderState()));
  }

  saveElectricityReminderState(state: ElectricityReminderState): Promise<void> {
    return this.writeText('electricity_reminder', JSON.stringify(state));
  }

  loadWaterCache(): WaterCacheFile {
    return WaterCacheFile.from(this.readObject<WaterCacheFile>('water', new WaterCacheFile()));
  }

  saveWaterCache(file: WaterCacheFile): Promise<void> {
    return this.writeText('water', JSON.stringify(file));
  }

  loadCloudSyncState(): CloudSyncLocalState {
    return CloudSyncLocalState.from(this.readObject<CloudSyncLocalState>('cloud_sync_state', new CloudSyncLocalState()));
  }

  saveCloudSyncState(state: CloudSyncLocalState): Promise<void> {
    return this.writeText('cloud_sync_state', JSON.stringify(state));
  }

  loadCloudNotificationInboxState(): CloudNotificationInboxState {
    return CloudNotificationInboxState.from(
      this.readObject<CloudNotificationInboxState>('cloud_notification_inbox', new CloudNotificationInboxState())
    );
  }

  saveCloudNotificationInboxState(state: CloudNotificationInboxState): Promise<void> {
    return this.writeText('cloud_notification_inbox', JSON.stringify(state));
  }

  private backupKeys(): string[] {
    return ['settings', 'sync_cache', 'manual_todos', 'local_state', 'schedule', 'exams', 'grades',
      'electricity', 'electricity_reminder', 'water'];
  }

  exportBackupData(): Record<string, string> {
    const result: Record<string, string> = {};
    for (const key of this.backupKeys()) {
      result[key] = this.readText(key);
    }
    return result;
  }

  restoreBackupData(values: Record<string, string>): Promise<void> {
    const operation = this.writeChain.then((): void => {
      if (!this.store) {
        throw new Error('本地存储尚未初始化');
      }
      const nextEpoch = `${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
      this.store.begin();
      try {
        this.requireWritable();
        for (const key of this.backupKeys()) {
          if (values[key] !== undefined) {
            this.store.put(key, values[key]);
          }
        }
        this.store.put(RESTORE_EPOCH, nextEpoch);
        this.store.commit();
        this.restoreEpoch = nextEpoch;
        this.cachedReadOnlyWarning = this.computeReadOnlyWarning();
      } catch (error) {
        this.store.rollback();
        throw new Error(error instanceof Error ? error.message : '恢复备份失败');
      }
    });
    this.writeChain = operation.catch((): void => {});
    return operation;
  }

  getSession(source: string): string {
    return this.sessions[source] ?? '';
  }

  async loadPushToken(): Promise<string> {
    try {
      const token = await this.sessionStore.read('push_token');
      this.sessions['push_token'] = token;
      return token;
    } catch (_) {
      return '';
    }
  }

  savePushToken(token: string): Promise<void> {
    return this.saveSession('push_token', token);
  }

  async loadCloudPushApiKey(): Promise<string> {
    try {
      const key = await this.sessionStore.read('cloud_push_api_key');
      this.sessions['cloud_push_api_key'] = key;
      return key;
    } catch (_) {
      return '';
    }
  }

  saveCloudPushApiKey(key: string): Promise<void> {
    return this.saveSession('cloud_push_api_key', key);
  }

  async loadCloudSyncToken(): Promise<string> {
    try {
      const token = await this.sessionStore.read('cloud_sync_token');
      this.sessions['cloud_sync_token'] = token;
      return token;
    } catch (_) {
      return '';
    }
  }

  saveCloudSyncToken(token: string): Promise<void> {
    return this.saveSession('cloud_sync_token', token);
  }

  async loadCloudPendingRegistration(): Promise<CloudPendingRegistration | null> {
    try {
      const raw = await this.sessionStore.read('cloud_pending_reg');
      if (raw.trim().length === 0) {
        return null;
      }
      const parsed = JSON.parse(raw) as CloudPendingRegistration;
      const reg = CloudPendingRegistration.from(parsed);
      return reg.registrationTicket.length > 0 ? reg : null;
    } catch (_) {
      return null;
    }
  }

  async saveCloudPendingRegistration(value: CloudPendingRegistration | null): Promise<void> {
    if (value === null || value.registrationTicket.trim().length === 0) {
      await this.sessionStore.remove('cloud_pending_reg');
      return;
    }
    await this.sessionStore.write('cloud_pending_reg', JSON.stringify(value));
  }

  takeSessionWarning(): string {
    const warning = this.sessionWarnings.join('；');
    this.sessionWarnings = [];
    return warning;
  }

  async saveSession(source: string, cookie: string): Promise<void> {
    if (cookie.length === 0) {
      await this.removeSession(source);
    } else {
      await this.sessionStore.write(source, cookie);
    }
    this.sessions[source] = cookie;
  }

  private async removeSession(source: string): Promise<void> {
    await this.sessionStore.remove(source);
  }

  private sourceLabel(source: string): string {
    if (source === 'ykt') {
      return '长江雨课堂';
    }
    if (source === 'chaoxing') {
      return '学习通';
    }
    if (source === 'pigai') {
      return '批改网';
    }
    if (source === 'jw') {
      return '教务系统';
    }
    return '统一认证';
  }

  private hydrateTodos(items: TodoItem[]): TodoItem[] {
    const seen: string[] = [];
    const result: TodoItem[] = [];
    for (const raw of items) {
      const item = TodoItem.from(raw);
      if (item.id.length === 0 || item.title.trim().length === 0 || seen.indexOf(item.id) >= 0) {
        continue;
      }
      seen.push(item.id);
      result.push(item);
    }
    return result;
  }
}
