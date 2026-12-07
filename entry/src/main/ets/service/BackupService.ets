import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import zlib from '@ohos.zlib';
import { util } from '@kit.ArkTS';
import { AppDatabase } from '../data/AppDatabase';

const MAX_ZIP_BYTES: number = 20 * 1024 * 1024;
const MAX_ENTRY_BYTES: number = 5 * 1024 * 1024;
const MAX_TOTAL_BYTES: number = 20 * 1024 * 1024;
const MAX_ENTRIES: number = 64;
const MAX_RATIO: number = 200;

const FILE_KEYS: Record<string, string> = {
  'settings.json': 'settings',
  'todos.json': 'sync_cache',
  'manual-todos.json': 'manual_todos',
  'local-state.json': 'local_state',
  'schedule.json': 'schedule',
  'exams.json': 'exams',
  'grades.json': 'grades',
  'electricity.json': 'electricity',
  'electricity-reminder-state.json': 'electricity_reminder',
  'water.json': 'water'
};

const SESSION_FILES: string[] = [
  'session.json', 'chaoxing-session.json', 'pigai-session.json', 'jw-session.json', 'water-session.json'
];

class ZipEntry {
  name: string = '';
  compressedSize: number = 0;
  uncompressedSize: number = 0;
}

class BackupManifest {
  schemaVersion: number = 1;
  platform: string = 'HarmonyOS';
  createdAt: string = '';
}

export class BackupService {
  static async exportBackup(context: common.UIAbilityContext, database: AppDatabase): Promise<string> {
    const pickerInstance = new picker.DocumentViewPicker(context);
    const date = new Date();
    const stamp = `${date.getFullYear()}${BackupService.pad(date.getMonth() + 1)}${BackupService.pad(date.getDate())}`;
    const target = await pickerInstance.save({
      newFileNames: [`UniversityTodos-backup-${stamp}.zip`],
      fileSuffixChoices: ['ZIP 备份|.zip']
    });
    if (target.length === 0) {
      return '已取消导出';
    }
    const values = database.exportBackupData();
    const directory = `${context.cacheDir}/backup-export-${Date.now()}`;
    const archive = `${context.cacheDir}/UniversityTodos-backup-${Date.now()}.zip`;
    const files: string[] = [];
    try {
      fs.mkdirSync(directory, true);
      for (const name of Object.keys(FILE_KEYS)) {
        const key = FILE_KEYS[name];
        const path = `${directory}/${name}`;
        const raw = values[key] ?? '';
        const content = raw.length > 0 ? raw : name === 'manual-todos.json' ? '[]' : '{}';
        BackupService.writeFile(path, content);
        files.push(path);
      }
      const manifest = new BackupManifest();
      manifest.createdAt = date.toISOString();
      const manifestPath = `${directory}/manifest.json`;
      BackupService.writeFile(manifestPath, JSON.stringify(manifest));
      files.push(manifestPath);
      await zlib.compressFiles(files, archive, {});
      const content = BackupService.readFile(archive);
      BackupService.writeFile(target[0], content);
      return `跨设备备份已导出（${files.length - 1} 个数据文件，不含登录会话）`;
    } catch (error) {
      throw new Error(`备份导出失败：${BackupService.errorMessage(error)}`);
    } finally {
      for (const path of files) {
        BackupService.removeFile(path);
      }
      BackupService.removeFile(directory);
      BackupService.removeFile(archive);
    }
  }

