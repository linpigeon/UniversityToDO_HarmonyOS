import {
  ClassSession,
  defaultPeriods,
  PeriodSlot,
  ScheduleItem,
  ScheduleOverride,
  WeekParity
} from '../model/Schedule';
import { dateKey, mondayOf, parseLocalDateTime } from '../common/DateUtils';
import { coursePaletteFor } from './CourseColor';
import { Timetable } from './Timetable';

export class WakeUpImportResult {
  items: ScheduleItem[] = [];
  periods: PeriodSlot[] = [];
  termStartDate: string = '';
  tableName: string = '';
  totalWeeks: number = 20;
  warnings: string[] = [];
}

export class IcsImportResult {
  items: ScheduleItem[] = [];
  inferredPeriods: PeriodSlot[] = [];
  inferredTermStartDate: string = '';
  warnings: string[] = [];
}

class CourseBaseInfo {
  name: string = '';
  color: string = '';
  credit: number = 0;
  note: string = '';

  constructor(name: string, color: string, credit: number, note: string) {
    this.name = name;
    this.color = color;
    this.credit = credit;
    this.note = note;
  }
}

class WakeUpCourseGroup {
  id: number = 0;
  name: string = '';
  items: ScheduleItem[] = [];

  constructor(id: number, name: string, items: ScheduleItem[]) {
    this.id = id;
    this.name = name;
    this.items = items;
  }
}

class IcsOccurrence {
  summary: string = '';
  location: string = '';
  teacher: string = '';
  dateMs: number = 0;
  startTime: string = '';
  endTime: string = '';

  constructor(summary: string, location: string, teacher: string, dateMs: number, startTime: string, endTime: string) {
    this.summary = summary;
    this.location = location;
    this.teacher = teacher;
    this.dateMs = dateMs;
    this.startTime = startTime;
    this.endTime = endTime;
  }
}

const DAY_MS: number = 86400000;

function stableExchangeId(item: ScheduleItem): string {
  const raw = `${item.term}|${item.name}|${item.weekday}|${item.startPeriod}|${item.endPeriod}|` +
    `${item.startWeek}|${item.endWeek}|${item.weekParity}|${item.location}|${item.teacher}`;
  let hash = 2166136261;
  for (let i = 0; i < raw.length; i++) {
    hash = Math.imul(hash ^ raw.charCodeAt(i), 16777619) >>> 0;
  }
  return `ex-${hash.toString(16).padStart(8, '0')}`;
}

function asObj(value: Object | null | undefined): Record<string, Object | null> | null {
  if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, Object | null>;
}

function readStr(obj: Record<string, Object | null>, prop: string): string | null {
  const v = obj[prop];
  return typeof v === 'string' ? v : null;
}

function readInt(obj: Record<string, Object | null>, prop: string): number | null {
  const v = obj[prop];
  if (typeof v === 'number' && Number.isFinite(v)) {
    return Math.trunc(v);
  }
  if (typeof v === 'string') {
    const trimmed = v.trim();
    if (/^-?\d+$/.test(trimmed)) {
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) ? parsed : null;
    }
  }
  return null;
}

function readDouble(obj: Record<string, Object | null>, prop: string): number | null {
  const v = obj[prop];
  if (typeof v === 'number' && Number.isFinite(v)) {
    return v;
  }
  if (typeof v === 'string') {
    const trimmed = v.trim();
    if (trimmed.length > 0) {
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) ? parsed : null;
    }
  }
  return null;
}

function normalizeClock(raw: string | null): string | null {
  let s = (raw ?? '').trim();
  if (s.length === 4 && s.charAt(1) === ':') {
    s = `0${s}`;
  }
  if (s.length > 5 && s.charAt(2) === ':') {
    s = s.substring(0, 5);
  }
  return Timetable.isValidTime(s) ? s : null;
}

function normalizeHexColor(raw: string | null): string {
  const s = (raw ?? '').trim();
  if (s.length === 0) {
    return '';
  }
  let normalized = s;
  if (normalized.startsWith('#') && normalized.length === 9) {
    normalized = `#${normalized.substring(3)}`;
  }
  if (/^#[0-9A-Fa-f]{6}$/.test(normalized)) {
    return normalized.toUpperCase();
  }
  return '';
}

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function clockToMinutes(clock: string): number {
  if (!Timetable.isValidTime(clock)) {
    return -1;
  }
  return Number(clock.substring(0, 2)) * 60 + Number(clock.substring(3, 5));
}

