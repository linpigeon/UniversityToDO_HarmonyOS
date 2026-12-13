import { ClassSession, defaultPeriods, PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { computeWeekNumber, dateKey, mondayOf, parseLocalDateTime } from '../common/DateUtils';

export class Timetable {
  static readonly MAX_PERIOD: number = 20;
  static readonly MAX_WEEK: number = 30;
  static readonly DISABLED_TIME: string = '00:00';

  static isValidTime(value: string): boolean {
    const match = value.match(/^(\d{2}):(\d{2})$/);
    return match !== null && Number(match[1]) < 24 && Number(match[2]) < 60;
  }

  static isPeriodDisabled(slot: PeriodSlot): boolean {
    return slot.startTime === Timetable.DISABLED_TIME && slot.endTime === Timetable.DISABLED_TIME;
  }

  static periodTime(periods: PeriodSlot[], period: number): PeriodSlot | null {
    if (period < 1 || period > periods.length) {
      return null;
    }
    const slot = periods[period - 1];
    return Timetable.isPeriodDisabled(slot) ? null : slot;
  }

  static rangeIncludesDisabled(periods: PeriodSlot[], startPeriod: number, endPeriod: number): boolean {
    for (let period = Math.max(1, startPeriod); period <= endPeriod; period++) {
      const slot = periods.find((value: PeriodSlot) => value.period === period);
      if (slot !== undefined && Timetable.isPeriodDisabled(slot)) {
        return true;
      }
    }
    return false;
  }

  static validatePeriods(periods: PeriodSlot[]): string {
    if (periods.length === 0) {
      return '节次时间表不能为空';
    }
    if (periods.length > Timetable.MAX_PERIOD) {
      return `节次数量不能超过 ${Timetable.MAX_PERIOD} 节`;
    }
    let previous: PeriodSlot | null = null;
    for (let index = 0; index < periods.length; index++) {
      const slot = periods[index];
      if (slot.period !== index + 1) {
        return '节次序号必须从 1 起且连续';
      }
      if (!Timetable.isValidTime(slot.startTime) || !Timetable.isValidTime(slot.endTime)) {
        return `第 ${slot.period} 节时间格式需为 HH:mm`;
      }
      if (Timetable.isPeriodDisabled(slot)) {
        continue;
      }
      if (slot.startTime >= slot.endTime) {
        return `第 ${slot.period} 节开始时间需早于结束时间`;
      }
      if (previous !== null && slot.startTime < previous.endTime) {
        return `第 ${previous.period} 节与第 ${slot.period} 节时间重叠`;
      }
      previous = slot;
    }
    return '';
  }

  static normalizePeriods(raw: PeriodSlot[]): PeriodSlot[] {
    if (raw.length === 0 || raw.length > Timetable.MAX_PERIOD) {
      return defaultPeriods();
    }
    const sorted = raw.map((slot: PeriodSlot) => PeriodSlot.from(slot));
    sorted.sort((left: PeriodSlot, right: PeriodSlot) => left.period - right.period);
    return Timetable.validatePeriods(sorted).length === 0 ? sorted : defaultPeriods();
  }

  static parityMatches(week: number, parity: WeekParity): boolean {
    return parity === WeekParity.Every ||
      (parity === WeekParity.Odd && week % 2 === 1) ||
      (parity === WeekParity.Even && week % 2 === 0);
  }

  static isValid(item: ScheduleItem): boolean {
    return item.name.trim().length > 0 && item.weekday >= 1 && item.weekday <= 7 &&
      item.startPeriod >= 1 && item.startPeriod <= item.endPeriod && item.endPeriod <= Timetable.MAX_PERIOD &&
      item.startWeek >= 1 && item.startWeek <= item.endWeek && item.endWeek <= Timetable.MAX_WEEK &&
      Timetable.isValidTime(item.startTime) && Timetable.isValidTime(item.endTime);
  }

  static resolveTime(item: ScheduleItem, periods: PeriodSlot[]): string[] {
    const start = Timetable.periodTime(periods, item.startPeriod);
    const end = Timetable.periodTime(periods, item.endPeriod);
    if (start !== null && end !== null && item.startPeriod <= item.endPeriod) {
      return [start.startTime, end.endTime];
    }
    return [item.startTime, item.endTime];
  }

  static forWeek(items: ScheduleItem[], week: number, term: number): ScheduleItem[] {
    return items.filter((item: ScheduleItem) =>
      (item.term === 0 || item.term === term) && week >= item.startWeek && week <= item.endWeek &&
      Timetable.parityMatches(week, item.weekParity));
  }

  static sessionsForDate(items: ScheduleItem[], periods: PeriodSlot[], date: Date,
    termStartDate: string, term: number): ClassSession[] {
    const week = computeWeekNumber(date, termStartDate);
    if (week === null) {
      return [];
    }
    const weekday = ((date.getDay() + 6) % 7) + 1;
    return Timetable.forWeek(items, week, term)
      .filter((item: ScheduleItem) => item.weekday === weekday)
      .map((item: ScheduleItem): ClassSession => {
        const session = new ClassSession();
        const time = Timetable.resolveTime(item, periods);
        session.id = `${item.id}:${dateKey(date)}`;
        session.scheduleItemId = item.id;
        session.name = item.name;
        session.teacher = item.teacher;
        session.location = item.location;
        session.date = dateKey(date);
        session.startTime = time[0];
        session.endTime = time[1];
        return session;
      })
      .sort((left: ClassSession, right: ClassSession) => left.startTime.localeCompare(right.startTime));
  }

  static weekDates(anchor: Date): Date[] {
    const monday = mondayOf(anchor);
    const dates: Date[] = [];
    for (let index = 0; index < 7; index++) {
      const date = new Date(monday.getTime());
      date.setDate(monday.getDate() + index);
      dates.push(date);
    }
    return dates;
  }

  static dateFromWeekday(termStartDate: string, week: number, weekday: number): number | null {
    const start = parseLocalDateTime(`${termStartDate} 00:00`);
    if (start === null) {
      return null;
    }
    const monday = mondayOf(new Date(start));
    monday.setDate(monday.getDate() + (week - 1) * 7 + weekday - 1);
    return monday.getTime();
  }
}
