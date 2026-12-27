export enum WeekParity {
  Every = 0,
  Odd = 1,
  Even = 2
}

export enum ScheduleOverrideType {
  CancelCourse = 0,
  ModifyCourse = 1,
  SwapWeekday = 2
}

export class ScheduleItem {
  id: string = '';
  name: string = '';
  teacher: string = '';
  location: string = '';
  weekday: number = 1;
  startPeriod: number = 1;
  endPeriod: number = 2;
  startWeek: number = 1;
  endWeek: number = 20;
  weekParity: WeekParity = WeekParity.Every;
  startTime: string = '08:00';
  endTime: string = '09:40';
  term: number = 202601;
  customColor: string = '';
  credit: number = 0;
  note: string = '';

  static from(value: ScheduleItem): ScheduleItem {
    const item = new ScheduleItem();
    item.id = value.id ?? '';
    item.name = value.name ?? '';
    item.teacher = value.teacher ?? '';
    item.location = value.location ?? '';
    item.weekday = value.weekday;
    item.startPeriod = value.startPeriod;
    item.endPeriod = value.endPeriod;
    item.startWeek = value.startWeek;
    item.endWeek = value.endWeek;
    item.weekParity = value.weekParity;
    item.startTime = value.startTime;
    item.endTime = value.endTime;
    item.term = typeof value.term === 'number' && Number.isFinite(value.term) ? value.term : 0;
    item.customColor = typeof value.customColor === 'string' ? value.customColor : '';
    item.credit = typeof value.credit === 'number' && Number.isFinite(value.credit) ? value.credit : 0;
    item.note = typeof value.note === 'string' ? value.note : '';
    return item;
  }
}

export class ScheduleOverride {
  id: string = '';
  type: ScheduleOverrideType = ScheduleOverrideType.CancelCourse;
  date: string = '';
  scheduleItemId: string = '';
  targetWeekday: number = 0;
  newStartPeriod: number = 0;
  newEndPeriod: number = 0;
  newLocation: string = '';
  newTeacher: string = '';
  note: string = '';

  static from(value: ScheduleOverride): ScheduleOverride {
    const ov = new ScheduleOverride();
    ov.id = typeof value.id === 'string' ? value.id : '';
    ov.type = typeof value.type === 'number' ? value.type : ScheduleOverrideType.CancelCourse;
    ov.date = typeof value.date === 'string' ? value.date : '';
    ov.scheduleItemId = typeof value.scheduleItemId === 'string' ? value.scheduleItemId : '';
    ov.targetWeekday = typeof value.targetWeekday === 'number' && Number.isFinite(value.targetWeekday)
      ? Math.floor(value.targetWeekday) : 0;
    ov.newStartPeriod = typeof value.newStartPeriod === 'number' && Number.isFinite(value.newStartPeriod)
      ? Math.floor(value.newStartPeriod) : 0;
    ov.newEndPeriod = typeof value.newEndPeriod === 'number' && Number.isFinite(value.newEndPeriod)
      ? Math.floor(value.newEndPeriod) : 0;
    ov.newLocation = typeof value.newLocation === 'string' ? value.newLocation : '';
    ov.newTeacher = typeof value.newTeacher === 'string' ? value.newTeacher : '';
    ov.note = typeof value.note === 'string' ? value.note : '';
    return ov;
  }
}

export class NamedTimetable {
  id: string = '';
  name: string = '';
  term: number = 0;
  termStartDate: string = '';
  totalWeeks: number = 20;
  items: ScheduleItem[] = [];
  overrides: ScheduleOverride[] = [];

  static from(value: NamedTimetable): NamedTimetable {
    const tt = new NamedTimetable();
    tt.id = typeof value.id === 'string' ? value.id : '';
    tt.name = typeof value.name === 'string' ? value.name : '';
    tt.term = typeof value.term === 'number' && Number.isFinite(value.term) ? Math.floor(value.term) : 0;
    tt.termStartDate = typeof value.termStartDate === 'string' ? value.termStartDate : '';
    tt.totalWeeks = typeof value.totalWeeks === 'number' && Number.isFinite(value.totalWeeks) && value.totalWeeks > 0
      ? Math.floor(value.totalWeeks) : 20;
    tt.items = Array.isArray(value.items) ? value.items.map((item: ScheduleItem) => ScheduleItem.from(item)) : [];
    tt.overrides = Array.isArray(value.overrides)
      ? value.overrides.map((ov: ScheduleOverride) => ScheduleOverride.from(ov)) : [];
    return tt;
  }
}

export class PeriodSlot {
  period: number = 1;
  startTime: string = '08:00';
  endTime: string = '08:45';

  static from(value: PeriodSlot): PeriodSlot {
    const slot = new PeriodSlot();
    slot.period = value.period;
    slot.startTime = value.startTime;
    slot.endTime = value.endTime;
    return slot;
  }
}

export class PeriodScheduleProfile {
  id: string = 'default';
  name: string = '默认作息';
  activeWeeks: string = '';
  activeWeekdays: string = '';
  locationKeywords: string = '';
  periods: PeriodSlot[] = [];

