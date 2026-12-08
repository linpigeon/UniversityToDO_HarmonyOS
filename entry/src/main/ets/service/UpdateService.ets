import { common, bundleManager, wantConstant } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { updateManager } from '@kit.AppGalleryKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { NetworkClient } from './NetworkClient';
import { GitCodeUpdate, parseGitCodeRelease } from './UpdateMetadata';

const RELEASE_API: string = 'https://api.gitcode.com/api/v5/repos/gcw_Dt5aZ2Tj/UniversityToDO_HarmonyOS/releases/latest';

export class UpdateChoice {
  source: string = ''; version: string = ''; url: string = ''; note: string = '';
}

export async function checkAppUpdate(context: common.UIAbilityContext): Promise<UpdateChoice> {
  let marketChecked = false;
  try {
    const result = await updateManager.checkAppUpdate(context);
    marketChecked = true;
    if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
      const choice = new UpdateChoice(); choice.source = 'market'; choice.version = result.versionName ?? ''; return choice;
    }
  } catch (_) {}
  try {
    const self = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    const json = await NetworkClient.get(RELEASE_API, '', 'https://gitcode.com/');
    const release: GitCodeUpdate | null = parseGitCodeRelease(json, self.versionName);
    if (release) { const choice = new UpdateChoice(); choice.source = 'gitcode'; choice.version = release.version; choice.url = release.url; return choice; }
    const choice = new UpdateChoice();
    if (!marketChecked) choice.note = '应用市场暂不可用；GitCode 没有可用的新版本';
    return choice;
  } catch (error) {
    if (marketChecked) return new UpdateChoice();
    throw new Error(`两个更新渠道均暂不可用：${(error as Error).message}`);
  }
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
