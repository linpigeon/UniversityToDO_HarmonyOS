import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppSettings, LocalState } from '../model/AppSettings';
import { TodoItem } from '../model/TodoItem';
import { defaultPeriods, PeriodSlot, ScheduleFile, ScheduleItem } from '../model/Schedule';
import { CourseSummary } from '../model/Course';
import { SessionStorage, SessionStore } from '../service/SessionStore';

export class SyncCache {
  items: TodoItem[] = [];
  courses: CourseSummary[] = [];
  syncedAt: number = 0;
  knownHomeworkIds: string[] = [];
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
  private store: preferences.Preferences | null = null;
  private writeChain: Promise<void> = Promise.resolve();
  private sessions: Record<string, string> = {};
  private sessionStore: SessionStore = new SessionStore(new AssetSessionStorage());
  private sessionWarnings: string[] = [];

  initializeSync(context: common.Context): void {
    this.store = preferences.getPreferencesSync(context, { name: 'university_todos' });
  }

  async initialize(context: common.Context): Promise<void> {
    this.store = await preferences.getPreferences(context, { name: 'university_todos' });
    for (const source of ['ykt', 'chaoxing', 'pigai']) {
      const legacy = this.readText(`session_${source}`);
      let cookie = '';
      let readable = true;
      try {
        cookie = await this.sessionStore.read(source);
      } catch (error) {
        const message = (error as Error).message;
        if (message.indexOf('会话数据') === 0) {
          readable = false;
          this.sessionWarnings.push(`${this.sourceLabel(source)}：${message}`);
        } else {
          throw new Error(message);
        }
      }
      if (legacy.length > 0 && readable) {
        if (cookie.length === 0) {
          await this.sessionStore.write(source, legacy);
          cookie = legacy;
        }
        await this.removeText(`session_${source}`);
      }
      this.sessions[source] = cookie;
    }
  }

  private readText(key: string): string {
    if (!this.store) {
      return '';
    }
    return this.store.getSync(key, '') as string;
  }

  private writeText(key: string, value: string): Promise<void> {
    const operation = this.writeChain.then(async (): Promise<void> => {
      if (!this.store) {
        throw new Error('本地存储尚未初始化');
      }
      this.store.putSync(key, value);
      await this.store.flush();
    });
    this.writeChain = operation.catch((): void => {});
    return operation;
  }

  private removeText(key: string): Promise<void> {
    const operation = this.writeChain.then(async (): Promise<void> => {
      if (!this.store) {
        throw new Error('本地存储尚未初始化');
      }
      this.store.deleteSync(key);
      await this.store.flush();
    });
    this.writeChain = operation.catch((): void => {});
    return operation;
  }

  private readObject<T>(key: string, fallback: T): T {
    const text = this.readText(key);
    if (text.length === 0) {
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
    cache.syncedAt = raw.syncedAt ?? 0;
    cache.courses = raw.courses ?? [];
    cache.knownHomeworkIds = raw.knownHomeworkIds ?? [];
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
    return file;
  }

  saveSchedule(file: ScheduleFile): Promise<void> {
    return this.writeText('schedule', JSON.stringify(file));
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
    return '批改网';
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
