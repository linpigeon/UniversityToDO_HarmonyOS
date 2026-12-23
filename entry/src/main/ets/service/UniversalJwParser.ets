import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { dateKey, mondayOf, parseLocalDateTime } from '../common/DateUtils';
import { Timetable } from './Timetable';
import { ParsedSchedule, parseSnapshot, parseWeekRange, WeekSegment } from './ZhengfangParser';

export enum JwSystemKind {
  Unknown = 0,
  Zhengfang = 1,
  Qiangzhi = 2,
  ShuweiEams = 3,
  Urp = 4,
  Kingosoft = 5,
  JinzhiEhall = 6,
  AdapterScriptJson = 7,
  Ntss = 8
}

export class UniversalJwParseResult {
  detectedSystem: JwSystemKind = JwSystemKind.Unknown;
  systemLabel: string = '';
  items: ScheduleItem[] = [];
  inferredPeriods: PeriodSlot[] = [];
  inferredTermStartDate: string = '';
  inferredTotalWeeks: number = 0;
  warnings: string[] = [];

  constructor(
    detectedSystem: JwSystemKind = JwSystemKind.Unknown,
    systemLabel: string = '',
    items: ScheduleItem[] = [],
    inferredPeriods: PeriodSlot[] = [],
    inferredTermStartDate: string = '',
    inferredTotalWeeks: number = 0,
    warnings: string[] = []
  ) {
    this.detectedSystem = detectedSystem;
    this.systemLabel = systemLabel;
    this.items = items;
    this.inferredPeriods = inferredPeriods;
    this.inferredTermStartDate = inferredTermStartDate;
    this.inferredTotalWeeks = inferredTotalWeeks;
    this.warnings = warnings;
  }
}

class NtssLocationGroup {
  room: string = '';
  weeks: number[] = [];

  constructor(room: string, weeks: number[]) {
    this.room = room;
    this.weeks = weeks;
  }
}

class ShuweiRawSlot {
  name: string = '';
  teacher: string = '';
  room: string = '';
  mask: string = '';
  weekday: number = 1;
  period: number = 1;

  constructor(name: string, teacher: string, room: string, mask: string, weekday: number, period: number) {
    this.name = name;
    this.teacher = teacher;
    this.room = room;
    this.mask = mask;
    this.weekday = weekday;
    this.period = period;
  }
}

class CleanedNtssName {
  name: string = '';
  trailingTag: string = '';

  constructor(name: string, trailingTag: string) {
    this.name = name;
    this.trailingTag = trailingTag;
  }
}

export function getJwSystemLabel(kind: JwSystemKind): string {
  switch (kind) {
    case JwSystemKind.Zhengfang:
      return '正方教务';
    case JwSystemKind.Qiangzhi:
      return '强智教务';
    case JwSystemKind.ShuweiEams:
      return '树维 / EAMS 教务';
    case JwSystemKind.Urp:
      return 'URP 教务';
    case JwSystemKind.Kingosoft:
      return '青果教务';
    case JwSystemKind.JinzhiEhall:
      return '金智 / ehall 教务';
    case JwSystemKind.AdapterScriptJson:
      return '通用 JS 适配脚本';
    case JwSystemKind.Ntss:
      return '乘方新教务（NTSS）';
    default:
      return '通用教务表格';
  }
}

function decodeHtmlEntities(raw: string): string {
  return raw.replace(/&(?:#(\d+)|#x([0-9a-fA-F]+)|([a-zA-Z]+));/g,
    (full: string, dec: string, hex: string, named: string): string => {
      if (dec) {
        const code = Number(dec);
        return Number.isFinite(code) && code > 0 ? String.fromCharCode(code) : full;
      }
      if (hex) {
        const code = parseInt(hex, 16);
        return Number.isFinite(code) && code > 0 ? String.fromCharCode(code) : full;
      }
      switch (named.toLowerCase()) {
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'amp':
          return '&';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'nbsp':
          return ' ';
        default:
          return full;
      }
    });
}

function stripHtml(html: string): string {
  const noTags = html.replace(/<[^>]+>/g, ' ');
  const decoded = decodeHtmlEntities(noTags).replace(/\u00A0/g, ' ');
  return decoded.replace(/\s+/g, ' ').trim();
}

function stableScheduleId(item: ScheduleItem): string {
  const raw = `${item.term}|${item.name}|${item.weekday}|${item.startPeriod}|${item.endPeriod}|` +
    `${item.startWeek}|${item.endWeek}|${item.weekParity}|${item.location}|${item.teacher}`;
  let hash = 2166136261;
  for (let i = 0; i < raw.length; i++) {
    hash = Math.imul(hash ^ raw.charCodeAt(i), 16777619) >>> 0;
  }
  return `jw-${hash.toString(16).padStart(8, '0')}`;
}

function readStringProp(obj: Record<string, Object | null>, prop: string): string | null {
  const val = obj[prop];
  if (typeof val === 'string') {
    return val;
  }
  return null;
}

function readIntProp(obj: Record<string, Object | null>, prop: string): number | null {
  const val = obj[prop];
  if (typeof val === 'number' && Number.isFinite(val)) {
    return Math.trunc(val);
  }
  if (typeof val === 'string') {
    const trimmed = val.trim();
    if (/^-?\d+$/.test(trimmed)) {
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) ? parsed : null;
    }
  }
  return null;
}

function readDoubleProp(obj: Record<string, Object | null>, prop: string): number | null {
  const val = obj[prop];
  if (typeof val === 'number' && Number.isFinite(val)) {
    return val;
  }
  if (typeof val === 'string') {
    const trimmed = val.trim();
    if (trimmed.length > 0) {
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) ? parsed : null;
    }
  }
  return null;
}

function asObjectRecord(value: Object | null | undefined): Record<string, Object | null> | null {
  if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, Object | null>;
}

function looksLikeAdapterCourseArray(arr: Object[]): boolean {
  if (arr.length === 0) {
    return false;
  }
  const first = asObjectRecord(arr[0]);
  if (first === null) {
    return false;
  }
  const hasName = first['name'] !== undefined || first['courseName'] !== undefined;
  const hasDay = first['day'] !== undefined || first['weekday'] !== undefined;
  return hasName && hasDay;
}

function looksLikeJinzhiRowArray(arr: Object[]): boolean {
  if (arr.length === 0) {
    return false;
  }
  const first = asObjectRecord(arr[0]);
  if (first === null) {
    return false;
  }
  const hasKcm = first['KCM'] !== undefined || first['kcm'] !== undefined;
  const hasSkxq = first['SKXQ'] !== undefined || first['skxq'] !== undefined;
  return hasKcm && hasSkxq;
}

function findJinzhiRows(root: Record<string, Object | null>): Object[] | null {
  const datas = asObjectRecord(root['datas']);
  if (datas !== null) {
    for (const key of Object.keys(datas)) {
      const entry = asObjectRecord(datas[key]);
      if (entry !== null && Array.isArray(entry['rows'])) {
        const rows = entry['rows'] as Object[];
        if (looksLikeJinzhiRowArray(rows)) {
          return rows;
        }
      }
    }
  }
  if (Array.isArray(root['rows'])) {
    const topRows = root['rows'] as Object[];
    if (looksLikeJinzhiRowArray(topRows)) {
      return topRows;
    }
  }
  return null;
}

function findNtssDataArray(root: Record<string, Object | null>): Object[] | null {
  if (!Array.isArray(root['data'])) {
    return null;
  }
  const arr = root['data'] as Object[];
  if (arr.length === 0) {
    return null;
  }
  const first = asObjectRecord(arr[0]);
  if (first === null) {
    return null;
  }
  if (first['kcmc'] !== undefined && first['xq'] !== undefined &&
    (first['ps'] !== undefined || first['qssj'] !== undefined)) {
    return arr;
  }
  return null;
}