function resolvePeriodStart(periods: PeriodSlot[], period: number): string {
  return Timetable.periodTime(periods, period)?.startTime ?? '08:00';
}

function resolvePeriodEnd(periods: PeriodSlot[], period: number): string {
  return Timetable.periodTime(periods, period)?.endTime ?? '09:40';
}

export function looksLikeWakeUpSchedule(text: string): boolean {
  const lines = text
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .split('\n')
    .map((l: string) => l.trim().replace(/^\uFEFF/, ''))
    .filter((l: string) => l.length > 0);
  if (lines.length < 4) {
    return false;
  }
  return lines[0].startsWith('{') && lines[1].startsWith('[') && lines[2].startsWith('{') && lines[3].startsWith('[');
}

export function looksLikeIcsSchedule(text: string): boolean {
  return text.indexOf('BEGIN:VCALENDAR') >= 0 || text.indexOf('BEGIN:VEVENT') >= 0;
}

// ---------------- WakeUp (.wakeup_schedule 5 行 NDJSON) ----------------

function parseTimeDetails(json: string, warnings: string[]): PeriodSlot[] {
  const result: PeriodSlot[] = [];
  try {
    const parsed = JSON.parse(json) as Object;
    if (!Array.isArray(parsed)) {
      return result;
    }
    for (const elRaw of parsed as Object[]) {
      const el = asObj(elRaw);
      if (el === null) {
        continue;
      }
      const node = readInt(el, 'node') ?? readInt(el, 'section') ?? readInt(el, 'period') ?? 0;
      const start = normalizeClock(readStr(el, 'startTime'));
      const end = normalizeClock(readStr(el, 'endTime'));
      if (node < 1 || node > Timetable.MAX_PERIOD || start === null || end === null) {
        continue;
      }
      const slot = new PeriodSlot();
      slot.period = node;
      slot.startTime = start;
      slot.endTime = end;
      result.push(slot);
    }
    result.sort((a: PeriodSlot, b: PeriodSlot) => a.period - b.period);
    if (result.length > 0) {
      for (let i = 0; i < result.length; i++) {
        if (result[i].period !== i + 1) {
          return [];
        }
      }
      return result;
    }
  } catch (_) {
    warnings.push('WakeUp 时间段配置（第 2 行）解析失败，已沿用当前节次时间表');
  }
  return result;
}

function addWakeUpEntry(
  el: Record<string, Object | null>,
  name: string,
  color: string,
  credit: number,
  note: string,
  term: number,
  periods: PeriodSlot[],
  items: ScheduleItem[]
): void {
  const day = readInt(el, 'day') ?? readInt(el, 'weekday') ?? 0;
  if (day < 1 || day > 7) {
    return;
  }
  const startPeriod = readInt(el, 'startNode') ?? readInt(el, 'startSection') ?? readInt(el, 'startPeriod') ?? 0;
  const step = readInt(el, 'step');
  const endPeriod = readInt(el, 'endNode') ?? readInt(el, 'endSection') ?? readInt(el, 'endPeriod') ??
    (step !== null && step > 0 ? startPeriod + step - 1 : startPeriod);
  if (startPeriod < 1 || endPeriod < startPeriod || endPeriod > Timetable.MAX_PERIOD) {
    return;
  }

  const room = (readStr(el, 'room') ?? readStr(el, 'position') ?? readStr(el, 'location') ?? '').trim();
  const teacher = (readStr(el, 'teacher') ?? '').trim();

  const segments: Array<[number, number, WeekParity]> = [];
  if (Array.isArray(el['weeks'])) {
    const rawWeeks: number[] = [];
    for (const w of el['weeks'] as Object[]) {
      if (typeof w === 'number' && Number.isFinite(w)) {
        rawWeeks.push(Math.trunc(w));
      }
    }
    for (const seg of Timetable.compressWeeksToSegments(rawWeeks)) {
      segments.push([seg.startWeek, seg.endWeek, seg.parity]);
    }
  } else {
    const startWeek = readInt(el, 'startWeek') ?? 1;
    const endWeek = readInt(el, 'endWeek') ?? startWeek;
    if (startWeek < 1 || endWeek < startWeek || endWeek > Timetable.MAX_WEEK) {
      return;
    }
    const typeVal = readInt(el, 'type') ?? 0;
    const parity = typeVal === 1 ? WeekParity.Odd : (typeVal === 2 ? WeekParity.Even : WeekParity.Every);
    segments.push([startWeek, endWeek, parity]);
  }

  const startTime = resolvePeriodStart(periods, startPeriod);
  const endTime = resolvePeriodEnd(periods, endPeriod);

  for (const seg of segments) {
    const item = new ScheduleItem();
    item.name = name;
    item.teacher = teacher;
    item.location = room;
    item.weekday = day;
    item.startPeriod = startPeriod;
    item.endPeriod = endPeriod;
    item.startWeek = seg[0];
    item.endWeek = seg[1];
    item.weekParity = seg[2];
    item.startTime = startTime;
    item.endTime = endTime;
    item.term = term;
    item.customColor = color;
    item.credit = credit > 0 ? credit : 0;
    item.note = note;
    item.id = stableExchangeId(item);
    items.push(item);
  }
}

