import { WaterBill } from '../model/Utility';

export class WaterUsageWeek {
  key: string = '';
  dateLabel: string = '';
  hot: number = 0;
  cold: number = 0;
  total: number = 0;
}

function dateAt(value: string): number | null {
  const trimmed = value.trim();
  if (trimmed.length === 0) return null;
  let year = 0;
  let month = 0;
  let day = 0;
  const sep = /^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})/.exec(trimmed);
  if (sep) {
    year = Number(sep[1]);
    month = Number(sep[2]);
    day = Number(sep[3]);
  } else {
    const compact = /^(\d{4})(\d{2})(\d{2})(?:\D|$)/.exec(trimmed);
    if (!compact) return null;
    year = Number(compact[1]);
    month = Number(compact[2]);
    day = Number(compact[3]);
  }
  const date = new Date(year, month - 1, day);
  if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
    return null;
  }
  return date.getTime();
}

function mondayAt(value: string): number | null {
  const timestamp = dateAt(value);
  if (timestamp === null) return null;
  const date = new Date(timestamp);
  date.setDate(date.getDate() - (date.getDay() + 6) % 7);
  return date.getTime();
}

export function weeklyWaterUsage(latest: WaterBill[], history: WaterBill[], weekCount: number = 7): WaterUsageWeek[] {
  const bills = latest.concat(history);
  const seen: string[] = [];
  const weeks: Record<string, WaterUsageWeek> = {};
  for (const bill of bills) {
    const billKey = `${bill.sequence}|${bill.waterType}|${bill.startDate}|${bill.endDate}`;
    if (seen.indexOf(billKey) >= 0 || !Number.isFinite(bill.usage)) continue;
    seen.push(billKey);
    const startAt = mondayAt(bill.endDate);
    if (startAt === null) continue;
    const key = `${startAt}`;
    if (!weeks[key]) {
      const date = new Date(startAt);
      const end = new Date(startAt + 6 * 86400000);
      const week = new WaterUsageWeek();
      week.key = key;
      week.dateLabel = `${date.getMonth() + 1}/${date.getDate()}–${end.getMonth() + 1}/${end.getDate()}`;
      weeks[key] = week;
    }
    if (bill.waterType.indexOf('热') >= 0) {
      weeks[key].hot += bill.usage;
    } else {
      weeks[key].cold += bill.usage;
    }
    weeks[key].total += bill.usage;
  }
  return Object.keys(weeks).map((key: string): WaterUsageWeek => weeks[key])
    .sort((left: WaterUsageWeek, right: WaterUsageWeek) => Number(left.key) - Number(right.key))
    .slice(-Math.max(1, weekCount));
}