export function detectJwSystem(pageUrl: string, payload: string): JwSystemKind {
  const url = (pageUrl ?? '').trim();
  const text = (payload ?? '').trim();
  if (text.length === 0) {
    return JwSystemKind.Unknown;
  }
  const urlLower = url.toLowerCase();
  const textLower = text.toLowerCase();

  if (text.startsWith('{') || text.startsWith('[')) {
    try {
      const parsed = JSON.parse(text) as Object;
      if (Array.isArray(parsed) && looksLikeAdapterCourseArray(parsed as Object[])) {
        return JwSystemKind.AdapterScriptJson;
      }
      const root = asObjectRecord(parsed);
      if (root !== null) {
        if (Array.isArray(root['courses'])) {
          return JwSystemKind.AdapterScriptJson;
        }
        if (root['kbList'] !== undefined) {
          return JwSystemKind.Zhengfang;
        }
        if (root['dateList'] !== undefined || root['xkxx'] !== undefined) {
          return JwSystemKind.Urp;
        }
        if (findJinzhiRows(root) !== null) {
          return JwSystemKind.JinzhiEhall;
        }
        if (findNtssDataArray(root) !== null) {
          return JwSystemKind.Ntss;
        }
      }
    } catch (_) {
    }
  }

  if (urlLower.indexOf('/new/student/xsgrkb/') >= 0 ||
    textLower.indexOf('/new/student/xsgrkb/getcalendarweekdatas') >= 0 ||
    textLower.indexOf('kb-tips') >= 0) {
    return JwSystemKind.Ntss;
  }

  if (text.indexOf('new TaskActivity(') >= 0 ||
    urlLower.indexOf('coursetableforstd') >= 0 ||
    urlLower.indexOf('/eams/') >= 0) {
    return JwSystemKind.ShuweiEams;
  }

  if (urlLower.indexOf('/jsxsd/') >= 0 ||
    textLower.indexOf('class="kbcontent"') >= 0 ||
    textLower.indexOf("class='kbcontent'") >= 0 ||
    text.indexOf('湖南强智') >= 0) {
    return JwSystemKind.Qiangzhi;
  }

  if (urlLower.indexOf('znpk') >= 0 ||
    textLower.indexOf('kingosoft') >= 0 ||
    text.indexOf('青果软件') >= 0) {
    return JwSystemKind.Kingosoft;
  }

  if (urlLower.indexOf('jwglxt') >= 0 ||
    urlLower.indexOf('xskbcx') >= 0 ||
    text.indexOf('正方软件') >= 0 ||
    textLower.indexOf('kbgrid_table') >= 0) {
    return JwSystemKind.Zhengfang;
  }

  return JwSystemKind.Unknown;
}

function wrapZhengfang(parsed: ParsedSchedule, kind: JwSystemKind): UniversalJwParseResult {
  return new UniversalJwParseResult(
    kind,
    getJwSystemLabel(kind),
    parsed.items.slice(),
    [],
    '',
    0,
    parsed.warnings.slice()
  );
}

export function parseJwAuto(
  pageUrl: string,
  payload: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const kind = detectJwSystem(pageUrl, payload);

  let result: UniversalJwParseResult;
  switch (kind) {
    case JwSystemKind.AdapterScriptJson:
      result = parseAdapterScriptJson(payload, term, effectivePeriods);
      break;
    case JwSystemKind.Urp:
      result = parseUrpJson(payload, term, effectivePeriods);
      break;
    case JwSystemKind.JinzhiEhall:
      result = parseJinzhiJson(payload, term, effectivePeriods);
      break;
    case JwSystemKind.ShuweiEams:
      result = parseShuweiEamsHtml(payload, term, effectivePeriods);
      break;
    case JwSystemKind.Qiangzhi:
      result = parseQiangzhiHtml(payload, term, effectivePeriods);
      break;
    case JwSystemKind.Kingosoft:
      result = parseKingosoftHtml(payload, term, effectivePeriods);
      break;
    case JwSystemKind.Ntss:
      result = parseNtssPayload(payload, term, effectivePeriods);
      break;
    case JwSystemKind.Zhengfang:
      result = wrapZhengfang(parseSnapshot(payload, term, effectivePeriods), JwSystemKind.Zhengfang);
      break;
    default:
      result = wrapZhengfang(parseSnapshot(payload, term, effectivePeriods), JwSystemKind.Unknown);
      break;
  }

  const trimmed = payload.trim();
  if (result.items.length === 0 &&
    kind !== JwSystemKind.AdapterScriptJson &&
    kind !== JwSystemKind.Unknown &&
    !trimmed.startsWith('{') && !trimmed.startsWith('[')) {
    const fallback = parseSnapshot(payload, term, effectivePeriods);
    if (fallback.items.length > 0) {
      return wrapZhengfang(fallback, kind);
    }
  }

  return result;
}

function parseBitMaskWeeks(mask: string, oneBasedOffset: boolean): number[] {
  const weeks: number[] = [];
  if (mask.length === 0) {
    return weeks;
  }
  const startIdx = oneBasedOffset ? 1 : 0;
  for (let i = startIdx; i < mask.length; i++) {
    if (mask.charAt(i) !== '1') {
      continue;
    }
    const weekNo = oneBasedOffset ? i : i + 1;
    if (weekNo >= 1 && weekNo <= Timetable.MAX_WEEK) {
      weeks.push(weekNo);
    }
  }
  return weeks;
}

function compressConsecutiveInts(sorted: number[]): number[][] {
  const result: number[][] = [];
  if (sorted.length === 0) {
    return result;
  }
  let start = sorted[0];
  let prev = sorted[0];
  for (let i = 1; i < sorted.length; i++) {
    if (sorted[i] === prev + 1) {
      prev = sorted[i];
      continue;
    }
    result.push([start, prev]);
    start = prev = sorted[i];
  }
  result.push([start, prev]);
  return result;
}

function extractPeriodRangeFromRowHeader(header: string, slotRowIndex: number): number[] {
  const rangeMatch = /(\d{1,2})\s*[-~—至,，]\s*(\d{1,2})/.exec(header);
  if (rangeMatch !== null) {
    const s = Number(rangeMatch[1]);
    const e = Number(rangeMatch[2]);
    if (s >= 1 && e >= s && e <= Timetable.MAX_PERIOD) {
      return [s, e];
    }
  }
  const singleMatch = /(\d{1,2})/.exec(header);
  if (singleMatch !== null) {
    const n = Number(singleMatch[1]);
    if (n >= 1 && n <= Timetable.MAX_PERIOD) {
      return [n, n];
    }
  }
  const start = Math.min((slotRowIndex - 1) * 2 + 1, Timetable.MAX_PERIOD);
  const end = Math.min(start + 1, Timetable.MAX_PERIOD);
  return [start, end];
}

