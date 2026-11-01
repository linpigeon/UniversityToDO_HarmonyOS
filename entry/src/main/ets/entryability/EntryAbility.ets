import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { pushTokenHub } from '../service/PushTokenHub';
import { WidgetNavigation } from '../service/WidgetNavigation';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'UniversityTodos', 'Ability onCreate');
    pushTokenHub.start(this);
    this.openWidgetTarget(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.openWidgetTarget(want);
  }

  private openWidgetTarget(want: Want): void {
    const target = want.parameters?.target;
    if (typeof target === 'string') {
      WidgetNavigation.open(target);
    }
  }

  onDestroy(): void {
    pushTokenHub.stop();
    hilog.info(0x0000, 'UniversityTodos', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'UniversityTodos', 'Failed to load content: %{public}s', JSON.stringify(err));
      }
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, 'UniversityTodos', 'Window stage destroyed');
  }
}
