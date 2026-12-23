import {
  ElectricityDailyRecord,
  ElectricityRoom,
  ElectricityUsageSnapshot,
  WaterBill
} from '../model/Utility';
import { WaterService } from './WaterService';

export const MAX_BAR_HEIGHT: number = 112;
export const MIN_POSITIVE_BAR_HEIGHT: number = 10;
export const EMPTY_BAR_HEIGHT: number = 4;

const DAY_MS: number = 86400000;

export class UtilityUsagePoint {
  key: string = '';
  label: string = '';
  fullLabel: string = '';
  value: number | null = null;
  barHeight: number = EMPTY_BAR_HEIGHT;
  hasValue: boolean = false;
  isPeak: boolean = false;
  valueText: string = '—';
  tipText: string = '';
  isMonthly: boolean = false;
}

export class UtilityChartSeries {
  points: UtilityUsagePoint[] = [];
  summary: string = '暂无数据';
  total: number = 0;
  maxValue: number = 0;
  hasAnyData: boolean = false;
}

class DaySnapshotEntry {
  day: number = 0;
  snapshot: ElectricityUsageSnapshot = new ElectricityUsageSnapshot();
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function startOfLocalDay(date: Date): number {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
}

function formatDayKey(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

function formatMonthKey(year: number, month: number): string {
  return `${year}-${pad2(month)}`;
}

function parseBillDate(value: string): number | null {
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

function trimDecimal(value: number, maxDecimals: number): string {
  const factor = Math.pow(10, maxDecimals);
  const rounded = Math.round((value + Number.EPSILON) * factor) / factor;
  const normalized = rounded === 0 ? 0 : rounded;
  return `${normalized}`;
}

export function computeUsageBarHeight(value: number | null, max: number): number {
  if (value === null || !Number.isFinite(value) || value <= 0 || !Number.isFinite(max) || max <= 0) {
    return EMPTY_BAR_HEIGHT;
  }
  const scaled = value / max * MAX_BAR_HEIGHT;
  return Math.max(MIN_POSITIVE_BAR_HEIGHT, Math.min(MAX_BAR_HEIGHT, scaled));
}

export function formatUsageNumber(value: number | null): string {
  if (value === null || !Number.isFinite(value)) return '—';
  if (value >= 100) return trimDecimal(value, 1);
  return trimDecimal(value, 2);
}

export function dailyElectricityUsageForDate(
  history: ElectricityUsageSnapshot[],
  roomVerify: string,
  targetDate: Date,
  dailyRecords: ElectricityDailyRecord[] = [],
  rooms: ElectricityRoom[] = [],
  syncedAt: number = 0
): number | null {
  const targetKey = formatDayKey(targetDate);
  for (const record of dailyRecords) {
    if (record.roomVerify === roomVerify && record.date === targetKey &&
      Number.isFinite(record.dayUse) && record.dayUse >= 0) {
      return record.dayUse;
    }
  }

  if (syncedAt > 0 && formatDayKey(new Date(syncedAt)) === targetKey) {
    const yesterday = new Date(targetDate.getFullYear(), targetDate.getMonth(), targetDate.getDate() - 1);
    const yesterdayKey = formatDayKey(yesterday);
    const yesterdayRec = dailyRecords.find((record: ElectricityDailyRecord): boolean =>
      record.roomVerify === roomVerify && record.date === yesterdayKey &&
      Number.isFinite(record.sumUse) && record.sumUse > 0);
    const room = rooms.find((item: ElectricityRoom): boolean => item.roomVerify === roomVerify);
    if (yesterdayRec !== undefined && room !== undefined &&
      Number.isFinite(room.use) && room.use >= yesterdayRec.sumUse) {
      return Math.round(Math.max(0, room.use - yesterdayRec.sumUse) * 100) / 100;
    }
  }

  const rawSnapshots = history
    .filter((item: ElectricityUsageSnapshot): boolean =>
      item.roomVerify === roomVerify && item.recordedAt > 0 && Number.isFinite(item.use))
    .sort((left: ElectricityUsageSnapshot, right: ElectricityUsageSnapshot): number =>
      left.recordedAt - right.recordedAt);

  if (rawSnapshots.length === 0) return null;

  const dayMap: Map<number, ElectricityUsageSnapshot> = new Map<number, ElectricityUsageSnapshot>();
  for (const item of rawSnapshots) {
    const day = startOfLocalDay(new Date(item.recordedAt));
    dayMap.set(day, item);
  }

  const dailyLatest: DaySnapshotEntry[] = [];
  dayMap.forEach((snapshot: ElectricityUsageSnapshot, day: number): void => {
    const entry = new DaySnapshotEntry();
    entry.day = day;
    entry.snapshot = snapshot;
    dailyLatest.push(entry);
  });
  dailyLatest.sort((left: DaySnapshotEntry, right: DaySnapshotEntry): number => left.day - right.day);

  const targetDay = startOfLocalDay(targetDate);
  let previous: DaySnapshotEntry | null = null;
  let current: DaySnapshotEntry | null = null;

  for (const entry of dailyLatest) {
    if (entry.day < targetDay) {
      previous = entry;
    } else if (current === null) {
      current = entry;
      break;
    }
  }

  if (previous !== null && current !== null) {
    const days = Math.round((current.day - previous.day) / DAY_MS);
    const usage = current.snapshot.use - previous.snapshot.use;
    if (days > 0 && Number.isFinite(usage) && usage >= -0.0001) {
      return Math.max(0, usage) / days;
    }
    return null;
  }

  if (previous === null) {
    const sameDaySnapshots = rawSnapshots.filter((item: ElectricityUsageSnapshot): boolean =>
      startOfLocalDay(new Date(item.recordedAt)) === targetDay);
    if (sameDaySnapshots.length >= 2) {
      let sum = 0;
      let validDeltas = 0;
      for (let index = 1; index < sameDaySnapshots.length; index++) {
        const delta = sameDaySnapshots[index].use - sameDaySnapshots[index - 1].use;
        if (Number.isFinite(delta) && delta >= -0.0001) {
          sum += Math.max(0, delta);
          validDeltas++;
        }
      }
      if (validDeltas > 0) {
        return sum;
      }
    }
  }

  return null;
}

export function monthlyElectricityUsage(
  history: ElectricityUsageSnapshot[],
  roomVerify: string,
  year: number,
  month: number,
  today: Date,
  dailyRecords: ElectricityDailyRecord[] = [],
  rooms: ElectricityRoom[] = [],
  syncedAt: number = 0
): number | null {
  const todayYear = today.getFullYear();
  const todayMonth = today.getMonth() + 1;
  if (year > todayYear || (year === todayYear && month > todayMonth)) {
    return null;
  }

  const daysInMonth = new Date(year, month, 0).getDate();
  const lastDay = year === todayYear && month === todayMonth
    ? Math.min(daysInMonth, today.getDate())
    : daysInMonth;

  let total = 0;
  let found = false;
  for (let day = 1; day <= lastDay; day++) {
    const daily = dailyElectricityUsageForDate(
      history, roomVerify, new Date(year, month - 1, day), dailyRecords, rooms, syncedAt);
    if (daily !== null) {
      total += daily;
      found = true;
    }
  }
  return found ? total : null;
}

export function dailyWaterUsageForDate(
  latest: WaterBill[],
  history: WaterBill[],
  targetDate: Date
): number | null {
  const combined = latest.concat(history);
  const seen: Set<string> = new Set<string>();
  const targetDay = startOfLocalDay(targetDate);
  let total = 0;
  let found = false;

  for (const bill of combined) {
    const billKey = `${bill.sequence}|${bill.waterType}|${bill.startDate}|${bill.endDate}`;
    if (seen.has(billKey)) continue;
    seen.add(billKey);

    if (!Number.isFinite(bill.usage)) continue;
    const start = parseBillDate(bill.startDate);
    const end = parseBillDate(bill.endDate);
    if (start === null || end === null || targetDay < start || targetDay > end) continue;

    const days = Math.round((end - start) / DAY_MS) + 1;
    if (days <= 0) continue;

    total += bill.usage / days;
    found = true;
  }

  return found ? total : null;
}

export function monthlyWaterUsage(
  latest: WaterBill[],
  history: WaterBill[],
  year: number,
  month: number,
  today: Date
): number | null {
  const todayYear = today.getFullYear();
  const todayMonth = today.getMonth() + 1;
  if (year > todayYear || (year === todayYear && month > todayMonth)) {
    return null;
  }

  const targetMonth = formatMonthKey(year, month);
  const combined = latest.concat(history);
  const seen: Set<string> = new Set<string>();
  let total = 0;
  let found = false;

  for (const bill of combined) {
    const billKey = `${bill.sequence}|${bill.waterType}|${bill.startDate}|${bill.endDate}`;
    if (seen.has(billKey)) continue;
    seen.add(billKey);

    if (!Number.isFinite(bill.usage)) continue;
    const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
    if (billDate.length < 7 || billDate.substring(0, 7) !== targetMonth) continue;

    total += bill.usage;
    found = true;
  }
  return found ? WaterService.round2(total) : null;
}

function finalizeSeries(
  rawPoints: UtilityUsagePoint[],
  isElectricity: boolean,
  isMonthly: boolean
): UtilityChartSeries {
  const series = new UtilityChartSeries();
  let max = 0;
  let total = 0;
  let count = 0;

  for (const point of rawPoints) {
    if (point.value !== null && Number.isFinite(point.value)) {
      total += point.value;
      count++;
      if (point.value > max) {
        max = point.value;
      }
    }
  }

  for (const point of rawPoints) {
    const v = point.value;
    point.hasValue = v !== null && Number.isFinite(v) && v > 0;
    point.barHeight = computeUsageBarHeight(v, max);
    point.isPeak = v !== null && Number.isFinite(v) && v > 0 && max > 0 && Math.abs(v - max) < 0.0001;
    point.valueText = formatUsageNumber(v);
    point.isMonthly = isMonthly;

    if (isElectricity) {
      if (v !== null && Number.isFinite(v)) {
        point.tipText = isMonthly
          ? `${point.fullLabel} · 用电 ${formatUsageNumber(v)} 度（月累计估算）`
          : `${point.fullLabel} · 用电 ${formatUsageNumber(v)} 度`;
      } else {
        point.tipText = isMonthly
          ? `${point.fullLabel} · 暂无月度电量记录`
          : `${point.fullLabel} · 暂无可计算的电量差值`;
      }
    } else {
      if (v !== null && Number.isFinite(v)) {
        point.tipText = isMonthly
          ? `${point.fullLabel} · 用水 ${formatUsageNumber(v)} m³`
          : `${point.fullLabel} · 用水 ${formatUsageNumber(v)} m³（账期日均估算）`;
      } else {
        point.tipText = isMonthly
          ? `${point.fullLabel} · 暂无月度水费账单记录`
          : `${point.fullLabel} · 暂无水费账单覆盖`;
      }
    }
  }

  series.points = rawPoints;
  series.total = total;
  series.maxValue = max;
  series.hasAnyData = count > 0;

  if (count > 0) {
    if (isElectricity) {
      series.summary = isMonthly
        ? `近 6 月合计 ${formatUsageNumber(total)} 度 · 峰值 ${formatUsageNumber(max)} 度`
        : `7 日合计 ${formatUsageNumber(total)} 度 · 日均 ${formatUsageNumber(total / count)} 度`;
    } else {
      series.summary = isMonthly
        ? `近 6 月合计 ${formatUsageNumber(total)} m³ · 峰值 ${formatUsageNumber(max)} m³`
        : `7 日合计 ${formatUsageNumber(total)} m³ · 日均 ${formatUsageNumber(total / count)} m³`;
    }
  } else {
    if (isElectricity) {
      series.summary = isMonthly ? '暂无月度电量记录' : '暂无足够读数差值';
    } else {
      series.summary = isMonthly ? '暂无月度水费账单记录' : '近 7 日暂无水费账单覆盖';
    }
  }

  return series;
}

export function buildElectricityDailySeries(
  history: ElectricityUsageSnapshot[],
  roomVerify: string,
  now: number,
  dailyRecords: ElectricityDailyRecord[] = [],
  rooms: ElectricityRoom[] = [],
  syncedAt: number = 0
): UtilityChartSeries {
  const today = new Date(now);
  const points: UtilityUsagePoint[] = [];

  for (let offset = 0; offset < 7; offset++) {
    const date = new Date(today.getFullYear(), today.getMonth(), today.getDate() + offset - 6);
    const point = new UtilityUsagePoint();
    point.key = formatDayKey(date);
    point.label = `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
    point.fullLabel = point.key;
    point.value = dailyElectricityUsageForDate(history, roomVerify, date, dailyRecords, rooms, syncedAt);
    points.push(point);
  }

  return finalizeSeries(points, true, false);
}

export function buildElectricityMonthlySeries(
  history: ElectricityUsageSnapshot[],
  roomVerify: string,
  now: number,
  dailyRecords: ElectricityDailyRecord[] = [],
  rooms: ElectricityRoom[] = [],
  syncedAt: number = 0
): UtilityChartSeries {
  const today = new Date(now);
  const points: UtilityUsagePoint[] = [];

  for (let offset = 0; offset < 6; offset++) {
    const monthStart = new Date(today.getFullYear(), today.getMonth() + offset - 5, 1);
    const year = monthStart.getFullYear();
    const month = monthStart.getMonth() + 1;
    const point = new UtilityUsagePoint();
    point.key = formatMonthKey(year, month);
    point.label = `${month}月`;
    point.fullLabel = `${year}年${pad2(month)}月`;
    point.value = monthlyElectricityUsage(history, roomVerify, year, month, today, dailyRecords, rooms, syncedAt);
    points.push(point);
  }

  return finalizeSeries(points, true, true);
}

export function buildWaterDailySeries(
  latest: WaterBill[],
  history: WaterBill[],
  now: number
): UtilityChartSeries {
  const today = new Date(now);
  const points: UtilityUsagePoint[] = [];

  for (let offset = 0; offset < 7; offset++) {
    const date = new Date(today.getFullYear(), today.getMonth(), today.getDate() + offset - 6);
    const point = new UtilityUsagePoint();
    point.key = formatDayKey(date);
    point.label = `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
    point.fullLabel = point.key;
    point.value = dailyWaterUsageForDate(latest, history, date);
    points.push(point);
  }

  return finalizeSeries(points, false, false);
}

export function buildWaterMonthlySeries(
  latest: WaterBill[],
  history: WaterBill[],
  now: number
): UtilityChartSeries {
  const today = new Date(now);
  const points: UtilityUsagePoint[] = [];

  for (let offset = 0; offset < 6; offset++) {
    const monthStart = new Date(today.getFullYear(), today.getMonth() + offset - 5, 1);
    const year = monthStart.getFullYear();
    const month = monthStart.getMonth() + 1;
    const point = new UtilityUsagePoint();
    point.key = formatMonthKey(year, month);
    point.label = `${month}月`;
    point.fullLabel = `${year}年${pad2(month)}月`;
    point.value = monthlyWaterUsage(latest, history, year, month, today);
    points.push(point);
  }

  return finalizeSeries(points, false, true);
}
