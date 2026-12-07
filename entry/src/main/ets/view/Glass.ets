import { uiMaterial } from '@kit.ArkUI';
import { TodoColors } from './Theme';

export function glassColor(dark: boolean): string {
  return dark ? '#9E1E2433' : '#BDFFFFFF';
}

const LIGHT_GLASS: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#BDFFFFFF',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#CCFFFFFF' }
});

const DARK_GLASS: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#9E1E2433',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#9964A2FF' }
});

const LIGHT_ACTION: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#DDE5EEFA',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#AAFFFFFF' }
});

const DARK_ACTION: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#CC34425B',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#805291FF' }
});

const LIGHT_NAV: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#B8FFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#E6FFFFFF' }
});

const DARK_NAV: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#A6181E2E',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#A66AA6FF' }
});

const LIGHT_SHEET: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THICK,
  materialColor: '#EDF5F7FB',
  applyShadow: true,
  interactive: false,
  lightEffect: { color: '#88FFFFFF' }
});

const DARK_SHEET: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THICK,
  materialColor: '#EB181C26',
  applyShadow: true,
  interactive: false,
  lightEffect: { color: '#665291FF' }
});

const LIGHT_DIALOG: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#E6FFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#40FFFFFF' }
});

const DARK_DIALOG: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#E6222634',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#335291FF' }
});

const LIGHT_FLOATING_TAB: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#96FFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#F2FFFFFF' }
});

const DARK_FLOATING_TAB: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#88111626',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#8864A2FF' }
});

export function glassBlurOptions(dark: boolean): BackgroundBlurStyleOptions {
  return {
    colorMode: dark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
    adaptiveColor: AdaptiveColor.DEFAULT,
    scale: 1.0
  };
}

export function glassHighlightColor(dark: boolean, immersive: boolean): string {
  if (!immersive) {
    return '#00000000';
  }
  return dark ? '#40FFFFFF' : '#E0FFFFFF';
}

export function floatingTabMaterial(dark: boolean): uiMaterial.Material {
  return dark ? DARK_FLOATING_TAB : LIGHT_FLOATING_TAB;
}

export function glassMaterial(dark: boolean): uiMaterial.Material {
  return dark ? DARK_GLASS : LIGHT_GLASS;
}

export function actionMaterial(dark: boolean): uiMaterial.Material {
  return dark ? DARK_ACTION : LIGHT_ACTION;
}

export function dialogMaterial(dark: boolean): uiMaterial.Material {
  return dark ? DARK_DIALOG : LIGHT_DIALOG;
}

export function cardBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#400E1422' : '#40FFFFFF';
  }
  return dark ? TodoColors.surfaceDark : TodoColors.surface;
}

export function cardBlur(immersive: boolean): BlurStyle {
  return immersive ? BlurStyle.Thin : BlurStyle.NONE;
}

export function cardMaterial(_dark: boolean, _immersive: boolean): uiMaterial.Material | undefined {
  return undefined;
}

export function navBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#5E0B101C' : '#64FFFFFF';
  }
  return dark ? TodoColors.surfaceDark : TodoColors.surface;
}

export function navBlur(immersive: boolean): BlurStyle {
  return immersive ? BlurStyle.Regular : BlurStyle.NONE;
}

export function navMaterial(_dark: boolean, _immersive: boolean): uiMaterial.Material | undefined {
  return undefined;
}

export function sheetBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#AD0C111C' : '#A8F4F7FC';
  }
  return dark ? TodoColors.surfaceDark : TodoColors.surface;
}

export function sheetBlur(immersive: boolean): BlurStyle {
  return immersive ? BlurStyle.Thick : BlurStyle.NONE;
}

export function sheetMaterial(_dark: boolean, _immersive: boolean): uiMaterial.Material | undefined {
  return undefined;
}

export function subSurfaceBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#4A080C16' : '#52FFFFFF';
  }
  return dark ? TodoColors.surfaceSubDark : TodoColors.surfaceSub;
}

export function controlBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#52151C2E' : '#66FFFFFF';
  }
  return dark ? TodoColors.surfaceSubDark : TodoColors.surfaceSub;
}

export function softAccentGlassBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#5C1B3560' : '#8ADCE7FD';
  }
  return dark ? '#293549' : '#E8EFFB';
}

export function toastGlassBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#B8131826' : '#C4182032';
  }
  return dark ? TodoColors.toastBgDark : TodoColors.toastBg;
}

export function immersiveHardwareHint(): string {
  try {
    const supported = uiMaterial.isImmersiveMaterialSupported();
    return supported ? '当前设备已启用实时材质与动态模糊' : '当前设备已启用自适应实时模糊';
  } catch (_) {
    return '当前设备已启用自适应实时模糊';
  }
}

export function pageGradientColors(dark: boolean, immersive: boolean, hasWallpaper: boolean): Array<[ResourceColor, number]> {
  if (hasWallpaper) {
    return [[Color.Transparent, 0], [Color.Transparent, 1]];
  }
  if (immersive) {
    return dark
      ? [['#060D20', 0], ['#170D30', 0.48], ['#051C24', 1]]
      : [['#A8CEFF', 0], ['#D4C0FF', 0.45], ['#A5EBE1', 1]];
  }
  const solid = dark ? TodoColors.pageBgDark : TodoColors.pageBg;
  return [[solid, 0], [solid, 1]];
}
