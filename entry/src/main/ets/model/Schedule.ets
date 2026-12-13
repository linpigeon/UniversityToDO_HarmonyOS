export enum WeekParity {
  Every = 0,
  Odd = 1,
  Even = 2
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
    item.term = value.term;
    return item;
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