function escapeRegex(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function matchFontTitle(html: string, titles: string[]): string {
  for (const title of titles) {
    const pattern = new RegExp(`<font\\b[^>]*title=["']${escapeRegex(title)}["'][^>]*>([\\s\\S]*?)<\\/font>`, 'i');
    const m = pattern.exec(html);
    if (m !== null) {
      const v = stripHtml(m[1]);
      if (v.length > 0) {
        return v;
      }
    }
  }
  return '';
}

function resolvePeriodStart(periods: PeriodSlot[], period: number): string {
  return Timetable.periodTime(periods, period)?.startTime ?? '08:00';
}

function resolvePeriodEnd(periods: PeriodSlot[], period: number): string {
  return Timetable.periodTime(periods, period)?.endTime ?? '09:40';
}

// ---------------- 1. 强智教务（/jsxsd/xskb/ HTML） ----------------

export function parseQiangzhiHtml(
  html: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  if (html.trim().length === 0) {
    warnings.push('HTML 内容为空');
    return new UniversalJwParseResult(JwSystemKind.Qiangzhi, getJwSystemLabel(JwSystemKind.Qiangzhi), items, [], '', 0, warnings);
  }

  const tableMatch = /<table\b[^>]*id=["']kbtable["'][^>]*>([\s\S]*?)<\/table>/i.exec(html);
  const scope = tableMatch !== null ? tableMatch[1] : html;
  const rowRegex = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
  const cellRegex = /<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi;
  let slotRowIndex = 0;

  let rowMatch: RegExpExecArray | null = rowRegex.exec(scope);
  while (rowMatch !== null) {
    const rowHtml = rowMatch[1];
    const cells: string[] = [];
    cellRegex.lastIndex = 0;
    let cellMatch: RegExpExecArray | null = cellRegex.exec(rowHtml);
    while (cellMatch !== null) {
      cells.push(cellMatch[1]);
      cellMatch = cellRegex.exec(rowHtml);
    }
    if (cells.length >= 2) {
      const firstCellText = stripHtml(cells[0]);
      const secondCellText = stripHtml(cells[1]);
      if (firstCellText.indexOf('星期') < 0 &&
        firstCellText.indexOf('备注') < 0 &&
        secondCellText.indexOf('星期一') < 0) {
        const defaultRange = extractPeriodRangeFromRowHeader(firstCellText, ++slotRowIndex);
        for (let col = 1; col < cells.length && col <= 7; col++) {
          const tdHtml = cells[col];
          const contentMatch = /<div\b[^>]*class=["'][^"']*\bkbcontent\b[^"']*["'][^>]*>([\s\S]*?)<\/div>/i.exec(tdHtml);
          const blockHtml = contentMatch !== null ? contentMatch[1] : tdHtml;
          if (stripHtml(blockHtml).length === 0) {
            continue;
          }
          const parts = blockHtml.split(/-{4,}/);
          for (const part of parts) {
            if (stripHtml(part).length === 0) {
              continue;
            }
            parseQiangzhiCourseBlock(part, col, defaultRange, term, effectivePeriods, items, warnings);
          }
        }
      }
    }
    rowMatch = rowRegex.exec(scope);
  }

  return new UniversalJwParseResult(
    JwSystemKind.Qiangzhi,
    getJwSystemLabel(JwSystemKind.Qiangzhi),
    items,
    [],
    '',
    0,
    warnings
  );
}

function parseQiangzhiCourseBlock(
  blockHtml: string,
  weekday: number,
  defaultRange: number[],
  term: number,
  periods: PeriodSlot[],
  items: ScheduleItem[],
  warnings: string[]
): void {
  const teacher = matchFontTitle(blockHtml, ['老师', '教师']);
  let weekSectionRaw = matchFontTitle(blockHtml, ['周次(节次)', '周次']);
  const room = matchFontTitle(blockHtml, ['教室', '地点']);

  const cleanedLines = blockHtml
    .split(/<br\s*\/?>/i)
    .map((line: string) => stripHtml(line))
    .filter((line: string) => line.length > 0);
  if (cleanedLines.length === 0) {
    return;
  }
  const name = cleanedLines[0];
  if (name.length === 0 || name === '&nbsp;') {
    return;
  }

  if (weekSectionRaw.length === 0) {
    weekSectionRaw = cleanedLines.find((l: string) => l.indexOf('周') >= 0 || /\d+-\d+/.test(l)) ?? '';
  }

  let startPeriod = defaultRange[0];
  let endPeriod = defaultRange[1];
  if (weekSectionRaw.length > 0) {
    const secMatch = /\[?(\d{1,2})\s*[-~—至]\s*(\d{1,2})\s*节?\]?/.exec(weekSectionRaw);
    if (secMatch !== null) {
      const sp = Number(secMatch[1]);
      const ep = Number(secMatch[2]);
      if (sp >= 1 && ep >= sp && ep <= Timetable.MAX_PERIOD) {
        const bracketSec = /\[(\d{1,2})(?:[-~](\d{1,2}))?节?\]/.exec(weekSectionRaw);
        if (bracketSec !== null) {
          const bsp = Number(bracketSec[1]);
          const bep = bracketSec[2] ? Number(bracketSec[2]) : bsp;
          if (bsp >= 1 && bep >= bsp && bep <= Timetable.MAX_PERIOD) {
            startPeriod = bsp;
            endPeriod = bep;
          }
        }
      }
    }
  }

  const weekOnly = (weekSectionRaw.length > 0 ? weekSectionRaw : '1-16周')
    .replace(/\[[^\]]*\]/g, '')
    .replace(/\(周\)/g, '周')
    .replace(/（周）/g, '周')
    .replace(/\(单周\)/g, '周(单)')
    .replace(/\(双周\)/g, '周(双)')
    .trim();
  let weekSegments = parseWeekRange(weekOnly);
  if (weekSegments.length === 0) {
    warnings.push(`强智课表未能识别「${name}」周次（${weekSectionRaw}），已按 1-16 周兜底`);
    weekSegments = [new WeekSegment(1, 16, WeekParity.Every)];
  }

  const startTime = resolvePeriodStart(periods, startPeriod);
  const endTime = resolvePeriodEnd(periods, endPeriod);

  for (const seg of weekSegments) {
    const item = new ScheduleItem();
    item.name = name;
    item.teacher = teacher;
    item.location = room;
    item.weekday = weekday;
    item.startPeriod = startPeriod;
    item.endPeriod = endPeriod;
    item.startWeek = seg.startWeek;
    item.endWeek = seg.endWeek;
    item.weekParity = seg.parity;
    item.startTime = startTime;
    item.endTime = endTime;
    item.term = term;
    item.id = stableScheduleId(item);
    if (!items.some((existing: ScheduleItem) => existing.id === item.id)) {
      items.push(item);
    }
  }
}

// ---------------- 2. 树维 / EAMS 教务（TaskActivity JS 块） ----------------

export function parseShuweiEamsHtml(
  html: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  if (html.trim().length === 0) {
    warnings.push('HTML 内容为空');
    return new UniversalJwParseResult(JwSystemKind.ShuweiEams, getJwSystemLabel(JwSystemKind.ShuweiEams), items, [], '', 0, warnings);
  }

  const actRegex = /new\s+TaskActivity\s*\(\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([01]+)"/g;
  const actMatches: RegExpExecArray[] = [];
  let am: RegExpExecArray | null = actRegex.exec(html);
  while (am !== null) {
    actMatches.push(am);
    am = actRegex.exec(html);
  }

  const rawSlots: ShuweiRawSlot[] = [];
  for (let i = 0; i < actMatches.length; i++) {
    const m = actMatches[i];
    const nextStart = i + 1 < actMatches.length ? actMatches[i + 1].index : html.length;
    const segment = html.substring(m.index, nextStart);
    const teacher = decodeHtmlEntities(m[2]).trim();
    const rawName = decodeHtmlEntities(m[4]).trim();
    const strippedName = rawName.replace(/\([A-Za-z0-9._-]{4,}\)$/, '').trim();
    const name = strippedName.length > 0 ? strippedName : rawName;
    const room = decodeHtmlEntities(m[6]).trim();
    const mask = m[7];

    const idxRegex = /index\s*=\s*(\d+)\s*\*\s*unitCount\s*\+\s*(\d+)/g;
    let idxM: RegExpExecArray | null = idxRegex.exec(segment);
    while (idxM !== null) {
      const d0 = Number(idxM[1]);
      const u0 = Number(idxM[2]);
      const weekday = d0 + 1;
      const period = u0 + 1;
      if (weekday >= 1 && weekday <= 7 && period >= 1 && period <= Timetable.MAX_PERIOD) {
        rawSlots.push(new ShuweiRawSlot(name, teacher, room, mask, weekday, period));
      }
      idxM = idxRegex.exec(segment);
    }
  }

  const grouped: Map<string, ShuweiRawSlot[]> = new Map<string, ShuweiRawSlot[]>();
  for (const slot of rawSlots) {
    const key = `${slot.name}\u0000${slot.teacher}\u0000${slot.room}\u0000${slot.mask}\u0000${slot.weekday}`;
    const existing = grouped.get(key);
    if (existing !== undefined) {
      existing.push(slot);
    } else {
      grouped.set(key, [slot]);
    }
  }

  grouped.forEach((group: ShuweiRawSlot[]) => {
    const sample = group[0];
    const weeks = parseBitMaskWeeks(sample.mask, true);
    if (weeks.length === 0) {
      return;
    }
    const weekSegments = Timetable.compressWeeksToSegments(weeks);
    const periodSet: Set<number> = new Set<number>();
    for (const entry of group) {
      periodSet.add(entry.period);
    }
    const sortedPeriods = Array.from(periodSet).sort((a: number, b: number) => a - b);
    for (const range of compressConsecutiveInts(sortedPeriods)) {
      const sp = range[0];
      const ep = range[1];
      const startTime = resolvePeriodStart(effectivePeriods, sp);
      const endTime = resolvePeriodEnd(effectivePeriods, ep);
      for (const seg of weekSegments) {
        const item = new ScheduleItem();
        item.name = sample.name;
        item.teacher = sample.teacher;
        item.location = sample.room;
        item.weekday = sample.weekday;
        item.startPeriod = sp;
        item.endPeriod = ep;
        item.startWeek = seg.startWeek;
        item.endWeek = seg.endWeek;
        item.weekParity = seg.parity;
        item.startTime = startTime;
        item.endTime = endTime;
        item.term = term;
        item.id = stableScheduleId(item);
        items.push(item);
      }
    }
  });

  return new UniversalJwParseResult(
    JwSystemKind.ShuweiEams,
    getJwSystemLabel(JwSystemKind.ShuweiEams),
    items,
    [],
    '',
    0,
    warnings
  );
}

// ---------------- 3. 新/旧 URP 教务 ----------------

export function parseUrpJson(
  json: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  try {
    const root = asObjectRecord(JSON.parse(json) as Object);
    if (root === null) {
      return new UniversalJwParseResult(JwSystemKind.Urp, getJwSystemLabel(JwSystemKind.Urp), items, [], '', 0, warnings);
    }
    const courseElements: Record<string, Object | null>[] = [];
    if (Array.isArray(root['dateList'])) {
      for (const dRaw of root['dateList'] as Object[]) {
        const dObj = asObjectRecord(dRaw);
        if (dObj !== null && Array.isArray(dObj['selectCourseList'])) {
          for (const cRaw of dObj['selectCourseList'] as Object[]) {
            const cObj = asObjectRecord(cRaw);
            if (cObj !== null) {
              courseElements.push(cObj);
            }
          }
        }
      }
    }
    if (Array.isArray(root['xkxx'])) {
      for (const objRaw of root['xkxx'] as Object[]) {
        const obj = asObjectRecord(objRaw);
        if (obj === null) {
          continue;
        }
        for (const key of Object.keys(obj)) {
          const cObj = asObjectRecord(obj[key]);
          if (cObj !== null) {
            courseElements.push(cObj);
          }
        }
      }
    }

    for (const c of courseElements) {
      const name = (readStringProp(c, 'courseName') ?? readStringProp(c, 'kcm') ?? '').trim();
      if (name.length === 0) {
        continue;
      }
      const rawTeacher = (readStringProp(c, 'attendClassTeacher') ?? readStringProp(c, 'teacherName') ?? '').trim();
      const teacher = rawTeacher.replace(/^\*+|\*+$/g, '').trim();
      const credit = readDoubleProp(c, 'unit') ?? 0;

      if (!Array.isArray(c['timeAndPlaceList'])) {
        continue;
      }
      for (const slotRaw of c['timeAndPlaceList'] as Object[]) {
        const slot = asObjectRecord(slotRaw);
        if (slot === null) {
          continue;
        }
        const day = readIntProp(slot, 'classDay') ?? 0;
        const sp = readIntProp(slot, 'classSessions') ?? 0;
        const step = readIntProp(slot, 'continuingSession') ?? 1;
        const ep = sp + Math.max(1, step) - 1;
        if (day < 1 || day > 7 || sp < 1 || ep > Timetable.MAX_PERIOD) {
          continue;
        }
        const building = (readStringProp(slot, 'teachingBuildingName') ?? '').trim();
        const classroom = (readStringProp(slot, 'classroomName') ?? '').trim();
        const locParts: string[] = [];
        if (building.length > 0) locParts.push(building);
        if (classroom.length > 0) locParts.push(classroom);
        const location = locParts.join(' ');

        const mask = readStringProp(slot, 'classWeek') ?? '';
        const weekDesc = readStringProp(slot, 'weekDescription') ?? '';
        let weekSegments: WeekSegment[];
        if (mask.length > 0 && /^[01]+$/.test(mask)) {
          weekSegments = Timetable.compressWeeksToSegments(parseBitMaskWeeks(mask, false))
            .map((seg) => new WeekSegment(seg.startWeek, seg.endWeek, seg.parity));
        } else {
          weekSegments = parseWeekRange(weekDesc.length > 0 ? weekDesc : '1-16周');
        }
        if (weekSegments.length === 0) {
          weekSegments = [new WeekSegment(1, 16, WeekParity.Every)];
        }

        const startTime = resolvePeriodStart(effectivePeriods, sp);
        const endTime = resolvePeriodEnd(effectivePeriods, ep);
        for (const seg of weekSegments) {
          const item = new ScheduleItem();
          item.name = name;
          item.teacher = teacher;
          item.location = location;
          item.weekday = day;
          item.startPeriod = sp;
          item.endPeriod = ep;
          item.startWeek = seg.startWeek;
          item.endWeek = seg.endWeek;
          item.weekParity = seg.parity;
          item.startTime = startTime;
          item.endTime = endTime;
          item.term = term;
          item.credit = credit > 0 ? credit : 0;
          item.id = stableScheduleId(item);
          items.push(item);
        }
      }
    }
  } catch (error) {
    warnings.push(`URP JSON 解析失败：${error instanceof Error ? error.message : `${error}`}`);
  }
  return new UniversalJwParseResult(
    JwSystemKind.Urp,
    getJwSystemLabel(JwSystemKind.Urp),
    items,
    [],
    '',
    0,
    warnings
  );
}

// ---------------- 4. 金智 / ehall / WeCampus ----------------

export function parseJinzhiJson(
  json: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  try {
    const root = asObjectRecord(JSON.parse(json) as Object);
    const rows = root !== null ? findJinzhiRows(root) : null;
    if (rows === null) {
      warnings.push('未找到金智课表 rows 数组');
      return new UniversalJwParseResult(JwSystemKind.JinzhiEhall, getJwSystemLabel(JwSystemKind.JinzhiEhall), items, [], '', 0, warnings);
    }

    for (const rowRaw of rows) {
      const row = asObjectRecord(rowRaw);
      if (row === null) {
        continue;
      }
      const name = (readStringProp(row, 'KCM') ?? readStringProp(row, 'kcm') ?? '').trim();
      if (name.length === 0) {
        continue;
      }
      const day = readIntProp(row, 'SKXQ') ?? readIntProp(row, 'skxq') ?? 0;
      const sp = readIntProp(row, 'KSJC') ?? readIntProp(row, 'ksjc') ?? 0;
      const ep = readIntProp(row, 'JSJC') ?? readIntProp(row, 'jsjc') ?? sp;
      if (day < 1 || day > 7 || sp < 1 || ep < sp || ep > Timetable.MAX_PERIOD) {
        continue;
      }
      const teacher = (readStringProp(row, 'SKJS') ?? readStringProp(row, 'skjs') ?? '').trim();
      const room = (readStringProp(row, 'JASMC') ?? readStringProp(row, 'jasmc') ?? readStringProp(row, 'SKDD') ?? '').trim();
      const mask = readStringProp(row, 'SKZC') ?? readStringProp(row, 'skzc') ?? '';
      const zcmc = readStringProp(row, 'ZCMC') ?? readStringProp(row, 'zcmc') ?? '';

      let weekSegments: WeekSegment[];
      if (mask.length > 0 && /^[01]+$/.test(mask)) {
        weekSegments = Timetable.compressWeeksToSegments(parseBitMaskWeeks(mask, false))
          .map((seg) => new WeekSegment(seg.startWeek, seg.endWeek, seg.parity));
      } else {
        weekSegments = parseWeekRange(zcmc.length > 0 ? zcmc : '1-16周');
      }
      if (weekSegments.length === 0) {
        weekSegments = [new WeekSegment(1, 16, WeekParity.Every)];
      }

      const startTime = resolvePeriodStart(effectivePeriods, sp);
      const endTime = resolvePeriodEnd(effectivePeriods, ep);
      for (const seg of weekSegments) {
        const item = new ScheduleItem();
        item.name = name;
        item.teacher = teacher;
        item.location = room;
        item.weekday = day;
        item.startPeriod = sp;
        item.endPeriod = ep;
        item.startWeek = seg.startWeek;
        item.endWeek = seg.endWeek;
        item.weekParity = seg.parity;
        item.startTime = startTime;
        item.endTime = endTime;
        item.term = term;
        item.id = stableScheduleId(item);
        items.push(item);
      }
    }
  } catch (error) {
    warnings.push(`金智课表 JSON 解析失败：${error instanceof Error ? error.message : `${error}`}`);
  }
  return new UniversalJwParseResult(
    JwSystemKind.JinzhiEhall,
    getJwSystemLabel(JwSystemKind.JinzhiEhall),
    items,
    [],
    '',
    0,
    warnings
  );
}

// ---------------- 5. 青果 / Kingosoft ----------------

export function parseKingosoftHtml(
  html: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const normalized = html.replace(/(\d+-\d+)\s*\[(\d+-\d+)节\]/g, '$1周<br>第$2节');
  return wrapZhengfang(parseSnapshot(normalized, term, effectivePeriods), JwSystemKind.Kingosoft);
}

// ---------------- 6. 乘方新教务（NTSS / ENTSS） ----------------

function cleanNtssCourseName(raw: string): CleanedNtssName {
  let s = raw.trim();
  while (s.startsWith('[')) {
    const close = s.indexOf(']');
    if (close <= 0) {
      break;
    }
    s = s.substring(close + 1).trim();
  }
  let trailingTag = '';
  const tail = /\[([^\]]+)\]$/.exec(s);
  if (tail !== null) {
    trailingTag = tail[1].trim();
    s = s.substring(0, tail.index).trim();
  }
  return new CleanedNtssName(s, trailingTag);
}

function parseNtssWeekNumbers(raw: string): number[] {
  const text = raw.replace(/第/g, '').replace(/周/g, '').trim();
  if (text.length === 0) {
    return [];
  }
  const set: Set<number> = new Set<number>();
  for (const token of text.split(/[,，、;；\s]+/)) {
    const trimmed = token.trim();
    if (trimmed.length === 0) {
      continue;
    }
    const m = /^(\d+)(?:\s*[-~—至]\s*(\d+))?(?:\s*[（(]?(单|双)[）)]?)?$/.exec(trimmed);
    if (m === null) {
      continue;
    }
    const a = Number(m[1]);
    const b = m[2] ? Number(m[2]) : a;
    const parity = m[3] ?? '';
    if (!Number.isFinite(a) || !Number.isFinite(b) || a < 1 || b < a) {
      continue;
    }
    const cap = Math.min(b, Timetable.MAX_WEEK);
    for (let w = a; w <= cap; w++) {
      if (parity === '单' && w % 2 === 0) continue;
      if (parity === '双' && w % 2 === 1) continue;
      set.add(w);
    }
  }
  return Array.from(set).sort((x: number, y: number) => x - y);
}

function dedupeNtssTeachers(raw: string, flfzmc: string): string {
  const seen: Set<string> = new Set<string>();
  const list: string[] = [];
  for (const part of raw.split(/[,，、;；]+/)) {
    const name = part.trim();
    if (name.length > 0 && !seen.has(name)) {
      seen.add(name);
      list.push(name);
    }
  }
  let joined = list.join(',');
  const group = flfzmc.trim();
  if (group.length > 0 && group !== 'undefined' && group !== 'null') {
    joined = joined.length > 0 ? `${joined}[${group}]` : `[${group}]`;
  }
  return joined;
}

function cleanNtssRoom(raw: string): string {
  return raw.trim().replace(/\(\s*\)$/, '').trim();
}

function normalizeNtssClock(raw: string): string | null {
  let s = raw.trim();
  if (s.length >= 5) {
    s = s.substring(0, 5);
  }
  return Timetable.isValidTime(s) ? s : null;
}

function expandNtssMultiLocationJson(
  fallbackRoom: string,
  jxcdmc2: string,
  allWeeks: number[]
): NtssLocationGroup[] {
  const cleanedFallback = cleanNtssRoom(fallbackRoom);
  if (jxcdmc2.trim().length === 0 || fallbackRoom.indexOf(',') < 0) {
    return [new NtssLocationGroup(cleanedFallback, allWeeks)];
  }

  const byRoom: Map<string, Set<number>> = new Map<string, Set<number>>();
  const order: string[] = [];
  const assigned: Set<number> = new Set<number>();

  for (const rawToken of jxcdmc2.split(',')) {
    const token = rawToken.trim();
    if (token.length === 0) {
      continue;
    }
    const m = /^(.*?)-(\d+)$/.exec(token);
    if (m === null) {
      continue;
    }
    const room = cleanNtssRoom(m[1]);
    const week = Number(m[2]);
    if (room.length === 0 || !Number.isFinite(week) || week < 1 || week > Timetable.MAX_WEEK) {
      continue;
    }
    let set = byRoom.get(room);
    if (set === undefined) {
      set = new Set<number>();
      byRoom.set(room, set);
      order.push(room);
    }
    set.add(week);
    assigned.add(week);
  }

  if (order.length === 0) {
    return [new NtssLocationGroup(cleanedFallback, allWeeks)];
  }

  const result: NtssLocationGroup[] = order.map((room: string) => {
    const set = byRoom.get(room) ?? new Set<number>();
    return new NtssLocationGroup(room, Array.from(set).sort((a: number, b: number) => a - b));
  });
  const leftover = allWeeks.filter((w: number) => !assigned.has(w));
  if (leftover.length > 0) {
    result.push(new NtssLocationGroup(cleanedFallback, leftover));
  }
  return result;
}

function parseNtssLocationGroups(rawCellHtml: string, allWeeks: number[]): NtssLocationGroup[] {
  const lines = rawCellHtml
    .split(/<br\s*\/?>/i)
    .map((line: string) => stripHtml(line))
    .filter((line: string) => line.length > 0);
  if (lines.length === 0) {
    return [new NtssLocationGroup('', allWeeks)];
  }

  const result: NtssLocationGroup[] = [];
  const assigned: Set<number> = new Set<number>();
  const lineWeekRegex = /^(.*?)\s*\[([^\]]+)周\]$/;

  for (const line of lines) {
    const m = lineWeekRegex.exec(line);
    if (m === null) {
      continue;
    }
    const room = cleanNtssRoom(m[1]);
    const ws = parseNtssWeekNumbers(m[2]);
    if (ws.length > 0) {
      result.push(new NtssLocationGroup(room, ws));
      for (const w of ws) {
        assigned.add(w);
      }
    }
  }

  if (result.length > 0) {
    const leftover = allWeeks.filter((w: number) => !assigned.has(w));
    if (leftover.length > 0) {
      result.push(new NtssLocationGroup(result[0].room, leftover));
    }
    return result;
  }

  return [new NtssLocationGroup(cleanNtssRoom(lines.join(' ')), allWeeks)];
}

function parseNtssWeekday(raw: string): number {
  let t = raw.trim();
  if (t.startsWith('星期')) {
    t = t.substring(2);
  } else if (t.startsWith('周')) {
    t = t.substring(1);
  }
  switch (t) {
    case '1':
    case '一':
      return 1;
    case '2':
    case '二':
      return 2;
    case '3':
    case '三':
      return 3;
    case '4':
    case '四':
      return 4;
    case '5':
    case '五':
      return 5;
    case '6':
    case '六':
      return 6;
    case '7':
    case '日':
    case '天':
      return 7;
    default:
      return 0;
  }
}

function parseNtssPeriodRange(raw: string): number[] | null {
  const t = raw.trim();
  const rangeMatch = /第?\s*(\d{1,2})\s*[-~—至]\s*(\d{1,2})\s*节?/.exec(t);
  if (rangeMatch !== null) {
    const s = Number(rangeMatch[1]);
    const e = Number(rangeMatch[2]);
    if (s >= 1 && e >= s && e <= Timetable.MAX_PERIOD) {
      return [s, e];
    }
  }
  if (/^\d{2,}$/.test(t) && t.length % 2 === 0) {
    const nums: number[] = [];
    for (let i = 0; i < t.length; i += 2) {
      const n = Number(t.substring(i, i + 2));
      if (n >= 1 && n <= Timetable.MAX_PERIOD) {
        nums.push(n);
      }
    }
    if (nums.length > 0) {
      let minP = nums[0];
      let maxP = nums[0];
      for (const n of nums) {
        if (n < minP) minP = n;
        if (n > maxP) maxP = n;
      }
      return [minP, maxP];
    }
  }
  const singleMatch = /^第?\s*(\d{1,2})\s*节?$/.exec(t);
  if (singleMatch !== null) {
    const p = Number(singleMatch[1]);
    if (p >= 1 && p <= Timetable.MAX_PERIOD) {
      return [p, p];
    }
  }
  return null;
}

function extractNtssBusinessHours(frames: string[]): PeriodSlot[] {
  const regex = /var\s+businessHours\s*=\s*\$\.parseJSON\s*\(\s*'([^']+)'\s*\)/i;
  for (const frame of frames) {
    const m = regex.exec(frame);
    if (m === null) {
      continue;
    }
    try {
      const parsed = JSON.parse(m[1]) as Object;
      if (!Array.isArray(parsed)) {
        continue;
      }
      const list: PeriodSlot[] = [];
      for (const elRaw of parsed as Object[]) {
        const el = asObjectRecord(elRaw);
        if (el === null) {
          continue;
        }
        const num = readIntProp(el, 'jcdm') ?? 0;
        const st = normalizeNtssClock(readStringProp(el, 'qssj') ?? readStringProp(el, 'start') ?? '');
        const et = normalizeNtssClock(readStringProp(el, 'jssj') ?? readStringProp(el, 'end') ?? '');
        if (num >= 1 && num <= Timetable.MAX_PERIOD && st !== null && et !== null) {
          const slot = new PeriodSlot();
          slot.period = num;
          slot.startTime = st;
          slot.endTime = et;
          list.push(slot);
        }
      }
      list.sort((a: PeriodSlot, b: PeriodSlot) => a.period - b.period);
      if (list.length >= 4 && Timetable.validatePeriods(list).length === 0) {
        return list;
      }
    } catch (_) {
    }
  }
  return [];
}

