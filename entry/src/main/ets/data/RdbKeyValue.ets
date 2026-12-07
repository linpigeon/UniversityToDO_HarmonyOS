import { relationalStore } from '@kit.ArkData';
import { AtomicKeyValue } from './StorageMigration';
import { splitText } from './StorageChunks';

export class RdbKeyValue implements AtomicKeyValue {
  private database: relationalStore.RdbStore;
  private inTransaction: boolean = false;
  constructor(database: relationalStore.RdbStore) { this.database = database; }
  createTable(): void {
    this.database.executeSync('CREATE TABLE IF NOT EXISTS app_values (key TEXT NOT NULL, part INTEGER NOT NULL, value TEXT NOT NULL, PRIMARY KEY(key, part))');
  }
  get(key: string): string {
    const rows = this.database.querySqlSync('SELECT value FROM app_values WHERE key = ? ORDER BY part', [key]);
    const chunks: string[] = [];
    try {
      if (rows.goToFirstRow()) {
        do { chunks.push(rows.getString(rows.getColumnIndex('value'))); } while (rows.goToNextRow());
      }
      return chunks.join('');
    } finally { rows.close(); }
  }
  put(key: string, value: string): void {
    const ownsTransaction = !this.inTransaction;
    if (ownsTransaction) this.begin();
    try {
      this.database.executeSync('DELETE FROM app_values WHERE key = ?', [key]);
      const chunks = splitText(value);
      for (let i = 0; i < chunks.length; i++) {
        this.database.executeSync('INSERT INTO app_values (key, part, value) VALUES (?, ?, ?)', [key, i, chunks[i]]);
      }
      if (ownsTransaction) this.commit();
    } catch (error) {
      if (ownsTransaction) this.rollback();
      throw new Error((error as Error).message);
    }
  }
  remove(key: string): void { this.database.executeSync('DELETE FROM app_values WHERE key = ?', [key]); }
  begin(): void { this.database.beginTransaction(); this.inTransaction = true; }
  commit(): void { this.database.commit(); this.inTransaction = false; }
  rollback(): void { try { this.database.rollBack(); } catch (_) {} finally { this.inTransaction = false; } }
}