export function parseWakeUpSchedule(
  text: string,
  term: number,
  periods?: PeriodSlot[]
): WakeUpImportResult {
  const result = new WakeUpImportResult();
  if (text.trim().length === 0) {
    result.warnings.push('文件内容为空');
    return result;
  }

  const lines = text
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .split('\n')
    .map((l: string) => l.trim().replace(/^\uFEFF/, ''))
    .filter((l: string) => l.length > 0);

  if (lines.length < 4) {
    result.warnings.push(`格式不是标准的 WakeUp 课表文件（需要 4~5 行 JSON，当前仅 ${lines.length} 行）`);
    return result;
  }

  result.periods = parseTimeDetails(lines[1], result.warnings);
  const effectivePeriods = result.periods.length > 0
    ? result.periods
    : (periods && periods.length > 0 ? periods : defaultPeriods());

  try {
    const cfg = asObj(JSON.parse(lines[2]) as Object);
    if (cfg !== null) {
      result.tableName = (readStr(cfg, 'tableName') ?? '').trim();
      const rawDate = (readStr(cfg, 'startDate') ?? '').trim();
      if (rawDate.length > 0) {
        const ms = parseLocalDateTime(`${rawDate} 00:00`);
        if (ms !== null) {
          result.termStartDate = dateKey(mondayOf(new Date(ms)));
        }
      }
      const maxWeek = readInt(cfg, 'maxWeek') ?? readInt(cfg, 'weekCount') ?? 20;
      if (maxWeek > 0 && maxWeek <= Timetable.MAX_WEEK) {
        result.totalWeeks = maxWeek;
      }
    }
  } catch (_) {
  }

  const hasLine5Array = lines.length >= 5 && lines[4].startsWith('[');
  if (hasLine5Array) {
    const baseMap: Map<number, CourseBaseInfo> = new Map<number, CourseBaseInfo>();
    try {
      const bases = JSON.parse(lines[3]) as Object;
      if (Array.isArray(bases)) {
        for (const raw of bases as Object[]) {
          const el = asObj(raw);
          if (el === null) continue;
          const id = readInt(el, 'id');
          const name = (readStr(el, 'courseName') ?? readStr(el, 'name') ?? '').trim();
          if (id === null || name.length === 0) continue;
          const color = normalizeHexColor(readStr(el, 'color'));
          const credit = readDouble(el, 'credit') ?? 0;
          const note = (readStr(el, 'note') ?? '').trim();
          baseMap.set(id, new CourseBaseInfo(name, color, credit > 0 ? credit : 0, note));
        }
      }
    } catch (_) {
      result.warnings.push('WakeUp 课程基础表（第 4 行）解析失败');
    }

    try {
      const details = JSON.parse(lines[4]) as Object;
      if (Array.isArray(details)) {
        for (const raw of details as Object[]) {
          const el = asObj(raw);
          if (el === null) continue;
          const id = readInt(el, 'id');
          const info = id !== null ? baseMap.get(id) : undefined;
          const name = (info?.name ?? readStr(el, 'courseName') ?? readStr(el, 'name') ?? '').trim();
          if (name.length === 0) continue;
          addWakeUpEntry(
            el,
            name,
            info?.color ?? '',
            info?.credit ?? 0,
            info?.note ?? '',
            term,
            effectivePeriods,
            result.items
          );
        }
      }
    } catch (_) {
      result.warnings.push('WakeUp 课程排期表（第 5 行）解析失败');
    }
  }

  if (!hasLine5Array || result.items.length === 0) {
    try {
      const flat = JSON.parse(lines[3]) as Object;
      if (Array.isArray(flat)) {
        for (const raw of flat as Object[]) {
          const el = asObj(raw);
          if (el === null) continue;
          const name = (readStr(el, 'courseName') ?? readStr(el, 'name') ?? '').trim();
          if (name.length === 0) continue;
          const color = normalizeHexColor(readStr(el, 'color'));
          const credit = readDouble(el, 'credit') ?? 0;
          const note = (readStr(el, 'note') ?? '').trim();
          addWakeUpEntry(el, name, color, credit > 0 ? credit : 0, note, term, effectivePeriods, result.items);
        }
      }
    } catch (_) {
      if (!hasLine5Array) {
        result.warnings.push('WakeUp 扁平课程数组解析失败');
      }
    }
  }

  return result;
}

