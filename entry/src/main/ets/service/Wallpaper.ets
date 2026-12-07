export function wallpaperOverlay(dark: boolean, transparency: number): string {
  const safe = isFinite(transparency) ? Math.max(0, Math.min(100, transparency)) : 0;
  const alpha = Math.round(255 * (100 - safe) / 100).toString(16).padStart(2, '0').toUpperCase();
  return `#${alpha}${dark ? '000000' : 'FAFAFA'}`;
}
export function isWallpaperPath(path: string, filesDir: string): boolean {
  const prefix = `${filesDir}/university_wallpaper_`;
  if (!path.startsWith(prefix)) return false;
  return /^\d+$/.test(path.substring(prefix.length));
}
