require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const mockStorageState = {
  files: new Map(),
  dirs: new Map(),
  failWriteOwner: false
};
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.CoreFileKit') {
    return {
      fileIo: {
        OpenMode: { READ_WRITE: 1, CREATE: 2, TRUNC: 4, READ_ONLY: 8 },
        mkdirSync: (dir) => {
          if (mockStorageState.dirs.has(dir)) {
            const err = new Error('EEXIST');
            err.code = 'EEXIST';
            throw err;
          }
          mockStorageState.dirs.set(dir, Math.floor(Date.now() / 1000));
        },
        openSync: (filePath, mode) => {
          if (mockStorageState.failWriteOwner && (mode & 2)) {
            throw new Error('disk full');
          }
          return { fd: filePath };
        },
        writeSync: (fd, text) => { mockStorageState.files.set(fd, String(text)); },
        closeSync: () => {},
        readTextSync: (filePath) => {
          if (!mockStorageState.files.has(filePath)) throw new Error('ENOENT');
          return mockStorageState.files.get(filePath);
        },
        unlinkSync: (filePath) => {
          if (!mockStorageState.files.has(filePath)) throw new Error('ENOENT');
          mockStorageState.files.delete(filePath);
        },
        rmdirSync: (dir) => {
          if (!mockStorageState.dirs.has(dir)) throw new Error('ENOENT');
          mockStorageState.dirs.delete(dir);
        },
        statSync: (dir) => {
          if (!mockStorageState.dirs.has(dir)) throw new Error('ENOENT');
          return { mtime: mockStorageState.dirs.get(dir) };
        }
      }
    };
  }
  if (name === '@kit.ArkTS') {
    return {
      util: {
        TextEncoder: class { encodeInto(value) { return new TextEncoder().encode(value); } },
        TextDecoder: class { decodeToString(value) { return new TextDecoder().decode(value); } }
      }
    };
  }
  if (name === '@ohos.zlib') return {};
  if (name.startsWith('@kit.')) return {};
  return original.call(this, name, ...args);
};

const { SyncLockService } = require('../entry/src/main/ets/service/SyncLockService.ets');
const { SessionStore } = require('../entry/src/main/ets/service/SessionStore.ets');
const { BackupService } = require('../entry/src/main/ets/service/BackupService.ets');
const { parsePendingTaskPointCount } = require('../entry/src/main/ets/service/SourceParsers.ets');

// 1. SyncLockService: stale dir without ownerFile, concurrent acquire EEXIST, owner read fail
const cacheDir = path.join(os.tmpdir(), 'lock-test');
const lockDir = `${cacheDir}/university-sync-lock`;
const ctx = {
  cacheDir,
  getApplicationContext: () => ({ cacheDir })
};
mockStorageState.dirs.set(lockDir, Math.floor(Date.now() / 1000) - 200);
const acquiredAfterStale = SyncLockService.acquire(ctx);
assert.ok(acquiredAfterStale !== null);
assert.strictEqual(mockStorageState.dirs.has(lockDir), true);
const originalOwner = mockStorageState.files.get(`${lockDir}/owner`);
assert.strictEqual(SyncLockService.acquire(ctx), null);
assert.strictEqual(mockStorageState.dirs.has(lockDir), true);
assert.strictEqual(mockStorageState.files.get(`${lockDir}/owner`), originalOwner);
acquiredAfterStale.release();
assert.strictEqual(mockStorageState.dirs.has(lockDir), false);

// write failure during acquire cleans up created directory via forceCleanup
mockStorageState.failWriteOwner = true;
assert.strictEqual(SyncLockService.acquire(ctx), null);
assert.strictEqual(mockStorageState.dirs.has(lockDir), false);
mockStorageState.failWriteOwner = false;

// release when ownerFile missing does not rmdir another owner's dir
const lock1 = SyncLockService.acquire(ctx);
mockStorageState.files.delete(`${lockDir}/owner`);
lock1.release();
assert.strictEqual(mockStorageState.dirs.has(lockDir), true);

// 2. SessionStore.remove deletes chunks before manifest and preserves manifest on chunk failure
(async () => {
  const removedAliases = [];
  const data = new Map();
  let failChunk = false;
  const sessionStore = new SessionStore({
    read: async (alias) => data.get(alias) ?? null,
    write: async (alias, secret) => { data.set(alias, secret); },
    remove: async (alias) => {
      if (failChunk && /_\d+$/.test(alias)) {
        throw new Error('chunk error');
      }
      removedAliases.push(alias);
      data.delete(alias);
    }
  });
  await sessionStore.write('ykt', 'x'.repeat(2100));
  failChunk = true;
  await assert.rejects(sessionStore.remove('ykt'), /chunk error/);
  assert.ok(data.has('university_todos_session_ykt_manifest'));
  failChunk = false;
  removedAliases.length = 0;
  await sessionStore.remove('ykt');
  const manifestIndex = removedAliases.indexOf('university_todos_session_ykt_manifest');
  assert.ok(manifestIndex >= 2);
  assert.strictEqual(removedAliases.slice(0, manifestIndex).every((a) => /_\d+$/.test(a)), true);

  // 3. BackupService normalization: preserve dynamic keys, zero-pad time, parse recordedAt
  const normalizedTodos = JSON.parse(BackupService.normalizeBackupJson('todos.json', JSON.stringify({
    SchemaVersion: 1,
    Items: [],
    CourseSignatures: { CourseAlpha: 'abc', '12345': 'def' },
    CourseFullSyncedAt: { CourseAlpha: 1000 }
  })));
  assert.deepStrictEqual(normalizedTodos.courseSignatures, { CourseAlpha: 'abc', '12345': 'def' });
  assert.deepStrictEqual(normalizedTodos.courseFullSyncedAt, { CourseAlpha: 1000 });

  const normalizedSchedule = JSON.parse(BackupService.normalizeBackupJson('schedule.json', JSON.stringify({
    SchemaVersion: 1,
    Items: [{ Name: 'Math', StartTime: '8:00:00', EndTime: '9:40:00' }]
  })));
  assert.strictEqual(normalizedSchedule.items[0].startTime, '08:00');
  assert.strictEqual(normalizedSchedule.items[0].endTime, '09:40');

  const normalizedElec = JSON.parse(BackupService.normalizeBackupJson('electricity.json', JSON.stringify({
    SchemaVersion: 1,
    UsageHistory: [{ RoomVerify: 'r1', RecordedAt: '2026-11-25 08:00:00', Use: 10 }]
  })));
  assert.strictEqual(typeof normalizedElec.usageHistory[0].recordedAt, 'number');
  assert.ok(normalizedElec.usageHistory[0].recordedAt > 0);

  // 4. SourceParsers login redirect detection
  assert.throws(() => parsePendingTaskPointCount('<html><title>用户登录</title></html>'), /登录/);
  assert.throws(() => parsePendingTaskPointCount('<form action="https://passport2.chaoxing.com/login"></form>'), /登录/);
  assert.strictEqual(parsePendingTaskPointCount('<div>课程首页</div>'), 0);

  console.log('同步锁、会话分片删除、备份归一化与任务点风控校验测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
