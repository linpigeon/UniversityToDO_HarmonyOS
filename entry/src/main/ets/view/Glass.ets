import { uiMaterial } from '@kit.ArkUI';
import { TodoColors } from './Theme';

export function glassColor(dark: boolean): string {
  return dark ? '#DE101624' : '#DEFFFFFF';
}

const LIGHT_GLASS: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#D9FFFFFF',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#CCFFFFFF' }
});

const DARK_GLASS: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#D90E1422',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#9964A2FF' }
});

const LIGHT_ACTION: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#E3EBF3FC',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#AAFFFFFF' }
});

const DARK_ACTION: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#E3182032',
  applyShadow: false,
  interactive: true,
  lightEffect: { color: '#805291FF' }
});

const LIGHT_NAV: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#DEFFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#E6FFFFFF' }
});

const DARK_NAV: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#DE101624',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#A66AA6FF' }
});

const LIGHT_SHEET: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THICK,
  materialColor: '#F0F4F7FC',
  applyShadow: true,
  interactive: false,
  lightEffect: { color: '#88FFFFFF' }
});

const DARK_SHEET: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THICK,
  materialColor: '#F0101522',
  applyShadow: true,
  interactive: false,
  lightEffect: { color: '#665291FF' }
});

const LIGHT_DIALOG: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#F0FFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#40FFFFFF' }
});

const DARK_DIALOG: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.REGULAR,
  materialColor: '#F01A202E',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#335291FF' }
});

const LIGHT_FLOATING_TAB: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#DEFFFFFF',
  applyShadow: true,
  interactive: true,
  lightEffect: { color: '#F2FFFFFF' }
});

const DARK_FLOATING_TAB: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
  style: uiMaterial.ImmersiveStyle.THIN,
  materialColor: '#DE101624',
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
    return dark ? '#D90E1422' : '#D9FFFFFF';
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
    return dark ? '#DE101624' : '#DEFFFFFF';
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
    return dark ? '#F0101522' : '#F0F4F7FC';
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
    return dark ? '#E31A2133' : '#E3F4F7FC';
  }
  return dark ? TodoColors.surfaceSubDark : TodoColors.surfaceSub;
}

export function controlBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#E3182032' : '#E3FFFFFF';
  }
  return dark ? TodoColors.surfaceSubDark : TodoColors.surfaceSub;
}

export function softAccentGlassBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#EB18273D' : '#EBECF3FF';
  }
  return dark ? '#1E2C42' : '#E8EFFB';
}

export function toastGlassBg(dark: boolean, immersive: boolean): string {
  if (immersive) {
    return dark ? '#EB182032' : '#EB182032';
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