function inferClassMinutes(periods: PeriodSlot[]): number {
  for (const p of periods) {
    if (Timetable.isPeriodDisabled(p)) {
      continue;
    }
    const s = clockToMinutes(p.startTime);
    const e = clockToMinutes(p.endTime);
    if (s >= 0 && e > s) {
      return e - s;
    }
  }
  return 45;
}

export function exportWakeUpSchedule(
  items: ScheduleItem[],
  periods: PeriodSlot[],
  termStartDate: string = '',
  tableName: string = '我的课表',
  totalWeeks: number = 20
): string {
  const activePeriods = Timetable.normalizePeriods(periods);
  const courseLen = inferClassMinutes(activePeriods);
  const parsedStart = termStartDate.trim().length > 0 ? parseLocalDateTime(`${termStartDate.trim()} 00:00`) : null;
  const startDate = parsedStart !== null
    ? dateKey(mondayOf(new Date(parsedStart)))
    : dateKey(mondayOf(new Date()));

  const line1Obj: Record<string, Object> = {
    'courseLen': courseLen,
    'id': 1,
    'name': '默认时间表',
    'sameBreakLen': false,
    'sameLen': true,
    'theBreakLen': 10
  };

  const line2Arr: Record<string, Object>[] = activePeriods.map((p: PeriodSlot): Record<string, Object> => ({
    'endTime': p.endTime,
    'node': p.period,
    'startTime': p.startTime,
    'timeTable': 1
  }));

  const clampedWeeks = Math.max(1, Math.min(Timetable.MAX_WEEK, Math.floor(totalWeeks)));
  const line3Obj: Record<string, Object> = {
    'background': '',
    'courseTextColor': -1,
    'id': 1,
    'maxWeek': clampedWeeks,
    'nodes': activePeriods.length,
    'showOtherWeekCourse': true,
    'showSat': true,
    'showSun': true,
    'startDate': startDate,
    'sundayFirst': false,
    'tableName': tableName.trim().length > 0 ? tableName.trim() : '我的课表',
    'timeTable': 1,
    'type': 0
  };

  const groupMap: Map<string, WakeUpCourseGroup> = new Map<string, WakeUpCourseGroup>();
  const groups: WakeUpCourseGroup[] = [];
  for (const item of items) {
    const cleanName = item.name.trim();
    if (cleanName.length === 0) {
      continue;
    }
    const key = cleanName.toLowerCase();
    let grp = groupMap.get(key);
    if (grp === undefined) {
      grp = new WakeUpCourseGroup(groups.length, cleanName, []);
      groupMap.set(key, grp);
      groups.push(grp);
    }
    grp.items.push(item);
  }

  const line4Arr: Record<string, Object>[] = [];
  const line5Arr: Record<string, Object>[] = [];
  for (const g of groups) {
    const first = g.items[0];
    const custom = normalizeHexColor(first.customColor);
    const color = custom.length > 0 ? custom : coursePaletteFor(g.name, false).accent;
    line4Arr.push({
      'color': color,
      'courseName': g.name,
      'credit': first.credit,
      'id': g.id,
      'note': first.note,
      'tableId': 1
    });
    for (const it of g.items) {
      const parityType = it.weekParity === WeekParity.Odd ? 1 : (it.weekParity === WeekParity.Even ? 2 : 0);
      line5Arr.push({
        'day': it.weekday,
        'endWeek': it.endWeek,
        'id': g.id,
        'level': 0,
        'ownTime': false,
        'room': it.location,
        'startNode': it.startPeriod,
        'startTime': it.startTime,
        'startWeek': it.startWeek,
        'step': Math.max(1, it.endPeriod - it.startPeriod + 1),
        'tableId': 1,
        'teacher': it.teacher,
        'type': parityType
      });
    }
  }

  return [
    JSON.stringify(line1Obj),
    JSON.stringify(line2Arr),
    JSON.stringify(line3Obj),
    JSON.stringify(line4Arr),
    JSON.stringify(line5Arr)
  ].join('\n');
}

