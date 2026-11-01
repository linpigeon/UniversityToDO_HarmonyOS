export class AppSettings {
  schemaVersion: number = 1;
  universityId: number = 3214;
  term: number = 202601;
  termStartDate: string = '';
  themeModeIndex: number = 2;
  listGroupModeIndex: number = 0;
  listSortModeIndex: number = 0;
  autoRefreshMinutes: number = 30;
  notifyOnNewHomework: boolean = true;
  notifyDueSoon: boolean = true;
  dueSoonMinutes: number = 60;
  notifyOverdue: boolean = true;
  overdueDigestTime: string = '08:00';
  classReminderMinutes: number = 15;
  customUserName: string = '';
  customUserSubtitle: string = '';
  hideLocallyDone: boolean = true;
  jwUrl: string = '';

  static from(value: AppSettings): AppSettings {
    const settings = new AppSettings();
    settings.schemaVersion = value.schemaVersion ?? 1;
    settings.universityId = value.universityId ?? 3214;
    settings.term = value.term ?? 202601;
    settings.termStartDate = value.termStartDate ?? '';
    settings.themeModeIndex = value.themeModeIndex ?? 2;
    settings.listGroupModeIndex = value.listGroupModeIndex ?? 0;
    settings.listSortModeIndex = value.listSortModeIndex ?? 0;
    settings.autoRefreshMinutes = value.autoRefreshMinutes ?? 30;
    settings.notifyOnNewHomework = value.notifyOnNewHomework ?? true;
    settings.notifyDueSoon = value.notifyDueSoon ?? true;
    settings.dueSoonMinutes = value.dueSoonMinutes ?? 60;
    settings.notifyOverdue = value.notifyOverdue ?? true;
    settings.overdueDigestTime = value.overdueDigestTime ?? '08:00';
    settings.classReminderMinutes = value.classReminderMinutes ?? 15;
    settings.customUserName = value.customUserName ?? '';
    settings.customUserSubtitle = value.customUserSubtitle ?? '';
    settings.hideLocallyDone = value.hideLocallyDone ?? true;
    settings.jwUrl = value.jwUrl ?? '';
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
