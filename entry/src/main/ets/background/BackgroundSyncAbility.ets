import { common } from '@kit.AbilityKit';
import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../viewmodel/AppStore';

const TAG: string = 'UniversitySync';
const MAX_RUN_MS: number = 110000;

export default class BackgroundSyncAbility extends WorkSchedulerExtensionAbility {
  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(0x0000, TAG, 'Background sync started');
    const store = new AppStore();
    let finished = false;
    const finish = (): void => {
      if (finished) {
        return;
      }
      finished = true;
      workScheduler.stopWork(work);
    };
    const timer = setTimeout(finish, MAX_RUN_MS);
    store.initializeBackground(this.context).then(() => {
      hilog.info(0x0000, TAG, 'Background sync completed');
    }).catch((error: Error) => {
      hilog.error(0x0000, TAG, `Background sync failed: ${error.message}`);
    }).finally(() => {
      clearTimeout(timer);
      finish();
    });
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    hilog.info(0x0000, TAG, 'Background sync stopped');
  }
}