function extractNtssTotalWeeks(frames: string[]): number {
  let maxW = 0;
  const selRegex = /<select\b[^>]*id=["']zc["'][^>]*>([\s\S]*?)<\/select>/i;
  const optRegex = /<option\b[^>]*value=["'](\d+)["']/gi;
  for (const frame of frames) {
    const sm = selRegex.exec(frame);
    if (sm === null) {
      continue;
    }
    optRegex.lastIndex = 0;
    let om: RegExpExecArray | null = optRegex.exec(sm[1]);
    while (om !== null) {
      const n = Number(om[1]);
      if (Number.isFinite(n) && n > maxW && n <= Timetable.MAX_WEEK) {
        maxW = n;
      }
      om = optRegex.exec(sm[1]);
    }
  }
  return maxW;
}

function addNtssItemDedup(
  items: ScheduleItem[],
  name: string,
  teacher: string,
  room: string,
  weekday: number,
  startPeriod: number,
  endPeriod: number,
  startWeek: number,
  endWeek: number,
  parity: WeekParity,
  startTime: string,
  endTime: string,
  term: number,
  note: string
): void {
  const item = new ScheduleItem();
  item.name = name;
  item.teacher = teacher;
  item.location = room;
  item.weekday = weekday;
  item.startPeriod = startPeriod;
  item.endPeriod = endPeriod;
  item.startWeek = startWeek;
  item.endWeek = endWeek;
  item.weekParity = parity;
  item.startTime = startTime;
  item.endTime = endTime;
  item.term = term;
  item.note = note;
  item.id = stableScheduleId(item);
  if (!items.some((existing: ScheduleItem) => existing.id === item.id)) {
    items.push(item);
  }
}

export function parseNtssPayload(
  payload: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const trimmed = (payload ?? '').trim();
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    return parseNtssJson(trimmed, term, periods);
  }
  return parseNtssHtml(payload ?? '', term, periods);
}

export function parseNtssJson(
  json: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  const effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  try {
    const root = asObjectRecord(JSON.parse(json) as Object);
    const dataArr = root !== null ? findNtssDataArray(root) : null;
    if (dataArr === null) {
      warnings.push('未找到乘方教务 data 课表数组');
      return new UniversalJwParseResult(JwSystemKind.Ntss, getJwSystemLabel(JwSystemKind.Ntss), items, [], '', 0, warnings);
    }

    for (const rowRaw of dataArr) {
      const row = asObjectRecord(rowRaw);
      if (row === null) {
        continue;
      }
      const cleaned = cleanNtssCourseName(readStringProp(row, 'kcmc') ?? '');
      if (cleaned.name.length === 0) {
        continue;
      }
      const day = readIntProp(row, 'xq') ?? readIntProp(row, 'qsxq') ?? 0;
      const sp = readIntProp(row, 'ps') ?? 0;
      const ep = readIntProp(row, 'pe') ?? sp;
      if (day < 1 || day > 7 || sp < 1 || ep < sp || ep > Timetable.MAX_PERIOD) {
        continue;
      }
      const allWeeks = parseNtssWeekNumbers(readStringProp(row, 'zc') ?? '');
      if (allWeeks.length === 0) {
        continue;
      }
      const teacher = dedupeNtssTeachers(
        readStringProp(row, 'teaxms') ?? '',
        readStringProp(row, 'flfzmc') ?? ''
      );
      let note = (readStringProp(row, 'jxhjmc') ?? '').trim();
      if (note === 'undefined' || note === 'null') {
        note = '';
      }
      let fallbackRoom = (readStringProp(row, 'jxcdmc') ?? '').trim();
      if (fallbackRoom.length === 0 && readStringProp(row, 'bapjxcd') === '1') {
        fallbackRoom = '不用场地';
      }
      const multiRaw = (readStringProp(row, 'jxcdmc2') ?? '').trim();
      const locGroups = expandNtssMultiLocationJson(fallbackRoom, multiRaw, allWeeks);

      const startSlot = Timetable.periodTime(effectivePeriods, sp);
      const endSlot = Timetable.periodTime(effectivePeriods, ep);
      const startTime = startSlot !== null
        ? startSlot.startTime
        : (normalizeNtssClock(readStringProp(row, 'qssj') ?? '') ?? '08:00');
      const endTime = endSlot !== null
        ? endSlot.endTime
        : (normalizeNtssClock(readStringProp(row, 'jssj') ?? '') ?? '09:40');

      for (const group of locGroups) {
        for (const seg of Timetable.compressWeeksToSegments(group.weeks)) {
          addNtssItemDedup(
            items,
            cleaned.name,
            teacher,
            group.room,
            day,
            sp,
            ep,
            seg.startWeek,
            seg.endWeek,
            seg.parity,
            startTime,
            endTime,
            term,
            note
          );
        }
      }
    }
  } catch (error) {
    warnings.push(`乘方教务 JSON 解析失败：${error instanceof Error ? error.message : `${error}`}`);
  }
  return new UniversalJwParseResult(
    JwSystemKind.Ntss,
    getJwSystemLabel(JwSystemKind.Ntss),
    items,
    [],
    '',
    0,
    warnings
  );
}

export function parseNtssHtml(
  html: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  let effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  if (html.trim().length === 0) {
    warnings.push('HTML 内容为空');
    return new UniversalJwParseResult(JwSystemKind.Ntss, getJwSystemLabel(JwSystemKind.Ntss), items, [], '', 0, warnings);
  }

  const frames = html.split(/<!--__UTODO_FRAME__-->/i);
  const inferredPeriods = extractNtssBusinessHours(frames);
  if (inferredPeriods.length > 0) {
    effectivePeriods = inferredPeriods;
  }
  const inferredTotalWeeks = extractNtssTotalWeeks(frames);

  const primaryFrames: string[] = [];
  const desktopFrames: string[] = [];
  for (const frame of frames) {
    if (frame.trim().length === 0) {
      continue;
    }
    const frameLower = frame.toLowerCase();
    const isPrimary = frameLower.indexOf('getcalendarweekdatas') >= 0 ||
      frameLower.indexOf('businesshours') >= 0 ||
      (frameLower.indexOf('kb-tips') >= 0 &&
        frame.indexOf('事件类型：') < 0 &&
        (frame.indexOf('&gt;类型：&lt;/th&gt;') >= 0 || frame.indexOf('>类型：</th>') >= 0));
    if (isPrimary) {
      primaryFrames.push(frame);
    } else if (frameLower.indexOf('kb-tips') >= 0) {
      desktopFrames.push(frame);
    }
  }

  const usingDesktopFallback = primaryFrames.length === 0 && desktopFrames.length > 0;
  const targetFrames = primaryFrames.length > 0 ? primaryFrames : desktopFrames;
  if (usingDesktopFallback) {
    warnings.push('当前抓取的是教务首页月历视图（仅含当月排课），建议进入「个人课表」页再导入整学期课表');
  }

  const tipAttrRegex = /lay-tips\s*=\s*(?:"([^"]*)"|'([^']*)')/gi;
  const thTdRegex = /<th\b[^>]*>([\s\S]*?)<\/th>\s*<td\b[^>]*>([\s\S]*?)<\/td>/gi;

  for (const rawFrame of targetFrames) {
    const sanitized = rawFrame.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, '');
    tipAttrRegex.lastIndex = 0;
    let tipMatch: RegExpExecArray | null = tipAttrRegex.exec(sanitized);
    while (tipMatch !== null) {
      const encoded = tipMatch[1] !== undefined ? tipMatch[1] : (tipMatch[2] ?? '');
      if (encoded.trim().length > 0) {
        const decoded = decodeHtmlEntities(encoded);
        if (decoded.toLowerCase().indexOf('kb-tips') >= 0) {
          const fields: Map<string, string> = new Map<string, string>();
          thTdRegex.lastIndex = 0;
          let kv: RegExpExecArray | null = thTdRegex.exec(decoded);
          while (kv !== null) {
            const key = stripHtml(kv[1]).replace(/[：:\s]+$/g, '');
            if (key.length > 0) {
              fields.set(key, kv[2]);
            }
            kv = thTdRegex.exec(decoded);
          }

          const typeRaw = fields.has('类型')
            ? stripHtml(fields.get('类型') ?? '')
            : (fields.has('事件类型') ? stripHtml(fields.get('事件类型') ?? '') : '');
          if (typeRaw.length === 0 || typeRaw.indexOf('上课任务') >= 0) {
            let note = '';
            const typeBracket = /\[([^\]]+)\]/.exec(typeRaw);
            if (typeBracket !== null) {
              note = typeBracket[1].trim();
            }

            const courseHtml = fields.get('课程') ?? '';
            const xqHtml = fields.get('星期') ?? '';
            const jcHtml = fields.get('节次') ?? '';
            const zcHtml = fields.get('上课周次') ?? '';

            if (courseHtml.length > 0 && xqHtml.length > 0 && jcHtml.length > 0 && zcHtml.length > 0) {
              const cleaned = cleanNtssCourseName(stripHtml(courseHtml));
              if (cleaned.name.length > 0) {
                if (note.length === 0 && cleaned.trailingTag.length > 0) {
                  note = cleaned.trailingTag;
                }
                const weekday = parseNtssWeekday(stripHtml(xqHtml));
                const periodRange = parseNtssPeriodRange(stripHtml(jcHtml));
                const allWeeks = parseNtssWeekNumbers(stripHtml(zcHtml));
                if (weekday >= 1 && weekday <= 7 && periodRange !== null && allWeeks.length > 0) {
                  const sp = periodRange[0];
                  const ep = periodRange[1];
                  const teacher = fields.has('授课教师')
                    ? dedupeNtssTeachers(stripHtml(fields.get('授课教师') ?? ''), '')
                    : '';
                  const locGroups = fields.has('教学场地')
                    ? parseNtssLocationGroups(fields.get('教学场地') ?? '', allWeeks)
                    : [new NtssLocationGroup('', allWeeks)];
                  const startTime = resolvePeriodStart(effectivePeriods, sp);
                  const endTime = resolvePeriodEnd(effectivePeriods, ep);

                  for (const group of locGroups) {
                    for (const seg of Timetable.compressWeeksToSegments(group.weeks)) {
                      addNtssItemDedup(
                        items,
                        cleaned.name,
                        teacher,
                        group.room,
                        weekday,
                        sp,
                        ep,
                        seg.startWeek,
                        seg.endWeek,
                        seg.parity,
                        startTime,
                        endTime,
                        term,
                        note
                      );
                    }
                  }
                }
              }
            }
          }
        }
      }
      tipMatch = tipAttrRegex.exec(sanitized);
    }
  }

  return new UniversalJwParseResult(
    JwSystemKind.Ntss,
    getJwSystemLabel(JwSystemKind.Ntss),
    items,
    inferredPeriods,
    '',
    inferredTotalWeeks,
    warnings
  );
}

