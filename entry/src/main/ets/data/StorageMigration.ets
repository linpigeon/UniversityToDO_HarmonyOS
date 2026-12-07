export interface AtomicKeyValue {
  begin(): void;
  get(key: string): string;
  put(key: string, value: string): void;
  remove(key: string): void;
  commit(): void;
  rollback(): void;
}
export const MIGRATION_MARKER: string = '__migrated_v1';
export const LEGACY_KEYS: string[] = ['settings', 'local_state', 'manual_todos', 'sync_cache', 'schedule',
  'electricity', 'exams', 'grades', 'water', 'electricity_reminder', 'reminder_state',
  'identity_jw', 'identity_ykt', 'identity_chaoxing', 'identity_pigai', 'onboarding_state'];
export function migrateLegacy(store: AtomicKeyValue, readLegacy: (key: string) => string): void {
  store.begin();
  try {
    if (store.get(MIGRATION_MARKER) !== '1') {
      for (const key of LEGACY_KEYS) {
        const legacy = readLegacy(key);
        if (legacy.length > 0 && store.get(key).length === 0) store.put(key, legacy);
      }
      store.put(MIGRATION_MARKER, '1');
    }
    store.commit();
  } catch (error) {
    store.rollback();
    throw new Error((error as Error).message);
  }
}
export const RESTORE_EPOCH: string = '__restore_epoch';
export function putIfCurrent(store: AtomicKeyValue, key: string, value: string, expectedEpoch: string): boolean {
  store.begin();
  try {
    if (store.get(RESTORE_EPOCH) !== expectedEpoch) { store.rollback(); return false; }
    store.put(key, value);
    store.commit();
    return true;
  } catch (error) {
    store.rollback();
    throw new Error((error as Error).message);
  }
}
