import {
  ClassSession,
  defaultPeriods,
  PeriodSlot,
  ScheduleItem,
  ScheduleOverride,
  ScheduleOverrideType,
  WeekParity
} from '../model/Schedule';
import { computeWeekNumber, dateKey, mondayOf, parseLocalDateTime } from '../common/DateUtils';

export class CompressedWeekSegment {
  startWeek: number = 1;
  endWeek: number = 1;
  parity: WeekParity = WeekParity.Every;

  constructor(startWeek: number, endWeek: number, parity: WeekParity) {
    this.startWeek = startWeek;
    this.endWeek = endWeek;
    this.parity = parity;
  }
}

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function formatMinutesClock(totalMinutes: number): string {
  const hour = Math.floor(totalMinutes / 60);
  const minute = totalMinutes % 60;
  return `${padTwo(hour)}:${padTwo(minute)}`;
}

export function generatePeriodSlots(
  morningCount: number = 4,
  afternoonCount: number = 4,
  eveningCount: number = 4,
  classMinutes: number = 45,
  breakMinutes: number = 10
): PeriodSlot[] {
  const amCount = Math.max(0, Math.min(8, Math.floor(morningCount)));
  const pmCount = Math.max(0, Math.min(8, Math.floor(afternoonCount)));
  const eveCount = Math.max(0, Math.min(6, Math.floor(eveningCount)));
  const dur = Math.max(20, Math.min(120, Math.floor(classMinutes)));
  const brk = Math.max(0, Math.min(60, Math.floor(breakMinutes)));
  const longBrk = Math.max(brk, 20);

  const slots: PeriodSlot[] = [];
  let periodNo = 1;
  let lastEndMin = 0;

  const appendBlock = (startMin: number, count: number): void => {
    if (count <= 0) {
      return;
    }
    let cursor = Math.max(startMin, lastEndMin > 0 ? lastEndMin + brk : startMin);
    for (let i = 1; i <= count && periodNo <= 20; i++) {
      const start = cursor;
      const end = start + dur;
      if (end >= 24 * 60) {
        break;
      }
      const slot = new PeriodSlot();
      slot.period = periodNo++;
      slot.startTime = formatMinutesClock(start);
      slot.endTime = formatMinutesClock(end);
      slots.push(slot);
      lastEndMin = end;
      const gap = (i === 2 && count > 2) ? longBrk : brk;
      cursor = end + gap;
    }
  };

  appendBlock(8 * 60, amCount);
  appendBlock(14 * 60, pmCount);
  appendBlock(19 * 60, eveCount);
  return slots.length > 0 ? slots : defaultPeriods();
}

export function shouldUpgradePeriods(
  existingItems: ScheduleItem[],
  currentPeriods: PeriodSlot[],
  incomingItems: ScheduleItem[],
  inferredPeriods: PeriodSlot[]
): boolean {
  if (inferredPeriods.length === 0) {
    return false;
  }
  if (existingItems.length === 0) {
    return true;
  }
  return incomingItems.some((item: ScheduleItem) => item.endPeriod > currentPeriods.length);
}

export class Timetable {
  static readonly MAX_PERIOD: number = 20;
  static readonly MAX_WEEK: number = 30;
  static readonly DISABLED_TIME: string = '00:00';

  static generatePeriodSlots(
    morningCount: number = 4,
    afternoonCount: number = 4,
    eveningCount: number = 4,
    classMinutes: number = 45,
    breakMinutes: number = 10
  ): PeriodSlot[] {
    return generatePeriodSlots(morningCount, afternoonCount, eveningCount, classMinutes, breakMinutes);
  }

  static shouldUpgradePeriods(
    existingItems: ScheduleItem[],
    currentPeriods: PeriodSlot[],
    incomingItems: ScheduleItem[],
    inferredPeriods: PeriodSlot[]
  ): boolean {
    return shouldUpgradePeriods(existingItems, currentPeriods, incomingItems, inferredPeriods);
  }