// ---------------- 7. 通用 JS 适配脚本标准输出 ----------------

function readAdapterSectionRange(el: Record<string, Object | null>): number[] {
  const sp = readIntProp(el, 'startSection') ?? readIntProp(el, 'startPeriod') ?? readIntProp(el, 'startNode') ?? 0;
  const ep = readIntProp(el, 'endSection') ?? readIntProp(el, 'endPeriod') ?? readIntProp(el, 'endNode') ?? 0;
  if (sp > 0 && ep >= sp) {
    return [sp, ep];
  }
  if (Array.isArray(el['sections'])) {
    const nums: number[] = [];
    for (const sRaw of el['sections'] as Object[]) {
      if (typeof sRaw === 'number' && Number.isFinite(sRaw)) {
        nums.push(Math.trunc(sRaw));
      } else {
        const sObj = asObjectRecord(sRaw);
        if (sObj !== null) {
          const sn = readIntProp(sObj, 'section') ?? readIntProp(sObj, 'number');
          if (sn !== null) {
            nums.push(sn);
          }
        }
      }
    }
    if (nums.length > 0) {
      let minP = nums[0];
      let maxP = nums[0];
      for (const n of nums) {
        if (n < minP) minP = n;
        if (n > maxP) maxP = n;
      }
      return [minP, maxP];
    }
  }
  return sp > 0 ? [sp, sp] : [0, 0];
}

