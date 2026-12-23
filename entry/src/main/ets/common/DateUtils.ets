function pad(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function formatDateTime(timestamp: number | null): string {
  if (timestamp === null || timestamp <= 0) {
    return '无期限';
  }
  const date = new Date(timestamp);
  return `${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function formatFullDateTime(timestamp: number | null): string {
  if (timestamp === null || timestamp <= 0) {
    return '未设置';
  }
  const date = new Date(timestamp);
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function dateKey(date: Date): string {
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function startOfDay(timestamp: number): number {
  const date = new Date(timestamp);
  date.setHours(0, 0, 0, 0);
  return date.getTime();
}

export function isSameDay(left: number, right: number): boolean {
  return startOfDay(left) === startOfDay(right);
}

export function remainingText(timestamp: number | null, now: number): string {
  if (timestamp === null) {
    return '无期限';
  }
  const left = timestamp - now;
  const absolute = Math.abs(left);
  const prefix = left < 0 ? '已过期 ' : '剩 ';
  const totalMinutes = Math.max(1, Math.floor(absolute / 60000));
  const days = Math.floor(totalMinutes / 1440);
  const hours = Math.floor((totalMinutes % 1440) / 60);
  const minutes = totalMinutes % 60;
  if (days > 0) {
    return hours > 0 ? `${prefix}${days} 天 ${hours} 小时` : `${prefix}${days} 天`;
  }
  if (hours > 0) {
    return minutes > 0 ? `${prefix}${hours} 小时 ${minutes} 分钟` : `${prefix}${hours} 小时`;
  }
  return `${prefix}${Math.max(1, minutes)} 分钟`;
}

export function parseLocalDateTime(value: string): number | null {
  const normalized = value.trim().replace('T', ' ');
  const match = normalized.match(/^(\d{4})-(\d{2})-(\d{2})(?:\s+(\d{2}):(\d{2}))?$/);
  if (!match) {
    return null;
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const hour = match[4] ? Number(match[4]) : 23;
  const minute = match[5] ? Number(match[5]) : 59;
  const result = new Date(year, month - 1, day, hour, minute, 0, 0);
  return result.getFullYear() === year && result.getMonth() === month - 1 && result.getDate() === day &&
    result.getHours() === hour && result.getMinutes() === minute ? result.getTime() : null;
}

export function toInputDateTime(timestamp: number | null): string {
  if (timestamp === null) {
    return '';
  }
  const date = new Date(timestamp);
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function mondayOf(date: Date): Date {
  const result = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  result.setDate(result.getDate() - ((result.getDay() + 6) % 7));
  return result;
}

export function computeWeekNumber(date: Date, termStartDate: string): number | null {
  const term = parseLocalDateTime(`${termStartDate} 00:00`);
  if (term === null) {
    return null;
  }
  const days = Math.round((mondayOf(date).getTime() - mondayOf(new Date(term)).getTime()) / 86400000);
  if (days < 0) {
    return null;
  }
  return Math.floor(days / 7) + 1;
}

export function createId(prefix: string): string {
  return `${prefix}${Date.now().toString(36)}${Math.floor(Math.random() * 0xFFFFFF).toString(36)}`;
}

export function quickDueTime(now: Date, days: number): string {
  const date = new Date(now.getTime());
  date.setDate(date.getDate() + days);
  date.setHours(18, 0, 0, 0);
  return toInputDateTime(date.getTime());
}
