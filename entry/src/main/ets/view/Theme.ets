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
  static readonly accent: string = '#084AD4';
  static readonly accentDark: string = '#80B5FF';
  static readonly accentFill: string = '#084AD4';
  static readonly accentFillDark: string = '#1B5AE0';
  static readonly accentSoft: string = '#E3ECFE';
  static readonly accentSoftDark: string = '#172B47';
  static readonly onAccentSoft: string = '#063C9E';
  static readonly onAccentSoftDark: string = '#BDE0FF';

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
  static readonly secondary: string = '#45484F';
  static readonly secondaryDark: string = '#D2D6DE';
  static readonly tertiary: string = '#54575E';
  static readonly tertiaryDark: string = '#AEB4C0';

  // 边框
  static readonly border: string = '#E3E6EE';
  static readonly borderDark: string = '#38383A';

  // 状态色
  static readonly success: string = '#0C6B0C';
  static readonly successDark: string = '#75D968';
  static readonly successFill: string = '#0C6B0C';
  static readonly successFillDark: string = '#136D13';
  static readonly successSoft: string = '#E5F5E5';
  static readonly successSoftDark: string = '#1D3824';
  static readonly overdue: string = '#A81E12';
  static readonly overdueDark: string = '#FF949D';
  static readonly overdueFill: string = '#A81E12';
  static readonly overdueFillDark: string = '#C42B1C';
  static readonly overdueSoft: string = '#FDE7E9';
  static readonly overdueSoftDark: string = '#442726';
  static readonly warningBackground: string = '#FFF7E0';
  static readonly warningBackgroundDark: string = '#433519';
  static readonly warningBorder: string = '#B8620A';
  static readonly warningBorderDark: string = '#E8A849';
  static readonly warningText: string = '#7D4600';
  static readonly warningTextDark: string = '#FCD677';
  static readonly star: string = '#7E4C00';
  static readonly starDark: string = '#FFD04D';
  static readonly starFill: string = '#8F5700';
  static readonly starFillDark: string = '#8F5700';

  // 水费与批改网青绿
  static readonly water: string = '#085E4C';
  static readonly waterDark: string = '#52E3C7';
  static readonly waterFill: string = '#085E4C';
  static readonly waterFillDark: string = '#085E4C';
  static readonly waterSoft: string = '#DFF4EE';
  static readonly waterSoftDark: string = '#173B35';

  // 四平台微徽标
  static readonly yktFg: string = '#004B99';
  static readonly yktFgDark: string = '#7AD7FF';
  static readonly yktBg: string = '#1C004B99';
  static readonly yktBgDark: string = '#287AD7FF';

  static readonly chaoxingFg: string = '#5F1CD0';
  static readonly chaoxingFgDark: string = '#DDB5FF';
  static readonly chaoxingBg: string = '#1A5F1CD0';
  static readonly chaoxingBgDark: string = '#28DDB5FF';

  static readonly pigaiFg: string = '#085E4C';
  static readonly pigaiFgDark: string = '#6AE8CA';
  static readonly pigaiBg: string = '#1A085E4C';
  static readonly pigaiBgDark: string = '#286AE8CA';

  static readonly manualFg: string = '#45484F';
  static readonly manualFgDark: string = '#CED3DC';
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

export function accentFill(dark: boolean): string {
  return dark ? TodoColors.accentFillDark : TodoColors.accentFill;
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

export function overdueFill(dark: boolean): string {
  return dark ? TodoColors.overdueFillDark : TodoColors.overdueFill;
}

export function successPrimary(dark: boolean): string {
  return dark ? TodoColors.successDark : TodoColors.success;
}

export function successFill(dark: boolean): string {
  return dark ? TodoColors.successFillDark : TodoColors.successFill;
}

export function waterFill(dark: boolean): string {
  return dark ? TodoColors.waterFillDark : TodoColors.waterFill;
}

export function starColor(dark: boolean): string {
  return dark ? TodoColors.starDark : TodoColors.star;
}

export function starFill(dark: boolean): string {
  return dark ? TodoColors.starFillDark : TodoColors.starFill;
}