  static from(value: PeriodScheduleProfile): PeriodScheduleProfile {
    const profile = new PeriodScheduleProfile();
    profile.id = typeof value.id === 'string' && value.id.trim().length > 0 ? value.id.trim() : 'default';
    profile.name = typeof value.name === 'string' && value.name.trim().length > 0 ? value.name.trim() : '默认作息';
    profile.activeWeeks = typeof value.activeWeeks === 'string' ? value.activeWeeks.trim() : '';
    profile.activeWeekdays = typeof value.activeWeekdays === 'string' ? value.activeWeekdays.trim() : '';
    profile.locationKeywords = typeof value.locationKeywords === 'string' ? value.locationKeywords.trim() : '';
    profile.periods = Array.isArray(value.periods)
      ? value.periods.map((slot: PeriodSlot) => PeriodSlot.from(slot)) : [];
    return profile;
  }
}

export const DEFAULT_SCHEDULE_WEEK_COUNT: number = 20;

export function parseWeekSelection(expr: string): number[] {
  const trimmed = (expr ?? '').trim();
  const allWeeks: number[] = [];
  for (let w = 1; w <= DEFAULT_SCHEDULE_WEEK_COUNT; w++) {
    allWeeks.push(w);
  }
  if (trimmed.length === 0) {
    return allWeeks;
  }
  const selected = new Set<number>();
  const tokens = trimmed.split(/[,，、;；\s]+/);
  for (const rawToken of tokens) {
    const token = rawToken.trim();
    if (token.length === 0) {
      continue;
    }
    const isOdd = token.indexOf('单') >= 0;
    const isEven = token.indexOf('双') >= 0;
    const cleaned = token.replace(/[第周单双()（）\[\]【】]/g, '').trim();
    const rangeMatch = /^(\d{1,2})\s*[-–—~～至到]\s*(\d{1,2})$/.exec(cleaned);
    if (rangeMatch !== null) {
      const start = Math.max(1, Number(rangeMatch[1]));
      const end = Math.min(30, Number(rangeMatch[2]));
      if (start <= end) {
        for (let w = start; w <= end; w++) {
          if (isOdd && w % 2 !== 1) continue;
          if (isEven && w % 2 !== 0) continue;
          selected.add(w);
        }
      }
      continue;
    }
    const num = Number(cleaned);
    if (Number.isInteger(num) && num >= 1 && num <= 30) {
      selected.add(num);
    }
  }
  if (selected.size === 0) {
    return allWeeks;
  }
  return Array.from(selected).sort((a: number, b: number) => a - b);
}

export function formatWeekSelection(weeks: number[]): string {
  const unique = new Set<number>();
  for (const w of weeks) {
    if (Number.isInteger(w) && w >= 1 && w <= 30) {
      unique.add(w);
    }
  }
  const sorted = Array.from(unique).sort((a: number, b: number) => a - b);
  if (sorted.length === 0) {
    return '';
  }
  if (sorted.length === DEFAULT_SCHEDULE_WEEK_COUNT && sorted[0] === 1 &&
    sorted[sorted.length - 1] === DEFAULT_SCHEDULE_WEEK_COUNT) {
    return '';
  }
  const parts: string[] = [];
  let start = sorted[0];
  let end = sorted[0];
  for (let i = 1; i < sorted.length; i++) {
    if (sorted[i] === end + 1) {
      end = sorted[i];
    } else {
      parts.push(start === end ? `${start}` : `${start}-${end}`);
      start = sorted[i];
      end = sorted[i];
    }
  }
  parts.push(start === end ? `${start}` : `${start}-${end}`);
  return parts.join(',');
}

export function parseWeekdaySelection(expr: string): number[] {
  const trimmed = (expr ?? '').trim();
  const allDays: number[] = [1, 2, 3, 4, 5, 6, 7];
  if (trimmed.length === 0) {
    return allDays;
  }
  const selected = new Set<number>();
  const tokens = trimmed.split(/[,，、;；\s]+/);
  for (const rawToken of tokens) {
    const num = Number(rawToken.trim());
    if (Number.isInteger(num) && num >= 1 && num <= 7) {
      selected.add(num);
    }
  }
  if (selected.size === 0) {
    return allDays;
  }
  return Array.from(selected).sort((a: number, b: number) => a - b);
}

export function formatWeekdaySelection(days: number[]): string {
  const unique = new Set<number>();
  for (const d of days) {
    if (Number.isInteger(d) && d >= 1 && d <= 7) {
      unique.add(d);
    }
  }
  const sorted = Array.from(unique).sort((a: number, b: number) => a - b);
  if (sorted.length === 0 || sorted.length === 7) {
    return '';
  }
  return sorted.join(',');
}

export class ClassSession {
  id: string = '';
  scheduleItemId: string = '';
  name: string = '';
  teacher: string = '';
  location: string = '';
  date: string = '';
  startTime: string = '08:00';
  endTime: string = '09:40';
}

export class ScheduleFile {
  schemaVersion: number = 1;
  items: ScheduleItem[] = [];
  periods: PeriodSlot[] = [];
  overrides: ScheduleOverride[] = [];
  timetables: NamedTimetable[] = [];
  activeTimetableId: string = '';
  periodSchedules: PeriodScheduleProfile[] = [];
}

export function defaultPeriods(): PeriodSlot[] {
  const values: string[][] = [
    ['08:00', '08:45'], ['08:55', '09:40'], ['10:00', '10:45'], ['10:55', '11:40'],
    ['14:00', '14:45'], ['14:55', '15:40'], ['16:00', '16:45'], ['16:55', '17:40'],
    ['18:30', '19:15'], ['19:25', '20:10'], ['20:20', '21:05'], ['21:15', '22:00']
  ];
  return values.map((value: string[], index: number): PeriodSlot => {
    const slot = new PeriodSlot();
    slot.period = index + 1;
    slot.startTime = value[0];
    slot.endTime = value[1];
    return slot;
  });
}
