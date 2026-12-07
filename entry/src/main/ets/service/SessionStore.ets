import { SecureStringStore } from './CredentialStore';
import { util } from '@kit.ArkTS';

export interface SessionStorage {
  read(alias: string): Promise<Uint8Array | null>;
  write(alias: string, secret: Uint8Array): Promise<void>;
  remove(alias: string): Promise<void>;
}

class SessionManifest {
  version: number = 2;
  generation: string = '';
  chunks: number = 0;
  bytes: number = 0;
}

export class SessionStore implements SecureStringStore {
  static readonly CHUNK_BYTES: number = 1024;
  static readonly MAX_BYTES: number = 65536;
  static readonly MAX_CHUNKS: number = 64;

  private storage: SessionStorage;
  private generationCounter: number = 0;

  constructor(storage: SessionStorage) {
    this.storage = storage;
  }

  async read(source: string): Promise<string> {
    const manifest = await this.readManifest(source);
    if (manifest !== null) {
      return this.readChunks(source, manifest);
    }
    const legacy = await this.storage.read(this.legacyAlias(source));
    return legacy === null ? '' : this.decode(legacy);
  }

  async write(source: string, cookie: string): Promise<void> {
    const bytes = this.encode(cookie);
    if (bytes.length === 0) {
      await this.remove(source);
      return;
    }
    if (bytes.length > SessionStore.MAX_BYTES) {
      throw new Error(`会话数据过大（${bytes.length} 字节），无法保存`);
    }
    const count = Math.ceil(bytes.length / SessionStore.CHUNK_BYTES);
    if (count > SessionStore.MAX_CHUNKS) {
      throw new Error(`会话数据分段过多（${count} 段），无法保存`);
    }
    const generation = this.nextGeneration();
    const previous = await this.previousManifest(source);
    const chunkAliases: string[] = [];
    for (let index = 0; index < count; index++) {
      const start = index * SessionStore.CHUNK_BYTES;
      const end = Math.min(start + SessionStore.CHUNK_BYTES, bytes.length);
      const alias = this.chunkAlias(source, generation, index);
      chunkAliases.push(alias);
      try {
        await this.storage.write(alias, bytes.slice(start, end));
      } catch (error) {
        await this.removeQuietly(chunkAliases);
        throw new Error(`会话保存失败（第 ${index + 1}/${count} 段写入失败），已保留原有登录状态`);
      }
    }
    const manifest = new SessionManifest();
    manifest.generation = generation;
    manifest.chunks = count;
    manifest.bytes = bytes.length;
    try {
      await this.storage.write(this.manifestAlias(source), this.encode(JSON.stringify(manifest)));
    } catch (error) {
      await this.removeQuietly(chunkAliases);
      throw new Error('会话保存失败（清单更新失败），已保留原有登录状态');
    }
    await this.cleanup(source, previous, generation);
  }

  async remove(source: string): Promise<void> {
    const manifest = await this.previousManifest(source);
    let failure: Error | null = null;
    if (manifest !== null) {
      for (let index = 0; index < manifest.chunks; index++) {
        try {
          await this.storage.remove(this.chunkAlias(source, manifest.generation, index));
        } catch (error) {
          if (failure === null) {
            failure = error as Error;
          }
        }
      }
    }
    if (failure === null) {
      for (const alias of [this.manifestAlias(source), this.legacyAlias(source)]) {
        try {
          await this.storage.remove(alias);
        } catch (error) {
          if (failure === null) {
            failure = error as Error;
          }
        }
      }
    }
    if (failure !== null) {
      throw new Error(`会话删除失败：${failure.message}`);
    }
  }

  private async readManifest(source: string): Promise<SessionManifest | null> {
    const raw = await this.storage.read(this.manifestAlias(source));
    if (raw === null) {
      return null;
    }
    try {
      const record = JSON.parse(this.decode(raw)) as SessionManifest;
      if (record.version === 2 && record.generation.length > 0 &&
        record.chunks >= 1 && record.chunks <= SessionStore.MAX_CHUNKS &&
        record.bytes >= 1 && record.bytes <= SessionStore.MAX_BYTES) {
        return record;
      }
    } catch (_) {
    }
    throw new Error('会话数据损坏，请重新登录');
  }

  private async previousManifest(source: string): Promise<SessionManifest | null> {
    try {
      return await this.readManifest(source);
    } catch (_) {
      return null;
    }
  }

  private async readChunks(source: string, manifest: SessionManifest): Promise<string> {
    const parts: Uint8Array[] = [];
    let total = 0;
    for (let index = 0; index < manifest.chunks; index++) {
      const part = await this.storage.read(this.chunkAlias(source, manifest.generation, index));
      if (part === null || part.length === 0) {
        throw new Error(`会话数据不完整（缺少第 ${index + 1}/${manifest.chunks} 段），请重新登录`);
      }
      parts.push(part);
      total += part.length;
    }
    if (total !== manifest.bytes) {
      throw new Error('会话数据损坏，请重新登录');
    }
    const merged = new Uint8Array(total);
    let offset = 0;
    for (const part of parts) {
      merged.set(part, offset);
      offset += part.length;
    }
    return this.decode(merged);
  }

  private async cleanup(source: string, previous: SessionManifest | null, activeGeneration: string): Promise<void> {
    const stale: string[] = [this.legacyAlias(source)];
    if (previous !== null && previous.generation !== activeGeneration) {
      for (let index = 0; index < previous.chunks; index++) {
        stale.push(this.chunkAlias(source, previous.generation, index));
      }
    }
    await this.removeQuietly(stale);
  }

  private async removeQuietly(aliases: string[]): Promise<void> {
    for (const alias of aliases) {
      try {
        await this.storage.remove(alias);
      } catch (_) {
      }
    }
  }

  private nextGeneration(): string {
    this.generationCounter++;
    return `${Date.now()}_${this.generationCounter}_${Math.floor(Math.random() * 100000)}`;
  }

  private manifestAlias(source: string): string {
    return `university_todos_session_${source}_manifest`;
  }

  private legacyAlias(source: string): string {
    return `university_todos_session_${source}`;
  }

  private chunkAlias(source: string, generation: string, index: number): string {
    return `university_todos_session_${source}_${generation}_${index}`;
  }

  private encode(value: string): Uint8Array {
    return new util.TextEncoder().encodeInto(value);
  }

  private decode(value: Uint8Array): string {
    return new util.TextDecoder('utf-8').decodeToString(value);
  }
}
