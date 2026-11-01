import { uiMaterial } from '@kit.ArkUI';

export function glassColor(dark: boolean): string {
  return dark ? '#CC2E2E2E' : '#CCFFFFFF';
}

export function glassMaterial(dark: boolean): uiMaterial.Material {
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: glassColor(dark),
    applyShadow: true,
    interactive: true,
    lightEffect: { color: dark ? '#334C8DFF' : '#40FFFFFF' }
  });
}

export function dialogMaterial(dark: boolean): uiMaterial.Material {
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.REGULAR,
    materialColor: glassColor(dark),
    applyShadow: true,
    interactive: true,
    lightEffect: { color: dark ? '#334C8DFF' : '#40FFFFFF' }
  });
}