// ---------------- iCalendar (.ics RFC 5545) ----------------

function unfoldIcsLines(content: string): string[] {
  const rawLines = content.replace(/\r\n/g, '\n').replace(/\r/g, '\n').split('\n');
  const result: string[] = [];
  for (const line of rawLines) {
    if (line.length > 0 && (line.charAt(0) === ' ' || line.charAt(0) === '\t') && result.length > 0) {
      result[result.length - 1] = `${result[result.length - 1]}${line.substring(1)}`;
    } else if (line.length > 0) {
      result.push(line);
    }
  }
  return result;
}

function escapeIcsText(text: string): string {
  return text
    .replace(/\\/g, '\\\\')
    .replace(/;/g, '\\;')
    .replace(/,/g, '\\,')
    .replace(/\r\n/g, '\\n')
    .replace(/\n/g, '\\n');
}

function unescapeIcsText(text: string): string {
  return text
    .replace(/\\n/g, '\n')
    .replace(/\\N/g, '\n')
    .replace(/\\,/g, ',')
    .replace(/\\;/g, ';')
    .replace(/\\\\/g, '\\');
}

function parseIcsDateTime(raw: string): Date | null {
  const s = raw.trim();
  const utcMatch = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$/.exec(s);
  if (utcMatch !== null) {
    const utcMs = Date.UTC(
      Number(utcMatch[1]),
      Number(utcMatch[2]) - 1,
      Number(utcMatch[3]),
      Number(utcMatch[4]),
      Number(utcMatch[5]),
      Number(utcMatch[6])
    );
    const bjDate = new Date(utcMs + 8 * 3600000);
    return new Date(
      bjDate.getUTCFullYear(),
      bjDate.getUTCMonth(),
      bjDate.getUTCDate(),
      bjDate.getUTCHours(),
      bjDate.getUTCMinutes(),
      bjDate.getUTCSeconds()
    );
  }
  const localMatch = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})$/.exec(s);
  if (localMatch !== null) {
    return new Date(
      Number(localMatch[1]),
      Number(localMatch[2]) - 1,
      Number(localMatch[3]),
      Number(localMatch[4]),
      Number(localMatch[5]),
      Number(localMatch[6])
    );
  }
  const dateOnlyMatch = /^(\d{4})(\d{2})(\d{2})$/.exec(s);
  if (dateOnlyMatch !== null) {
    return new Date(
      Number(dateOnlyMatch[1]),
      Number(dateOnlyMatch[2]) - 1,
      Number(dateOnlyMatch[3]),
      0, 0, 0
    );
  }
  return null;
}

