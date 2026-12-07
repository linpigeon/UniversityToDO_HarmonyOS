export interface SecureStringStore {
  read(alias: string): Promise<string>;
  write(alias: string, value: string): Promise<void>;
  remove(alias: string): Promise<void>;
}
export class PlatformCredential {
  account: string = '';
  password: string = '';
}
export class CredentialStore {
  private store: SecureStringStore;
  constructor(store: SecureStringStore) { this.store = store; }
  private alias(source: string): string {
    if (source !== 'ykt' && source !== 'chaoxing' && source !== 'pigai' && source !== 'jw' && source !== 'water') {
      throw new Error('该平台不支持保存账密');
    }
    return `credential_${source}`;
  }
  async read(source: string): Promise<PlatformCredential | null> {
    const raw = await this.store.read(this.alias(source));
    if (raw.length === 0) return null;
    try {
      const parsed = JSON.parse(raw) as PlatformCredential;
      if (!parsed || typeof parsed.account !== 'string' || !parsed.account.trim() ||
        typeof parsed.password !== 'string' || !parsed.password) throw new Error('invalid');
      return parsed;
    } catch (_) { throw new Error('保存的账密已损坏，请重新保存'); }
  }
  async save(source: string, account: string, password: string): Promise<void> {
    const alias = this.alias(source);
    if (!account.trim() || !password) throw new Error('账号和密码不能为空');
    const value = new PlatformCredential(); value.account = account.trim(); value.password = password;
    await this.store.write(alias, JSON.stringify(value));
  }
  async remove(source: string): Promise<void> { await this.store.remove(this.alias(source)); }
}
