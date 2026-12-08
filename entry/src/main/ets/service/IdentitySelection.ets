export function selectIdentityName(custom: string, names: Record<string, string>, sessions: Record<string, boolean>): string {
  if (custom.trim()) return custom.trim();
  for (const source of ['jw', 'ykt', 'chaoxing', 'pigai']) {
    const name = (names[source] ?? '').trim();
    if (name && (source === 'jw' || sessions[source] === true)) return name;
  }
  return 'UniversityToDo';
}