  static compressWeeksToSegments(weeks: number[]): CompressedWeekSegment[] {
    const unique: Set<number> = new Set<number>();
    for (const w of weeks) {
      if (w >= 1 && w <= Timetable.MAX_WEEK) {
        unique.add(Math.floor(w));
      }
    }
    const sorted = Array.from(unique).sort((a: number, b: number) => a - b);
    const segments: CompressedWeekSegment[] = [];
    let i = 0;
    while (i < sorted.length) {
      let j1 = i;
      while (j1 + 1 < sorted.length && sorted[j1 + 1] === sorted[j1] + 1) {
        j1++;
      }
      const len1 = j1 - i + 1;

      let j2 = i;
      while (j2 + 1 < sorted.length && sorted[j2 + 1] === sorted[j2] + 2) {
        j2++;
      }
      const len2 = j2 - i + 1;

      if (len1 >= 2 && len1 >= len2) {
        segments.push(new CompressedWeekSegment(sorted[i], sorted[j1], WeekParity.Every));
        i = j1 + 1;
      } else if (len2 >= 2) {
        const parity = sorted[i] % 2 === 1 ? WeekParity.Odd : WeekParity.Even;
        segments.push(new CompressedWeekSegment(sorted[i], sorted[j2], parity));
        i = j2 + 1;
      } else {
        segments.push(new CompressedWeekSegment(sorted[i], sorted[i], WeekParity.Every));
        i++;
      }
    }
    return segments;
  }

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
      (term === 0 || item.term === 0 || item.term === term) &&
      week >= item.startWeek && week <= item.endWeek &&
      Timetable.parityMatches(week, item.weekParity));
  }

  private static resolveEffectiveItemsForDate(
    items: ScheduleItem[],
    periods: PeriodSlot[],
    week: number,
    weekday: number,
    dateStr: string,
    term: number,
    overrides: ScheduleOverride[]
  ): ScheduleItem[] {
    let effectiveWeekday = weekday;
    if (dateStr.length > 0 && overrides.length > 0) {
      for (const ov of overrides) {
        if (ov.date === dateStr && ov.type === ScheduleOverrideType.SwapWeekday) {
          if (ov.targetWeekday === 0) {
            return [];
          }
          if (ov.targetWeekday >= 1 && ov.targetWeekday <= 7) {
            effectiveWeekday = ov.targetWeekday;
          }
        }
      }
    }

    const candidates = Timetable.forWeek(items, week, term)
      .filter((item: ScheduleItem) => item.weekday === effectiveWeekday);
    const resolved: ScheduleItem[] = [];
    for (const rawItem of candidates) {
      let item = ScheduleItem.from(rawItem);
      let cancelled = false;
      if (dateStr.length > 0 && overrides.length > 0) {
        for (const ov of overrides) {
          if (ov.date !== dateStr || ov.scheduleItemId !== item.id) {
            continue;
          }
          if (ov.type === ScheduleOverrideType.CancelCourse) {
            cancelled = true;
            break;
          }
          if (ov.type === ScheduleOverrideType.ModifyCourse) {
            if (ov.newLocation.trim().length > 0) {
              item.location = ov.newLocation.trim();
            }
            if (ov.newTeacher.trim().length > 0) {
              item.teacher = ov.newTeacher.trim();
            }
            const nextStart = ov.newStartPeriod >= 1 && ov.newStartPeriod <= Timetable.MAX_PERIOD
              ? ov.newStartPeriod : item.startPeriod;
            const nextEnd = ov.newEndPeriod >= nextStart && ov.newEndPeriod <= Timetable.MAX_PERIOD
              ? ov.newEndPeriod : Math.max(nextStart, item.endPeriod);
            if (nextStart !== item.startPeriod || nextEnd !== item.endPeriod) {
              item.startPeriod = nextStart;
              item.endPeriod = nextEnd;
              const times = Timetable.resolveTime(item, periods);
              item.startTime = times[0];
              item.endTime = times[1];
            }
          }
        }
      }
      if (!cancelled) {
        resolved.push(item);
      }
    }
    return resolved;
  }

  static weekClasses(
    items: ScheduleItem[],
    periods: PeriodSlot[],
    week: number,
    weekday: number,
    term: number,
    overrides: ScheduleOverride[] = [],
    termStartDate: string = ''
  ): ScheduleItem[] {
    let dateStr = '';
    if (termStartDate.trim().length > 0 && overrides.length > 0) {
      const dateMs = Timetable.dateFromWeekday(termStartDate, week, weekday);
      if (dateMs !== null) {
        dateStr = dateKey(new Date(dateMs));
      }
    }
    return Timetable.resolveEffectiveItemsForDate(items, periods, week, weekday, dateStr, term, overrides)
      .sort((left: ScheduleItem, right: ScheduleItem) => left.startPeriod - right.startPeriod);
  }

  static sessionsForDate(items: ScheduleItem[], periods: PeriodSlot[], date: Date,
    termStartDate: string, term: number, overrides: ScheduleOverride[] = []): ClassSession[] {
    const week = computeWeekNumber(date, termStartDate);
    if (week === null) {
      return [];
    }
    const dateStr = dateKey(date);
    const weekday = ((date.getDay() + 6) % 7) + 1;
    return Timetable.resolveEffectiveItemsForDate(items, periods, week, weekday, dateStr, term, overrides)
      .map((item: ScheduleItem): ClassSession => {
        const session = new ClassSession();
        const time = Timetable.resolveTime(item, periods);
        session.id = `${item.id}:${dateStr}`;
        session.scheduleItemId = item.id;
        session.name = item.name;
        session.teacher = item.teacher;
        session.location = item.location;
        session.date = dateStr;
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
