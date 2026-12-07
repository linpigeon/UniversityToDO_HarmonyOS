interface VersionedData { schemaVersion?: number; }
export function detectFutureSchema(json: string): number {
  if (json.length === 0) return 0;
  try {
    const value = JSON.parse(json) as VersionedData;
    if (value && typeof value === 'object' && typeof value.schemaVersion === 'number' &&
      Number.isInteger(value.schemaVersion) && value.schemaVersion > 1) return value.schemaVersion;
  } catch (_) {}
  return 0;
}
