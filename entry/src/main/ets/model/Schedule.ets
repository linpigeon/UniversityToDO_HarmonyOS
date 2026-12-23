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