function expandRRuleDates(startDate: Date, rrule: string): Date[] {
  const baseDate = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate());
  if (rrule.trim().length === 0) {
    return [baseDate];
  }
  const parts: Map<string, string> = new Map<string, string>();
  for (const seg of rrule.split(';')) {
    const eq = seg.indexOf('=');
    if (eq > 0) {
      parts.set(seg.substring(0, eq).trim().toUpperCase(), seg.substring(eq + 1).trim());
    }
  }
  if ((parts.get('FREQ') ?? '').toUpperCase() !== 'WEEKLY') {
    return [baseDate];
  }
  const ivRaw = Number(parts.get('INTERVAL') ?? '1');
  const interval = Number.isFinite(ivRaw) && ivRaw >= 1 ? Math.min(Math.floor(ivRaw), 4) : 1;
  const cntRaw = Number(parts.get('COUNT') ?? `${Timetable.MAX_WEEK}`);
  const maxCount = Number.isFinite(cntRaw) && cntRaw >= 1 ? Math.min(Math.floor(cntRaw), Timetable.MAX_WEEK) : Timetable.MAX_WEEK;

  let untilMs = 0;
  const untilRaw = parts.get('UNTIL') ?? '';
  if (untilRaw.length > 0) {
    const untilDt = parseIcsDateTime(untilRaw);
    if (untilDt !== null) {
      untilMs = new Date(untilDt.getFullYear(), untilDt.getMonth(), untilDt.getDate()).getTime();
    }
  }

  const dates: Date[] = [];
  for (let i = 0; i < maxCount; i++) {
    const d = new Date(baseDate.getTime());
    d.setDate(baseDate.getDate() + i * 7 * interval);
    if (untilMs > 0 && d.getTime() > untilMs) {
      break;
    }
    dates.push(d);
  }
  return dates.length > 0 ? dates : [baseDate];
}

function extractTeacherFromDescription(description: string): string {
  if (description.trim().length === 0) {
    return '';
  }
  const m = /(?:教师|老师|任课教师|Teacher)[：:\s]+([^\r\n,;，；]+)/i.exec(description);
  return m !== null ? m[1].trim() : '';
}

function matchPeriodsByClock(periods: PeriodSlot[], startClock: string, endClock: string): number[] {
  const startMin = clockToMinutes(startClock);
  const endMin = clockToMinutes(endClock);
  if (periods.length === 0 || startMin < 0 || endMin <= startMin) {
    return [1, 2];
  }
  let bestStart = 1;
  let bestStartDiff = 100000;
  let bestEnd = 1;
  let bestEndDiff = 100000;
  for (const p of periods) {
    if (Timetable.isPeriodDisabled(p)) {
      continue;
    }
    const ps = clockToMinutes(p.startTime);
    const pe = clockToMinutes(p.endTime);
    const sd = Math.abs(ps - startMin);
    if (sd < bestStartDiff) {
      bestStartDiff = sd;
      bestStart = p.period;
    }
    const ed = Math.abs(pe - endMin);
    if (ed < bestEndDiff) {
      bestEndDiff = ed;
      bestEnd = p.period;
    }
  }
  if (bestEnd < bestStart) {
    bestEnd = bestStart;
  }
  return [bestStart, bestEnd];
}

