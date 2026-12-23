import { dateKey as formatDateKey, parseLocalDateTime } from '../common/DateUtils';

export class CalendarDayCell {
  year: number = 2026;
  month: number = 1;
  day: number = 1;
  inCurrentMonth: boolean = true;
  isToday: boolean = false;
  dateKey: string = '';
}

export class CompactDateTimeParts {
  year: number = 2026;
  month: number = 1;
  day: number = 1;
  hour: number = 18;
  minute: number = 0;
}

export class TimePresetItem {
  label: string = '';
  hour: number = 0;
  minute: number = 0;

  constructor(label: string, hour: number, minute: number) {
    this.label = label;
    this.hour = hour;
    this.minute = minute;
  }
}

export const WEEKDAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];

export const COMPACT_TIME_PRESETS: TimePresetItem[] = [
  new TimePresetItem('09:00', 9, 0),
  new TimePresetItem('12:00', 12, 0),
  new TimePresetItem('18:00', 18, 0),
  new TimePresetItem('23:59', 23, 59)
];

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function buildMonthCalendarGrid(year: number, month: number, today: Date = new Date()): CalendarDayCell[] {
  const firstOfMonth = new Date(year, month - 1, 1);
  const leadingOffset = (firstOfMonth.getDay() + 6) % 7;
  const startDate = new Date(year, month - 1, 1 - leadingOffset);
  const todayKey = formatDateKey(today);
  const cells: CalendarDayCell[] = [];
  for (let i = 0; i < 42; i++) {
    const current = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + i);
    const cell = new CalendarDayCell();
    cell.year = current.getFullYear();
    cell.month = current.getMonth() + 1;
    cell.day = current.getDate();
    cell.inCurrentMonth = cell.year === year && cell.month === month;
    cell.dateKey = formatDateKey(current);
    cell.isToday = cell.dateKey === todayKey;
    cells.push(cell);
  }
  return cells;
}

export function shiftCalendarMonth(year: number, month: number, delta: number): number[] {
  const totalMonths = year * 12 + (month - 1) + delta;
  const nextYear = Math.floor(totalMonths / 12);
  const nextMonth = ((totalMonths % 12) + 12) % 12 + 1;
  return [nextYear, nextMonth];
}

export function stepHour(hour: number, delta: number): number {
  const normalized = Number.isFinite(hour) ? Math.trunc(hour) : 0;
  return ((normalized + delta) % 24 + 24) % 24;
}

export function stepMinute(minute: number, delta: number): number {
  const normalized = Number.isFinite(minute) ? Math.trunc(minute) : 0;
  return ((normalized + delta) % 60 + 60) % 60;
}

export function composeDateTimeString(year: number, month: number, day: number, hour: number, minute: number): string {
  const safeHour = Math.max(0, Math.min(23, Math.trunc(hour)));
  const safeMinute = Math.max(0, Math.min(59, Math.trunc(minute)));
  const date = new Date(year, month - 1, day, safeHour, safeMinute, 0, 0);
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

export function parseCompactDateTime(raw: string): CompactDateTimeParts | null {
  const timestamp = parseLocalDateTime(raw);
  if (timestamp === null) {
    return null;
  }
  const date = new Date(timestamp);
  const parts = new CompactDateTimeParts();
  parts.year = date.getFullYear();
  parts.month = date.getMonth() + 1;
  parts.day = date.getDate();
  parts.hour = date.getHours();
  parts.minute = date.getMinutes();
  return parts;
}

export function quickDateString(now: Date, offsetDays: number, hour: number, minute: number): string {
  const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offsetDays, hour, minute, 0, 0);
  return composeDateTimeString(
    target.getFullYear(),
    target.getMonth() + 1,
    target.getDate(),
    target.getHours(),
    target.getMinutes()
  );
}