  static async importBackup(context: common.UIAbilityContext, database: AppDatabase): Promise<string> {
    const pickerInstance = new picker.DocumentViewPicker(context);
    const selected = await pickerInstance.select({
      maxSelectNumber: 1,
      fileSuffixFilters: ['ZIP 备份|.zip']
    });
    if (selected.length === 0) {
      return '已取消导入';
    }
    const input = `${context.cacheDir}/backup-import-${Date.now()}.zip`;
    const directory = `${context.cacheDir}/backup-import-${Date.now()}`;
    try {
      BackupService.writeFile(input, BackupService.readFile(selected[0]));
      const entries = BackupService.inspectZip(input);
      fs.mkdirSync(directory, true);
      await zlib.decompressFile(input, directory, {});
      if (entries.some((entry: ZipEntry): boolean => entry.name === 'manifest.json')) {
        const manifestText = fs.readTextSync(`${directory}/manifest.json`);
        BackupService.validateManifest(manifestText);
      }
      const values: Record<string, string> = {};
      let skippedSessions = false;
      for (const entry of entries) {
        if (BackupService.isSessionFile(entry.name)) {
          skippedSessions = true;
          continue;
        }
        const key = FILE_KEYS[entry.name];
        if (!key) {
          continue;
        }
        const text = fs.readTextSync(`${directory}/${entry.name}`);
        values[key] = BackupService.normalizeBackupJson(entry.name, text);
      }
      if (Object.keys(values).length === 0) {
        throw new Error('备份中没有可导入的非敏感数据');
      }
      await database.restoreBackupData(values);
      return skippedSessions
        ? `导入完成（${Object.keys(values).length} 个数据文件）；登录会话已安全跳过，请重新登录`
        : `导入完成（${Object.keys(values).length} 个数据文件）`;
    } catch (error) {
      throw new Error(`备份导入失败，已保留原有数据：${BackupService.errorMessage(error)}`);
    } finally {
      BackupService.removeFile(input);
      BackupService.removeDirectoryRecursively(directory);
    }
  }

  private static inspectZip(path: string): ZipEntry[] {
    const stat = fs.statSync(path);
    if (stat.size <= 0 || stat.size > MAX_ZIP_BYTES) {
      throw new Error('ZIP 文件为空或超过 20 MB 限制');
    }
    const content = BackupService.readFile(path);
    const view = new DataView(content);
    let eocd = -1;
    const minimum = Math.max(0, content.byteLength - 65557);
    for (let offset = content.byteLength - 22; offset >= minimum; offset--) {
      if (view.getUint32(offset, true) === 0x06054b50) {
        eocd = offset;
        break;
      }
    }
    if (eocd < 0) {
      throw new Error('ZIP 中央目录无法识别');
    }
    const diskNumber = view.getUint16(eocd + 4, true);
    const cdDisk = view.getUint16(eocd + 6, true);
    const eocdCommentLength = view.getUint16(eocd + 20, true);
    if (diskNumber !== 0 || cdDisk !== 0 || eocd + 22 + eocdCommentLength > content.byteLength) {
      throw new Error('ZIP 中央目录格式无效');
    }
    const count = view.getUint16(eocd + 10, true);
    if (count <= 0 || count > MAX_ENTRIES) {
      throw new Error(`ZIP 条目数量必须在 1–${MAX_ENTRIES} 之间`);
    }
    let offset = view.getUint32(eocd + 16, true);
    const entries: ZipEntry[] = [];
    const names: string[] = [];
    let total = 0;
    for (let index = 0; index < count; index++) {
      if (offset + 46 > content.byteLength || view.getUint32(offset, true) !== 0x02014b50) {
        throw new Error('ZIP 中央目录损坏');
      }
      const flags = view.getUint16(offset + 8, true);
      if ((flags & 1) !== 0) {
        throw new Error('不支持加密的 ZIP 条目');
      }
      const compressed = view.getUint32(offset + 20, true);
      const uncompressed = view.getUint32(offset + 24, true);
      const nameLength = view.getUint16(offset + 28, true);
      const extraLength = view.getUint16(offset + 30, true);
      const commentLength = view.getUint16(offset + 32, true);
      if (compressed === 0xffffffff || uncompressed === 0xffffffff ||
        offset + 46 + nameLength + extraLength + commentLength > content.byteLength) {
        throw new Error('不支持 ZIP64 或损坏的条目');
      }
      const bytes = new Uint8Array(content, offset + 46, nameLength);
      const name = util.TextDecoder.create().decodeToString(bytes);
      BackupService.validateEntryName(name, names);
      const externalAttrs = view.getUint32(offset + 38, true);
      const unixType = (externalAttrs >>> 16) & 0o170000;
      if (unixType === 0o120000 || unixType === 0o040000 || (externalAttrs & 0x10) !== 0) {
        throw new Error(`ZIP 包含不支持的目录或符号链接条目：${name}`);
      }
      const localOffset = view.getUint32(offset + 42, true);
      if (localOffset + 30 > content.byteLength || view.getUint32(localOffset, true) !== 0x04034b50) {
        throw new Error(`ZIP 本地文件头损坏：${name}`);
      }
      const lfhFlags = view.getUint16(localOffset + 6, true);
      if ((lfhFlags & 1) !== 0) {
        throw new Error('不支持加密的 ZIP 条目');
      }
      const lfhNameLength = view.getUint16(localOffset + 26, true);
      if (localOffset + 30 + lfhNameLength > content.byteLength) {
        throw new Error(`ZIP 本地文件头越界：${name}`);
      }
      const lfhName = util.TextDecoder.create().decodeToString(new Uint8Array(content, localOffset + 30, lfhNameLength));
      if (lfhName !== name) {
        throw new Error(`ZIP 条目名称与本地头不一致：${name}`);
      }
      if (uncompressed > MAX_ENTRY_BYTES) {
        throw new Error(`${name} 超过单文件 5 MB 限制`);
      }
      if (uncompressed > 1024 && (compressed === 0 || uncompressed / Math.max(1, compressed) > MAX_RATIO)) {
        throw new Error(`${name} 的压缩比异常`);
      }
      total += uncompressed;
      if (total > MAX_TOTAL_BYTES) {
        throw new Error('ZIP 解压后总大小超过 20 MB 限制');
      }
      const entry = new ZipEntry();
      entry.name = name;
      entry.compressedSize = compressed;
      entry.uncompressedSize = uncompressed;
      entries.push(entry);
      names.push(name);
      offset += 46 + nameLength + extraLength + commentLength;
    }
    return entries;
  }