export function parseIcsSchedule(
  text: string,
  term: number,
  periods: PeriodSlot[],
  knownTermStartDate: string = ''
): IcsImportResult {
  const result = new IcsImportResult();
  if (text.trim().length === 0) {
    result.warnings.push('ICS 文件内容为空');
    return result;
  }

  const unfolded = unfoldIcsLines(text);
  const occurrences: IcsOccurrence[] = [];

  let inEvent = false;
  let summary = '';
  let location = '';
  let description = '';
  let rrule = '';
  let dtStart: Date | null = null;
  let dtEnd: Date | null = null;

  for (const line of unfolded) {
    const upper = line.toUpperCase();
    if (upper === 'BEGIN:VEVENT') {
      inEvent = true;
      summary = '';
      location = '';
      description = '';
      rrule = '';
      dtStart = null;
      dtEnd = null;
      continue;
    }
    if (upper === 'END:VEVENT') {
      if (inEvent && summary.trim().length > 0 && dtStart !== null) {
        const st = dtStart;
        const ed = dtEnd !== null && dtEnd.getTime() > st.getTime()
          ? dtEnd
          : new Date(st.getTime() + 90 * 60000);
        const teacher = extractTeacherFromDescription(description);
        const startClock = `${padTwo(st.getHours())}:${padTwo(st.getMinutes())}`;
        const endClock = `${padTwo(ed.getHours())}:${padTwo(ed.getMinutes())}`;

        for (const d of expandRRuleDates(st, rrule)) {
          occurrences.push(new IcsOccurrence(
            summary.trim(),
            location.trim(),
            teacher,
            d.getTime(),
            startClock,
            endClock
          ));
        }
      }
      inEvent = false;
      continue;
    }
    if (!inEvent) {
      continue;
    }
    const colon = line.indexOf(':');
    if (colon <= 0) {
      continue;
    }
    const keyPart = line.substring(0, colon);
    const valPart = line.substring(colon + 1);
    const semi = keyPart.indexOf(';');
    const propName = (semi > 0 ? keyPart.substring(0, semi) : keyPart).trim().toUpperCase();

    if (propName === 'SUMMARY') {
      summary = unescapeIcsText(valPart);
    } else if (propName === 'LOCATION') {
      location = unescapeIcsText(valPart);
    } else if (propName === 'DESCRIPTION') {
      description = unescapeIcsText(valPart);
    } else if (propName === 'RRULE') {
      rrule = valPart.trim();
    } else if (propName === 'DTSTART') {
      dtStart = parseIcsDateTime(valPart);
    } else if (propName === 'DTEND') {
      dtEnd = parseIcsDateTime(valPart);
    }
  }

  if (occurrences.length === 0) {
    result.warnings.push('未在 ICS 文件中解析出任何课程日程（VEVENT）');
    return result;
  }

  let earliestMs = occurrences[0].dateMs;
  for (const occ of occurrences) {
    if (occ.dateMs < earliestMs) {
      earliestMs = occ.dateMs;
    }
  }
  const earliestMonday = mondayOf(new Date(earliestMs));
  let baseMonday = earliestMonday;
  if (knownTermStartDate.trim().length > 0) {
    const knownMs = parseLocalDateTime(`${knownTermStartDate.trim()} 00:00`);
    if (knownMs !== null) {
      const knownMonday = mondayOf(new Date(knownMs));
      if (knownMonday.getTime() <= earliestMonday.getTime()) {
        baseMonday = knownMonday;
      }
    }
  }
  result.inferredTermStartDate = dateKey(baseMonday);

  const activePeriods = Timetable.normalizePeriods(periods);
  const groups: Map<string, IcsOccurrence[]> = new Map<string, IcsOccurrence[]>();
  for (const occ of occurrences) {
    const dayOffset = Math.round((occ.dateMs - baseMonday.getTime()) / DAY_MS);
    const weekday = (dayOffset % 7) + 1;
    const key = `${occ.summary}\u0000${occ.location}\u0000${occ.teacher}\u0000${weekday}\u0000${occ.startTime}\u0000${occ.endTime}`;
    const list = groups.get(key);
    if (list !== undefined) {
      list.push(occ);
    } else {
      groups.set(key, [occ]);
    }
  }

  groups.forEach((group: IcsOccurrence[]) => {
    const sample = group[0];
    const sampleOffset = Math.round((sample.dateMs - baseMonday.getTime()) / DAY_MS);
    const weekday = (sampleOffset % 7) + 1;
    const weeks: number[] = [];
    for (const occ of group) {
      const offset = Math.round((occ.dateMs - baseMonday.getTime()) / DAY_MS);
      const weekNo = Math.floor(offset / 7) + 1;
      if (weekNo >= 1 && weekNo <= Timetable.MAX_WEEK) {
        weeks.push(weekNo);
      }
    }
    if (weeks.length === 0) {
      return;
    }
    const range = matchPeriodsByClock(activePeriods, sample.startTime, sample.endTime);
    for (const seg of Timetable.compressWeeksToSegments(weeks)) {
      const item = new ScheduleItem();
      item.name = sample.summary;
      item.teacher = sample.teacher;
      item.location = sample.location;
      item.weekday = weekday;
      item.startPeriod = range[0];
      item.endPeriod = range[1];
      item.startWeek = seg.startWeek;
      item.endWeek = seg.endWeek;
      item.weekParity = seg.parity;
      item.startTime = sample.startTime;
      item.endTime = sample.endTime;
      item.term = term;
      item.id = stableExchangeId(item);
      result.items.push(item);
    }
  });

  return result;
}

