import { common } from '@kit.AbilityKit';
import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../viewmodel/AppStore';

const TAG: string = 'UniversitySync';
const MAX_RUN_MS: number = 110000;

export default class BackgroundSyncAbility extends WorkSchedulerExtensionAbility {
  private timerId: number = -1;
  private finished: boolean = false;

  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(0x0000, TAG, 'Background sync started');
    const store = new AppStore();
    this.finished = false;
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    const finish = (): void => {
      if (this.finished) {
        return;
      }
      this.finished = true;
      try {
        workScheduler.stopWork(work);
      } catch (_) {
      }
    };
    this.timerId = setTimeout(finish, MAX_RUN_MS);
    store.initializeBackground(this.context).then(() => {
      hilog.info(0x0000, TAG, 'Background sync completed');
    }).catch((error: Error) => {
      hilog.error(0x0000, TAG, `Background sync failed: ${error.message}`);
    }).finally(() => {
      if (this.timerId >= 0) {
        clearTimeout(this.timerId);
        this.timerId = -1;
      }
      finish();
    });
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    this.finished = true;
    hilog.info(0x0000, TAG, 'Background sync stopped');
  }
}
