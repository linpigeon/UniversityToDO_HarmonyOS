import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

let colorModeListener: ((dark: boolean) => void) | null = null;

export function registerColorModeListener(listener: ((dark: boolean) => void) | null): void {
  colorModeListener = listener;
}

export function notifyColorModeChanged(dark: boolean): void {
  if (colorModeListener !== null) {
    colorModeListener(dark);
  }
}

export function applyAppColorMode(context: common.UIAbilityContext, themeModeIndex: number): void {
  try {
    const appCtx = context.getApplicationContext();
    if (themeModeIndex === 0) {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } else if (themeModeIndex === 1) {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } else {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    }
  } catch (_) {}
}

export class SystemBarInsets {
  top: number = 0;
  bottom: number = 0;
}

export async function applySystemBars(context: common.UIAbilityContext, dark: boolean): Promise<SystemBarInsets> {
  const target = await window.getLastWindow(context);
  await target.setWindowLayoutFullScreen(true);
  await target.setWindowSystemBarProperties({
    statusBarColor: '#00000000',
    navigationBarColor: '#00000000',
    statusBarContentColor: dark ? '#FFFFFF' : '#000000',
    navigationBarContentColor: dark ? '#FFFFFF' : '#000000'
  });
  const insets = new SystemBarInsets();
  try {
    const system = target.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
    insets.top = px2vp(system.topRect.height);
    insets.bottom = px2vp(system.bottomRect.height);
  } catch (_) {}
  try {
    const indicator = target.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
    insets.bottom = Math.max(insets.bottom, px2vp(indicator.bottomRect.height));
  } catch (_) {}
  return insets;
}
