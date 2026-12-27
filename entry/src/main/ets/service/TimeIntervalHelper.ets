export function formatIntervalDuration(minutes: number, zeroLabel: string = '关闭'): string {
  if (!Number.isFinite(minutes) || minutes <= 0) {
    return zeroLabel;
  }
  const total = Math.round(minutes);
  if (total <= 0) {
    return zeroLabel;
  }
  if (total < 60) {
    return `${total} 分钟`;
  }
  if (total % 60 === 0) {
    return `${total / 60} 小时`;
  }
  return `${Math.floor(total / 60)} 小时 ${total % 60} 分钟`;
}

export function splitIntervalDuration(minutes: number, maxHours: number): number[] {
  const safeMaxHours = Number.isFinite(maxHours) ? Math.max(0, Math.trunc(maxHours)) : 0;
  const maxMinutes = safeMaxHours * 60;
  const normalized = Number.isFinite(minutes) ? Math.round(minutes) : 0;
  const clamped = Math.max(0, Math.min(maxMinutes, normalized));
  if (clamped >= maxMinutes) {
    return [safeMaxHours, 0];
  }
  return [Math.floor(clamped / 60), clamped % 60];
}

export function buildHourRange(maxHours: number): string[] {
  const safeMaxHours = Number.isFinite(maxHours) ? Math.max(0, Math.trunc(maxHours)) : 0;
  const result: string[] = [];
  for (let h = 0; h <= safeMaxHours; h++) {
    result.push(`${h} 小时`);
  }
  return result;
}

export function buildMinuteRange(): string[] {
  const result: string[] = [];
  for (let m = 0; m < 60; m++) {
    result.push(`${m} 分钟`);
  }
  return result;
}

export function parseDurationPickerResult(
  hourIdx: number,
  minuteIdx: number,
  minMinutes: number,
  maxMinutes: number,
  allowZero: boolean
): number {
  const safeHour = Number.isFinite(hourIdx) ? Math.max(0, Math.trunc(hourIdx)) : 0;
  const safeMinute = Number.isFinite(minuteIdx) ? Math.max(0, Math.trunc(minuteIdx)) : 0;
  const total = safeHour * 60 + safeMinute;
  if (total === 0 && allowZero) {
    return 0;
  }
  return Math.max(minMinutes, Math.min(maxMinutes, total));
}

export function parseClockTime(
  hhmm: string,
  fallbackHour: number = 8,
  fallbackMinute: number = 0
): Date {
  let hour = Math.max(0, Math.min(23, Number.isFinite(fallbackHour) ? Math.trunc(fallbackHour) : 8));
  let minute = Math.max(0, Math.min(59, Number.isFinite(fallbackMinute) ? Math.trunc(fallbackMinute) : 0));
  const match = /^(\d{1,2}):(\d{1,2})$/.exec(hhmm.trim());
  if (match !== null) {
    const parsedHour = Number(match[1]);
    const parsedMinute = Number(match[2]);
    if (Number.isInteger(parsedHour) && Number.isInteger(parsedMinute) &&
      parsedHour >= 0 && parsedHour <= 23 && parsedMinute >= 0 && parsedMinute <= 59) {
      hour = parsedHour;
      minute = parsedMinute;
    }
  }
  const date = new Date();
  date.setHours(hour, minute, 0, 0);
  return date;
}

export function formatClockTime(hour: number, minute: number): string {
  const safeHour = Number.isFinite(hour) ? Math.max(0, Math.min(23, Math.trunc(hour))) : 0;
  const safeMinute = Number.isFinite(minute) ? Math.max(0, Math.min(59, Math.trunc(minute))) : 0;
  return `${safeHour.toString().padStart(2, '0')}:${safeMinute.toString().padStart(2, '0')}`;
}
