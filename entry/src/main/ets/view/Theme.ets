export class TodoRadius {
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly xl: number = 20;
  static readonly pill: number = 24;
  static readonly nav: number = 28;
}

export class TodoSpacing {
  static readonly xs: number = 4;
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly xl: number = 20;
}

export class TodoColors {
  // 主色调与柔和前景
  static readonly accent: string = '#0A59F7';
  static readonly accentDark: string = '#5291FF';
  static readonly accentSoft: string = '#DCE7FD';
  static readonly accentSoftDark: string = '#1E3758';
  static readonly onAccentSoft: string = '#0A4B8F';
  static readonly onAccentSoftDark: string = '#A6D4FF';

  // 页面与表面层次
  static readonly pageBg: string = '#F1F3F5';
  static readonly pageBgDark: string = '#000000';
  static readonly background: string = '#FAF9F8';
  static readonly backgroundDark: string = '#232323';
  static readonly sidebar: string = '#F3F2F1';
  static readonly sidebarDark: string = '#282828';
  static readonly surface: string = '#FFFFFF';
  static readonly surfaceDark: string = '#1C1C1E';
  static readonly surfaceSub: string = '#F2F4F7';
  static readonly surfaceSubDark: string = '#2C2C2E';

  // 文字层级
  static readonly text: string = '#1B1B1B';
  static readonly textDark: string = '#FFFFFF';
  static readonly secondary: string = '#5C5C5C';
  static readonly secondaryDark: string = '#C8C6C4';
  static readonly tertiary: string = '#8A8886';
  static readonly tertiaryDark: string = '#8A909C';

  // 边框
  static readonly border: string = '#E3E6EE';
  static readonly borderDark: string = '#38383A';

  // 状态色
  static readonly success: string = '#0F7B0F';
  static readonly successDark: string = '#6CCB5F';
  static readonly successSoft: string = '#E5F5E5';
  static readonly successSoftDark: string = '#1D3824';
  static readonly overdue: string = '#C42B1C';
  static readonly overdueDark: string = '#FF8A94';
  static readonly overdueSoft: string = '#FDE7E9';
  static readonly overdueSoftDark: string = '#442726';
  static readonly warningBackground: string = '#FFF7E0';
  static readonly warningBackgroundDark: string = '#433519';
  static readonly warningBorder: string = '#D9822B';
  static readonly warningBorderDark: string = '#E8A849';
  static readonly warningText: string = '#8A4F00';
  static readonly warningTextDark: string = '#FCD677';

  // 水费与批改网青绿
  static readonly water: string = '#0E7C66';
  static readonly waterDark: string = '#45D9BD';
  static readonly waterSoft: string = '#DFF4EE';
  static readonly waterSoftDark: string = '#173B35';

  // 四平台微徽标
  static readonly yktFg: string = '#005FB8';
  static readonly yktFgDark: string = '#60CDFF';
  static readonly yktBg: string = '#1C005FB8';
  static readonly yktBgDark: string = '#2860CDFF';

  static readonly chaoxingFg: string = '#7E3AF2';
  static readonly chaoxingFgDark: string = '#D5A6FF';
  static readonly chaoxingBg: string = '#1A7E3AF2';
  static readonly chaoxingBgDark: string = '#28D5A6FF';

  static readonly pigaiFg: string = '#0E7C66';
  static readonly pigaiFgDark: string = '#5CE0C0';
  static readonly pigaiBg: string = '#1A0E7C66';
  static readonly pigaiBgDark: string = '#285CE0C0';

  static readonly manualFg: string = '#5C5C5C';
  static readonly manualFgDark: string = '#C0C5CE';
  static readonly manualBg: string = '#14000000';
  static readonly manualBgDark: string = '#1CFFFFFF';

  // 悬浮 Toast
  static readonly toastBg: string = '#F01C202A';
  static readonly toastBgDark: string = '#F2343A46';
  static readonly toastFg: string = '#FFFFFF';
}

export function textPrimary(dark: boolean): string {
  return dark ? TodoColors.textDark : TodoColors.text;
}

export function textSecondary(dark: boolean): string {
  return dark ? TodoColors.secondaryDark : TodoColors.secondary;
}

export function textTertiary(dark: boolean): string {
  return dark ? TodoColors.tertiaryDark : TodoColors.tertiary;
}

export function accentPrimary(dark: boolean): string {
  return dark ? TodoColors.accentDark : TodoColors.accent;
}

export function accentSoftBg(dark: boolean): string {
  return dark ? TodoColors.accentSoftDark : TodoColors.accentSoft;
}

export function borderHairline(dark: boolean): string {
  return dark ? TodoColors.borderDark : TodoColors.border;
}

export function overduePrimary(dark: boolean): string {
  return dark ? TodoColors.overdueDark : TodoColors.overdue;
}

export function successPrimary(dark: boolean): string {
  return dark ? TodoColors.successDark : TodoColors.success;
}
