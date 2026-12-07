interface ReleaseAsset { name?: string; browser_download_url?: string; }
interface Release { tag_name?: string; prerelease?: boolean; draft?: boolean; assets?: ReleaseAsset[]; }
export class GitCodeUpdate { version: string = ''; url: string = ''; name: string = ''; }
export const GITCODE_RELEASE_PAGE: string = 'https://gitcode.com/gcw_Dt5aZ2Tj/UniversityToDO_HarmonyOS/releases';

export function compareVersions(a: string, b: string): number {
  const parse = (value: string): number[] => {
    const m = /^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\.(\d+))?$/i.exec(value.trim());
    if (!m) return [];
    return [Number(m[1]), Number(m[2] ?? 0), Number(m[3] ?? 0), Number(m[4] ?? 0)];
  };
  const left = parse(a), right = parse(b);
  if (left.length === 0 || right.length === 0) return -1;
  for (let i = 0; i < 4; i++) if (left[i] !== right[i]) return left[i] > right[i] ? 1 : -1;
  return 0;
}

export function parseGitCodeRelease(json: string, current: string): GitCodeUpdate | null {
  const release = JSON.parse(json) as Release;
  if (!release || typeof release !== 'object' || !Array.isArray(release.assets)) throw new Error('GitCode 版本数据格式无效');
  if (release.draft || release.prerelease || !release.tag_name || compareVersions(release.tag_name, current) <= 0) return null;
  const asset = release.assets.find((item: ReleaseAsset) => typeof item.name === 'string' && /\.hap$/i.test(item.name));
  if (!asset) return null;
  const url = asset.browser_download_url ?? '';
  if (!url.startsWith('https://gitcode.com/gcw_Dt5aZ2Tj/UniversityToDO_HarmonyOS/releases/download/') ||
    url.indexOf('..') >= 0 || /[\s?#]/.test(url) || !/\.hap$/i.test(url)) {
    throw new Error('更新包下载地址不受信任');
  }
  const result = new GitCodeUpdate(); result.version = release.tag_name.replace(/^v/i, ''); result.url = url; result.name = asset.name ?? '';
  return result;
}