export function exportIcsSchedule(
  items: ScheduleItem[],
  periods: PeriodSlot[],
  termStartDate: string = '',
  overrides: ScheduleOverride[] = [],
  totalWeeks: number = 20,
  calendarName: string = '大学课程表'
): string {
  const parsedStart = termStartDate.trim().length > 0 ? parseLocalDateTime(`${termStartDate.trim()} 00:00`) : null;
  const startDate = parsedStart !== null ? mondayOf(new Date(parsedStart)) : mondayOf(new Date());
  const startDateStr = dateKey(startDate);
  const weeks = Math.max(1, Math.min(Timetable.MAX_WEEK, Math.floor(totalWeeks)));
  const activePeriods = Timetable.normalizePeriods(periods);

  const itemById: Map<string, ScheduleItem> = new Map<string, ScheduleItem>();
  for (const item of items) {
    if (!itemById.has(item.id)) {
      itemById.set(item.id, item);
    }
  }

  const now = new Date();
  const stamp = `${now.getUTCFullYear()}${padTwo(now.getUTCMonth() + 1)}${padTwo(now.getUTCDate())}` +
    `T${padTwo(now.getUTCHours())}${padTwo(now.getUTCMinutes())}${padTwo(now.getUTCSeconds())}Z`;

  const lines: string[] = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//UniversityTodos//Timetable//ZH',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    `X-WR-CALNAME:${escapeIcsText(calendarName)}`,
    'X-WR-TIMEZONE:Asia/Shanghai',
    'BEGIN:VTIMEZONE',
    'TZID:Asia/Shanghai',
    'BEGIN:STANDARD',
    'TZOFFSETFROM:+0800',
    'TZOFFSETTO:+0800',
    'TZNAME:CST',
    'DTSTART:19700101T000000',
    'END:STANDARD',
    'END:VTIMEZONE'
  ];

  const totalDays = weeks * 7;
  for (let d = 0; d < totalDays; d++) {
    const dayDate = new Date(startDate.getTime());
    dayDate.setDate(startDate.getDate() + d);
    const sessions: ClassSession[] = Timetable.sessionsForDate(
      items,
      activePeriods,
      dayDate,
      startDateStr,
      0,
      overrides
    );
    for (const s of sessions) {
      const compactDate = s.date.replace(/-/g, '');
      const dtStart = `${compactDate}T${s.startTime.replace(':', '')}00`;
      const dtEnd = `${compactDate}T${s.endTime.replace(':', '')}00`;
      const src = itemById.get(s.scheduleItemId);
      lines.push('BEGIN:VEVENT');
      lines.push(`UID:${escapeIcsText(s.id)}@universitytodos`);
      lines.push(`DTSTAMP:${stamp}`);
      lines.push(`DTSTART;TZID=Asia/Shanghai:${dtStart}`);
      lines.push(`DTEND;TZID=Asia/Shanghai:${dtEnd}`);
      lines.push(`SUMMARY:${escapeIcsText(s.name)}`);
      if (s.location.trim().length > 0) {
        lines.push(`LOCATION:${escapeIcsText(s.location)}`);
      }
      const descParts: string[] = [];
      if (s.teacher.trim().length > 0) {
        descParts.push(`教师：${s.teacher.trim()}`);
      } else if (src && src.teacher.trim().length > 0) {
        descParts.push(`教师：${src.teacher.trim()}`);
      }
      if (src !== undefined) {
        descParts.push(`第 ${src.startPeriod}-${src.endPeriod} 节`);
        if (src.note.trim().length > 0) {
          descParts.push(src.note.trim());
        }
      }
      if (descParts.length > 0) {
        lines.push(`DESCRIPTION:${escapeIcsText(descParts.join('\n'))}`);
      }
      lines.push('END:VEVENT');
    }
  }

  lines.push('END:VCALENDAR');
  return `${lines.join('\r\n')}\r\n`;
}