function readAdapterWeeks(el: Record<string, Object | null>): WeekSegment[] {
  const wVal = el['weeks'];
  if (Array.isArray(wVal)) {
    const list: number[] = [];
    for (const w of wVal as Object[]) {
      if (typeof w === 'number' && Number.isFinite(w)) {
        list.push(Math.trunc(w));
      }
    }
    return Timetable.compressWeeksToSegments(list)
      .map((seg) => new WeekSegment(seg.startWeek, seg.endWeek, seg.parity));
  }
  if (typeof wVal === 'string') {
    return parseWeekRange(wVal);
  }
  const sw = readIntProp(el, 'startWeek');
  const ew = readIntProp(el, 'endWeek');
  if (sw !== null && sw > 0 && ew !== null && ew >= sw) {
    const t = readIntProp(el, 'type') ?? 0;
    const parity = t === 1 ? WeekParity.Odd : (t === 2 ? WeekParity.Even : WeekParity.Every);
    return [new WeekSegment(sw, ew, parity)];
  }
  return [];
}

export function parseAdapterScriptJson(
  json: string,
  term: number,
  periods?: PeriodSlot[]
): UniversalJwParseResult {
  let effectivePeriods = periods && periods.length > 0 ? periods : Timetable.normalizePeriods([]);
  const items: ScheduleItem[] = [];
  const inferredPeriods: PeriodSlot[] = [];
  let inferredStartDate = '';
  let inferredTotalWeeks = 0;
  const warnings: string[] = [];

  try {
    const parsed = JSON.parse(json) as Object;
    let courseArray: Object[] = [];
    if (Array.isArray(parsed)) {
      courseArray = parsed as Object[];
    } else {
      const root = asObjectRecord(parsed);
      if (root !== null && Array.isArray(root['courses'])) {
        courseArray = root['courses'] as Object[];
        if (Array.isArray(root['timeSlots'])) {
          for (const sRaw of root['timeSlots'] as Object[]) {
            const sObj = asObjectRecord(sRaw);
            if (sObj === null) {
              continue;
            }
            const num = readIntProp(sObj, 'number') ?? readIntProp(sObj, 'section') ?? readIntProp(sObj, 'node') ?? 0;
            const st = (readStringProp(sObj, 'startTime') ?? '').trim();
            const et = (readStringProp(sObj, 'endTime') ?? '').trim();
            if (num >= 1 && num <= Timetable.MAX_PERIOD && Timetable.isValidTime(st) && Timetable.isValidTime(et)) {
              const slot = new PeriodSlot();
              slot.period = num;
              slot.startTime = st;
              slot.endTime = et;
              inferredPeriods.push(slot);
            }
          }
          inferredPeriods.sort((a: PeriodSlot, b: PeriodSlot) => a.period - b.period);
          if (inferredPeriods.length > 0) {
            effectivePeriods = inferredPeriods;
          }
        }
        const sd = (readStringProp(root, 'startDate') ?? '').trim();
        if (sd.length > 0) {
          const ms = parseLocalDateTime(`${sd} 00:00`);
          if (ms !== null) {
            inferredStartDate = dateKey(mondayOf(new Date(ms)));
          }
        }
        const tw = readIntProp(root, 'totalWeeks') ?? readIntProp(root, 'maxWeek') ?? 0;
        if (tw > 0 && tw <= Timetable.MAX_WEEK) {
          inferredTotalWeeks = tw;
        }
      } else {
        warnings.push('JS 适配脚本返回值必须是课程数组，或包含 courses 数组的 JSON 对象');
        return new UniversalJwParseResult(
          JwSystemKind.AdapterScriptJson,
          getJwSystemLabel(JwSystemKind.AdapterScriptJson),
          items,
          inferredPeriods,
          inferredStartDate,
          inferredTotalWeeks,
          warnings
        );
      }
    }

    for (const elRaw of courseArray) {
      const el = asObjectRecord(elRaw);
      if (el === null) {
        continue;
      }
      const name = (readStringProp(el, 'name') ?? readStringProp(el, 'courseName') ?? '').trim();
      if (name.length === 0) {
        continue;
      }
      const day = readIntProp(el, 'day') ?? readIntProp(el, 'weekday') ?? 0;
      if (day < 1 || day > 7) {
        continue;
      }
      const range = readAdapterSectionRange(el);
      const sp = range[0];
      const ep = range[1];
      if (sp < 1 || ep < sp || ep > Timetable.MAX_PERIOD) {
        continue;
      }
      const teacher = (readStringProp(el, 'teacher') ?? '').trim();
      const position = (readStringProp(el, 'position') ?? readStringProp(el, 'room') ?? readStringProp(el, 'location') ?? '').trim();
      const credit = readDoubleProp(el, 'credit') ?? 0;
      const color = (readStringProp(el, 'color') ?? '').trim();
      const note = (readStringProp(el, 'note') ?? '').trim();

      let weekSegments = readAdapterWeeks(el);
      if (weekSegments.length === 0) {
        weekSegments = [new WeekSegment(1, 16, WeekParity.Every)];
      }
      const startTime = resolvePeriodStart(effectivePeriods, sp);
      const endTime = resolvePeriodEnd(effectivePeriods, ep);

      for (const seg of weekSegments) {
        const item = new ScheduleItem();
        item.name = name;
        item.teacher = teacher;
        item.location = position;
        item.weekday = day;
        item.startPeriod = sp;
        item.endPeriod = ep;
        item.startWeek = seg.startWeek;
        item.endWeek = seg.endWeek;
        item.weekParity = seg.parity;
        item.startTime = startTime;
        item.endTime = endTime;
        item.term = term;
        item.credit = credit > 0 ? credit : 0;
        item.customColor = color.length === 7 && color.startsWith('#') ? color : '';
        item.note = note;
        item.id = stableScheduleId(item);
        items.push(item);
      }
    }
  } catch (error) {
    warnings.push(`JS 适配脚本返回 JSON 无法解析：${error instanceof Error ? error.message : `${error}`}`);
  }

  return new UniversalJwParseResult(
    JwSystemKind.AdapterScriptJson,
    getJwSystemLabel(JwSystemKind.AdapterScriptJson),
    items,
    inferredPeriods,
    inferredStartDate,
    inferredTotalWeeks,
    warnings
  );
}
