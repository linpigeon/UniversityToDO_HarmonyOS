export class AppSettings {
  schemaVersion: number = 1;
  universityId: number = 3214;
  term: number = 202601;
  termStartDate: string = '';
  themeModeIndex: number = 2;
  immersiveGlassEnabled: boolean = true;
  listGroupModeIndex: number = 0;
  listSortModeIndex: number = 0;
  autoRefreshMinutes: number = 30;
  autoCheckUpdates: boolean = false;
  notifyOnNewHomework: boolean = true;
  notifyDueSoon: boolean = true;
  dueSoonMinutes: number = 60;
  notifyOverdue: boolean = true;
  overdueDigestTime: string = '08:00';
  classReminderMinutes: number = 15;
  courseLiveViewEnabled: boolean = true;
  customUserName: string = '';
  customUserSubtitle: string = '';
  hideLocallyDone: boolean = true;
  jwUrl: string = '';
  wallpaperPath: string = '';
  wallpaperTransparency: number = 40;
  electricityAccount: string = '';
  electricityLowBalanceThreshold: number = 20;
  notifyElectricityLowBalance: boolean = true;
  showWaterHistory: boolean = false;
  notifyWaterBill: boolean = true;
  watchBundleName: string = 'com.example.universityreminder.merged';
  watchFingerprint: string = '';
  cloudPushEnabled: boolean = false;
  cloudPushUrl: string = '';
  cloudPushDeviceId: string = '';

  static from(value: AppSettings): AppSettings {
    const settings = new AppSettings();
    settings.schemaVersion = value.schemaVersion ?? 1;
    settings.universityId = value.universityId ?? 3214;
    settings.term = value.term ?? 202601;
    settings.termStartDate = value.termStartDate ?? '';
    settings.themeModeIndex = value.themeModeIndex ?? 2;
    settings.immersiveGlassEnabled = value.immersiveGlassEnabled ?? true;
    settings.listGroupModeIndex = value.listGroupModeIndex ?? 0;
    settings.listSortModeIndex = value.listSortModeIndex ?? 0;
    settings.autoRefreshMinutes = value.autoRefreshMinutes ?? 30;
    settings.autoCheckUpdates = value.autoCheckUpdates ?? false;
    settings.notifyOnNewHomework = value.notifyOnNewHomework ?? true;
    settings.notifyDueSoon = value.notifyDueSoon ?? true;
    settings.dueSoonMinutes = value.dueSoonMinutes ?? 60;
    settings.notifyOverdue = value.notifyOverdue ?? true;
    settings.overdueDigestTime = value.overdueDigestTime ?? '08:00';
    settings.classReminderMinutes = value.classReminderMinutes ?? 15;
    settings.courseLiveViewEnabled = value.courseLiveViewEnabled ?? true;
    settings.customUserName = value.customUserName ?? '';
    settings.customUserSubtitle = value.customUserSubtitle ?? '';
    settings.hideLocallyDone = value.hideLocallyDone ?? true;
    settings.jwUrl = value.jwUrl ?? '';
    settings.wallpaperPath = value.wallpaperPath ?? '';
    settings.wallpaperTransparency = value.wallpaperTransparency ?? 40;
    settings.electricityAccount = value.electricityAccount ?? '';
    settings.electricityLowBalanceThreshold = value.electricityLowBalanceThreshold ?? 20;
    settings.notifyElectricityLowBalance = value.notifyElectricityLowBalance ?? true;
    settings.showWaterHistory = value.showWaterHistory ?? false;
    settings.notifyWaterBill = value.notifyWaterBill ?? true;
    settings.watchBundleName = value.watchBundleName ?? 'com.example.universityreminder.merged';
    settings.watchFingerprint = value.watchFingerprint ?? '';
    settings.cloudPushEnabled = value.cloudPushEnabled ?? false;
    settings.cloudPushUrl = value.cloudPushUrl ?? '';
    settings.cloudPushDeviceId = value.cloudPushDeviceId ?? '';
    return settings;
  }

  normalizedAutoRefreshMinutes(): number {
    if (this.autoRefreshMinutes <= 0) {
      return 0;
    }
    return Math.max(5, Math.min(1440, Math.round(this.autoRefreshMinutes)));
  }

  normalizedDueSoonMinutes(): number {
    return Math.max(5, Math.min(1440, Math.round(this.dueSoonMinutes)));
  }

  normalizedClassReminderMinutes(): number {
    return Math.max(0, Math.min(120, Math.round(this.classReminderMinutes)));
  }
}

export class LocalState {
  schemaVersion: number = 1;
  done: string[] = [];
  readAnnouncements: string[] = [];
  starred: string[] = [];
  inMyDay: string[] = [];

  static from(value: LocalState): LocalState {
    const state = new LocalState();
    state.schemaVersion = value.schemaVersion ?? 1;
    state.done = value.done ?? [];
    state.readAnnouncements = value.readAnnouncements ?? [];
    state.starred = value.starred ?? [];
    state.inMyDay = value.inMyDay ?? [];
    return state;
  }
}

export function contains(values: string[], id: string): boolean {
  return values.indexOf(id) >= 0;
}

export function setMarker(values: string[], id: string, enabled: boolean): string[] {
  const result = values.filter((value: string) => value !== id);
  if (enabled) {
    result.push(id);
  }
  return result;
}
