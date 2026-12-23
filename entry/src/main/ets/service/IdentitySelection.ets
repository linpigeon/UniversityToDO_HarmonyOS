export function selectIdentityName(
  custom: string,
  names: Record<string, string>,
  sessions: Record<string, boolean>,
  fallbackCloudUserId: string = ''
): string {
  if (custom.trim()) return custom.trim();
  for (const source of ['jw', 'ykt', 'chaoxing', 'pigai']) {
    const name = (names[source] ?? '').trim();
    if (name && (source === 'jw' || sessions[source] === true)) return name;
  }
  const cloudUser = fallbackCloudUserId.trim();
  if (cloudUser.length > 0) return cloudUser;
  return 'UniversityToDo';
}
