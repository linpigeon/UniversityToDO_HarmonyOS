import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';

export class SyncLockService {
  private directory: string = '';
  private ownerFile: string = '';
  private owner: string = '';

  private static resolveCacheDir(context: common.Context): string {
    try {
      const appContext = context.getApplicationContext();
      if (appContext && appContext.cacheDir) {
        return appContext.cacheDir;
      }
    } catch (_) {
    }
    return context.cacheDir;
  }

  static acquire(context: common.Context): SyncLockService | null {
    const lock = new SyncLockService();
    lock.directory = `${SyncLockService.resolveCacheDir(context)}/university-sync-lock`;
    lock.ownerFile = `${lock.directory}/owner`;
    lock.owner = `${Date.now()}-${Math.random()}`;
    lock.removeStale();
    let created = false;
    try {
      fs.mkdirSync(lock.directory, false);
      created = true;
      const file = fs.openSync(lock.ownerFile, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, lock.owner);
      } finally {
        fs.closeSync(file.fd);
      }
      return lock;
    } catch (_) {
      if (created) {
        lock.forceCleanup();
      }
      return null;
    }
  }

  release(): void {
    if (this.directory.length === 0) {
      return;
    }
    try {
      if (fs.readTextSync(this.ownerFile) !== this.owner) {
        return;
      }
    } catch (_) {
      return;
    }
    this.forceCleanup();
  }

  private forceCleanup(): void {
    if (this.directory.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(this.ownerFile);
    } catch (_) {
    }
    try {
      fs.rmdirSync(this.directory);
    } catch (_) {
    }
    this.directory = '';
  }

  private removeStale(): void {
    try {
      const modified = fs.statSync(this.directory).mtime;
      if (Date.now() / 1000 - modified < 180) {
        return;
      }
    } catch (_) {
      return;
    }
    try {
      fs.unlinkSync(this.ownerFile);
    } catch (_) {
    }
    try {
      fs.rmdirSync(this.directory);
    } catch (_) {
    }
  }
}