  private static validateEntryName(name: string, existing: string[]): void {
    if (!/^[A-Za-z0-9._-]+$/.test(name) || name === '.' || name === '..' || name.indexOf('..') >= 0) {
      throw new Error('ZIP 包含目录、穿越路径或非法文件名');
    }
    if (existing.indexOf(name) >= 0) {
      throw new Error(`ZIP 包含重复条目：${name}`);
    }
    if (name !== 'manifest.json' && name !== 'jw-profile.json' && name !== 'reminder-state.json' &&
      !FILE_KEYS[name] && !BackupService.isSessionFile(name)) {
      throw new Error(`ZIP 包含白名单外文件：${name}`);
    }
  }

  private static isSessionFile(name: string): boolean {
    return SESSION_FILES.indexOf(name) >= 0 || name.endsWith('-credentials.json');
  }

  private static readonly PRESERVE_MAP_KEYS: string[] = ['courseSignatures', 'courseFullSyncedAt', 'knownIds'];

  static validateManifest(text: string): void {
    let parsed: Object;
    try {
      parsed = JSON.parse(text) as Object;
    } catch (_) {
      throw new Error('manifest.json 不是有效 JSON');
    }
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw new Error('manifest.json 格式无效');
    }
    const root = parsed as Record<string, Object | null>;
    const raw = root.schemaVersion ?? root.SchemaVersion;
    if (raw === undefined || raw === null) {
      throw new Error('manifest.json 缺少 schemaVersion');
    }
    if (typeof raw === 'boolean' || (typeof raw === 'string' && raw.trim().length === 0)) {
      throw new Error(`不支持的备份 manifest 版本（schemaVersion=${raw}）`);
    }
    const version = Number(raw);
    if (!Number.isInteger(version) || version < 1 || version > 1) {
      throw new Error(`不支持的备份 manifest 版本（schemaVersion=${raw}）`);
    }
  }

  static normalizeBackupJson(name: string, text: string): string {
    let parsed: Object;
    try {
      parsed = JSON.parse(text) as Object;
    } catch (_) {
      throw new Error(`${name} 不是有效 JSON`);
    }
    BackupService.validateSchema(parsed, name);
    if (name === 'todos.json') {
      const root = BackupService.normalizeJson(parsed) as Record<string, Object | null>;
      let items: Object[] = [];
      if (Array.isArray(root.items)) {
        items = root.items as Object[];
      } else {
        for (const key of ['homework', 'chaoxing', 'pigai', 'announcements']) {
          const value = root[key];
          if (Array.isArray(value)) {
            items = items.concat(value as Object[]);
          }
        }
      }
      const emptySignatures: Record<string, string> = {};
      const emptyTimes: Record<string, number> = {};
      const cache: Record<string, Object | null> = {
        'schemaVersion': root.schemaVersion ?? 1,
        'items': items,
        'courses': root.courses ?? root.chaoxingCourses ?? [],
        'syncedAt': root.syncedAt ?? 0,
        'knownHomeworkIds': root.knownHomeworkIds ?? [],
        'courseSignatures': root.courseSignatures ?? emptySignatures,
        'courseFullSyncedAt': root.courseFullSyncedAt ?? emptyTimes
      };
      return JSON.stringify(cache);
    }
    if (name === 'manual-todos.json') {
      const normalized = BackupService.normalizeJson(parsed);
      if (Array.isArray(normalized)) {
        return JSON.stringify(normalized);
      }
      const root = normalized as Record<string, Object | null>;
      return JSON.stringify(root.items ?? []);
    }
    return JSON.stringify(BackupService.normalizeJson(parsed));
  }

  private static validateSchema(value: Object, name: string): void {
    if (value === null || typeof value !== 'object' || Array.isArray(value)) {
      return;
    }
    const root = value as Record<string, Object | null>;
    const raw = root.schemaVersion ?? root.SchemaVersion;
    if (raw !== undefined && Number(raw) > 1) {
      throw new Error(`${name} 的 SchemaVersion=${Number(raw)} 高于当前版本，已拒绝覆盖`);
    }
  }

  private static normalizeJson(value: Object | null, key: string = '', preserveChildKeys: boolean = false): Object | null {
    if (Array.isArray(value)) {
      return (value as Object[]).map((item: Object): Object | null =>
        BackupService.normalizeJson(item, key, preserveChildKeys));
    }
    if (value !== null && typeof value === 'object') {
      const result: Record<string, Object | null> = {};
      const source = value as Record<string, Object | null>;
      for (const original of Object.keys(source)) {
        const normalizedKey = preserveChildKeys ? original : BackupService.normalizeKey(original);
        const childPreserve = BackupService.PRESERVE_MAP_KEYS.indexOf(normalizedKey) >= 0;
        result[normalizedKey] = BackupService.normalizeJson(source[original], normalizedKey, childPreserve);
      }
      return result;
    }
    if (typeof value !== 'string') {
      return value;
    }
    const text = value as string;
    if (key === 'remainingAtSync') {
      return BackupService.parseTimeSpan(text);
    }
    if (key === 'termStartDate') {
      return text.length >= 10 ? text.substring(0, 10) : text;
    }
    if (key === 'startTime' || key === 'endTime') {
      const match = /^(\d{1,2}):(\d{2})(?::\d{2})?$/.exec(text.trim());
      return match ? `${match[1].padStart(2, '0')}:${match[2]}` : text;
    }
    if (key === 'weekParity' || key === 'kind' || key === 'status' || key === 'priority') {
      return BackupService.enumValue(key, text);
    }
    if (['deadlineAnchor', 'dueAt', 'publishedAt', 'remindAt', 'startAt', 'endAt', 'syncedAt', 'recordedAt'].indexOf(key) >= 0) {
      return BackupService.parseTimestamp(text);
    }
    return value;
  }

  private static normalizeKey(key: string): string {
    if (key === 'ID') {
      return 'id';
    }
    return key.length > 0 ? `${key.charAt(0).toLowerCase()}${key.substring(1)}` : key;
  }

  private static enumValue(key: string, value: string): Object {
    if (key === 'weekParity') {
      return value === 'Odd' ? 1 : value === 'Even' ? 2 : 0;
    }
    if (key === 'kind') {
      return value === 'Homework' ? 0 : value === 'Announcement' ? 1 : value === 'Custom' ? 2 : value;
    }
    if (key === 'status') {
      if (value === 'Unknown') return 0;
      if (value === 'NotStarted') return 1;
      if (value === 'InProgress') return 2;
      if (value === 'Completed') return 3;
    }
    if (key === 'priority') {
      if (value === 'Low') return 0;
      if (value === 'Normal') return 1;
      if (value === 'High') return 2;
      if (value === 'Urgent') return 3;
    }
    return value;
  }

  private static parseTimestamp(value: string): number | null {
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const numeric = Number(trimmed);
    if (Number.isFinite(numeric)) {
      return numeric;
    }
    const normalized = trimmed.includes('T') ? trimmed : `${trimmed.replace(' ', 'T')}+08:00`;
    const parsed = Date.parse(normalized);
    return Number.isFinite(parsed) ? parsed : null;
  }

  private static parseTimeSpan(value: string): number | null {
    const match = /^(-)?(?:(\d+)\.)?(\d{1,2}):(\d{2}):(\d{2})(?:\.(\d{1,7}))?$/.exec(value.trim());
    if (!match) {
      const numeric = Number(value);
      return Number.isFinite(numeric) ? numeric : null;
    }
    const milliseconds = ((Number(match[2] ?? 0) * 24 + Number(match[3])) * 3600000) +
      Number(match[4]) * 60000 + Number(match[5]) * 1000 + Number(`0.${match[6] ?? 0}`) * 1000;
    return match[1] ? -milliseconds : milliseconds;
  }

  private static readFile(path: string, maxBytes: number = MAX_ZIP_BYTES): ArrayBuffer {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const size = fs.statSync(file.fd).size;
      if (size < 0 || size > maxBytes) {
        throw new Error('文件大小超过 20 MB 限制');
      }
      const result = new Uint8Array(size);
      let total = 0;
      while (total < size) {
        const toRead = Math.min(262144, size - total);
        const chunk = new ArrayBuffer(toRead);
        const bytesRead = fs.readSync(file.fd, chunk, { length: toRead });
        if (bytesRead <= 0) {
          throw new Error('读取文件数据不完整');
        }
        result.set(new Uint8Array(chunk, 0, bytesRead), total);
        total += bytesRead;
      }
      return result.buffer;
    } finally {
      fs.closeSync(file.fd);
    }
  }

  private static writeFile(path: string, content: ArrayBuffer | string): void {
    const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, content);
    } finally {
      fs.closeSync(file.fd);
    }
  }

  private static removeDirectoryRecursively(directory: string): void {
    try {
      const entries = fs.listFileSync(directory);
      for (const entry of entries) {
        const target = `${directory}/${entry}`;
        try {
          if (fs.statSync(target).isDirectory()) {
            BackupService.removeDirectoryRecursively(target);
          } else {
            fs.unlinkSync(target);
          }
        } catch (_) {
        }
      }
    } catch (_) {
    }
    BackupService.removeFile(directory);
  }

  private static removeFile(path: string): void {
    try {
      const stat = fs.statSync(path);
      if (stat.isDirectory()) {
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (_) {
    }
  }

  private static pad(value: number): string {
    return `${value}`.padStart(2, '0');
  }

  private static errorMessage(error: Object): string {
    return error instanceof Error ? error.message : '未知文件错误';
  }
}
