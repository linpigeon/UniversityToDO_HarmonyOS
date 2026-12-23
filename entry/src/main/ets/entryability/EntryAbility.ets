import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { pushTokenHub } from '../service/PushTokenHub';
import { WidgetNavigation } from '../service/WidgetNavigation';
import { watchSyncService } from '../service/WatchSyncService';
import { applySystemBars, notifyColorModeChanged } from '../service/SystemBars';
import { notifyForeground } from '../service/AppLifecycle';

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
    let target = '';
    const params = want.parameters?.params;
    if (typeof params === 'string') {
      try {
        const parsed = JSON.parse(params) as Record<string, Object>;
        if (typeof parsed.target === 'string') {
          target = parsed.target;
        }
      } catch {
      }
    } else if (params !== null && params !== undefined && typeof params === 'object') {
      const record = params as Record<string, Object>;
      if (typeof record.target === 'string') {
        target = record.target;
      }
    }
    if (target.length === 0) {
      const fallback = want.parameters?.target;
      if (typeof fallback === 'string') {
        target = fallback;
      }
    }
    if (target.length > 0) {
      WidgetNavigation.open(target);
    }
  }

  onForeground(): void {
    notifyForeground();
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const mode = newConfig.colorMode ?? this.context.config.colorMode;
    const dark = mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    notifyColorModeChanged(dark);
    applySystemBars(this.context, dark).catch(() => {});
  }

  onDestroy(): void {
    pushTokenHub.stop();
    watchSyncService.shutdown().catch(() => {});
    hilog.info(0x0000, 'UniversityTodos', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    applySystemBars(this.context,
      this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK).catch(() => {});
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
