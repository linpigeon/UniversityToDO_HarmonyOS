import { common, bundleManager, wantConstant } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { updateManager } from '@kit.AppGalleryKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { normalizeUpdateSource } from '../model/AppSettings';
import { NetworkClient } from './NetworkClient';
import {
  compareVersions,
  GITEA_RELEASE_API,
  GitCodeUpdate,
  GITHUB_RELEASE_API,
  parseReleaseListForHap
} from './UpdateMetadata';

export class UpdateChoice {
  source: string = ''; version: string = ''; url: string = ''; note: string = '';
}

class SourceFetchOutcome {
  source: string = '';
  update: GitCodeUpdate | null = null;
  errorMessage: string = '';
}

async function fetchReleaseSource(
  source: string,
  apiUrl: string,
  referer: string,
  currentVersion: string
): Promise<SourceFetchOutcome> {
  const out = new SourceFetchOutcome();
  out.source = source;
  try {
    const json = await NetworkClient.get(apiUrl, '', referer);
    out.update = parseReleaseListForHap(json, currentVersion, source);
  } catch (error) {
    out.errorMessage = error instanceof Error ? error.message : String(error);
  }
  return out;
}

export async function checkAppUpdate(
  context: common.UIAbilityContext,
  preferredSource: string = 'auto'
): Promise<UpdateChoice> {
  let marketChecked = false;
  try {
    const result = await updateManager.checkAppUpdate(context);
    marketChecked = true;
    if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
      const choice = new UpdateChoice();
      choice.source = 'market';
      choice.version = result.versionName ?? '';
      return choice;
    }
  } catch (_) {}

  let currentVersion = '';
  try {
    const self = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    currentVersion = self.versionName;
  } catch (error) {
    if (marketChecked) {
      return new UpdateChoice();
    }
    throw new Error(`两个更新渠道均暂不可用：${(error as Error).message}`);
  }

  const mode = normalizeUpdateSource(preferredSource);
  const outcomes: SourceFetchOutcome[] = [];
  if (mode === 'gitea') {
    outcomes.push(await fetchReleaseSource('gitea', GITEA_RELEASE_API, 'https://git.pigeon-lin.top/', currentVersion));
  } else if (mode === 'github') {
    outcomes.push(await fetchReleaseSource('github', GITHUB_RELEASE_API, 'https://github.com/', currentVersion));
  } else {
    const settled = await Promise.all([
      fetchReleaseSource('gitea', GITEA_RELEASE_API, 'https://git.pigeon-lin.top/', currentVersion),
      fetchReleaseSource('github', GITHUB_RELEASE_API, 'https://github.com/', currentVersion)
    ]);
    outcomes.push(settled[0]);
    outcomes.push(settled[1]);
  }

  let bestOutcome: SourceFetchOutcome | null = null;
  let anySuccess = false;
  const errors: string[] = [];

  for (const out of outcomes) {
    if (out.errorMessage.length > 0) {
      errors.push(`${out.source}: ${out.errorMessage}`);
      continue;
    }
    anySuccess = true;
    if (out.update !== null) {
      if (bestOutcome === null || bestOutcome.update === null ||
        compareVersions(out.update.version, bestOutcome.update.version) > 0) {
        bestOutcome = out;
      }
    }
  }

  if (bestOutcome !== null && bestOutcome.update !== null) {
    const choice = new UpdateChoice();
    choice.source = bestOutcome.source;
    choice.version = bestOutcome.update.version;
    choice.url = bestOutcome.update.url;
    return choice;
  }

  if (anySuccess) {
    const choice = new UpdateChoice();
    if (!marketChecked) {
      const label = mode === 'gitea' ? 'Gitea 镜像' : (mode === 'github' ? 'GitHub' : 'Gitea/GitHub');
      choice.note = `应用市场暂不可用；${label} 没有可用的新版本`;
    }
    return choice;
  }

  if (marketChecked) {
    return new UpdateChoice();
  }
  throw new Error(`两个更新渠道均暂不可用：${errors.join('；')}`);
}

export async function showMarketUpdate(context: common.UIAbilityContext): Promise<void> {
  const result = await updateManager.showUpdateDialog(context);
  if (result !== updateManager.ShowUpdateResultCode.SHOW_DIALOG_SUCCESS) throw new Error('无法打开应用市场更新窗口');
}

export async function downloadGitCodeUpdate(context: common.UIAbilityContext, url: string): Promise<string> {
  const path = `${context.cacheDir}/university-update-${Date.now()}.hap`;
  const task = await request.downloadFile(context, { url: url, filePath: path, title: 'UniversityToDo 更新', background: true });
  return new Promise<string>((resolve: (value: string) => void, reject: (reason: Error) => void) => {
    let settled = false;
    const finishReject = (reason: Error): void => {
      if (settled) return;
      settled = true;
      try { fs.unlinkSync(path); } catch (_) {}
      reject(reason);
    };
    task.on('complete', (): void => {
      if (settled) return;
      settled = true;
      try {
        if (!fs.accessSync(path)) {
          throw new Error('下载的更新包不存在');
        }
        const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
        try {
          const header = new ArrayBuffer(4);
          const bytesRead = fs.readSync(file.fd, header);
          const bytes = new Uint8Array(header);
          if (bytesRead < 4 || bytes[0] !== 0x50 || bytes[1] !== 0x4B || bytes[2] !== 0x03 || bytes[3] !== 0x04) {
            throw new Error('下载的更新包格式无效');
          }
        } finally {
          fs.closeSync(file.fd);
        }
        resolve(path);
      } catch (error) {
        try { fs.unlinkSync(path); } catch (_) {}
        reject(error instanceof Error ? error : new Error('下载的更新包校验失败'));
      }
    });
    task.on('fail', (code: number): void => finishReject(new Error(`下载更新失败（${code}）`)));
    task.on('remove', (): void => finishReject(new Error('下载已取消')));
  });
}

export async function openDownloadedUpdate(context: common.UIAbilityContext, path: string): Promise<void> {
  await context.startAbility({ action: 'ohos.want.action.viewData', uri: fileUri.getUriFromPath(path),
    type: 'openharmony.hap', flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION });
}
