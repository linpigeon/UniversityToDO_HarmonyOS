export class VisibleListCache<T> {
  private version: number = -1;
  private value: T[] = [];
  private counts: Map<string, number> = new Map();

  items(version: number, load: () => T[], label: (item: T) => string): T[] {
    if (this.version !== version) {
      const value = load();
      const counts: Map<string, number> = new Map();
      for (const item of value) {
        const group = label(item);
        if (group.length > 0) counts.set(group, (counts.get(group) ?? 0) + 1);
      }
      this.value = value;
      this.counts = counts;
      this.version = version;
    }
    return this.value;
  }

  count(label: string): number { return this.counts.get(label) ?? 0; }
}
