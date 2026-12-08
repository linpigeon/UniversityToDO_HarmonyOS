import { workScheduler } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WORK_ID: number = 3214;
const MIN_INTERVAL_MINUTES: number = 20;
const TAG: string = 'UniversitySync';

export class BackgroundSyncService {
  static async configure(minutes: number): Promise<string> {
    const work: workScheduler.WorkInfo = {
      workId: WORK_ID,
      bundleName: 'com.example.universityreminder.merged',
      abilityName: 'BackgroundSyncAbility',
      isPersisted: true,
      isRepeat: true,
      repeatCycleTime: Math.max(MIN_INTERVAL_MINUTES, minutes) * 60000,
      networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY
    };
    if (minutes <= 0) {
      try {
        workScheduler.stopWork(work, true);
      } catch (_) {
      }
      return '后台同步已关闭';
    }
    const status = `后台同步：每 ${Math.max(MIN_INTERVAL_MINUTES, minutes)} 分钟由系统调度`;
    try {
      workScheduler.startWork(work);
      hilog.info(0x0000, TAG, 'Background sync registered');
      return status;
    } catch (_) {
      try {
        workScheduler.stopWork(work, true);
        workScheduler.startWork(work);
        hilog.info(0x0000, TAG, 'Background sync registered again');
        return status;
      } catch (error) {
        hilog.error(0x0000, TAG, `Background sync registration failed: ${(error as Error).message}`);
        return `后台同步注册失败：${(error as Error).message}`;
      }
    }
  }
}
