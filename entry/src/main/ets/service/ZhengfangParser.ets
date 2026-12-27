import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from './Timetable';
import { extractListViewBlocks, extractTableRows, ListViewBlock, stripTags } from './ZhengfangHtml';

export class WeekSegment {
  startWeek: number = 1;
  endWeek: number = 1;
  parity: WeekParity = WeekParity.Every;

  constructor(startWeek: number, endWeek: number, parity: WeekParity) {
    this.startWeek = startWeek;
    this.endWeek = endWeek;
    this.parity = parity;
  }
}

export class PeriodRange {
  startPeriod: number = 1;
  endPeriod: number = 1;

  constructor(startPeriod: number, endPeriod: number) {
    this.startPeriod = startPeriod;
    this.endPeriod = endPeriod;
  }
}

export class ParsedSchedule {
  items: ScheduleItem[] = [];
  warnings: string[] = [];

  constructor(items: ScheduleItem[], warnings: string[]) {
    this.items = items;
    this.warnings = warnings;
  }
}

export class ZhengfangKbRow {
  kcmc?: string;
  xm?: string;
  cdmc?: string;
  xqj?: Object;
  xqjmc?: string;
  jcs?: string;
  jc?: string;
  zcd?: string;
  jxbsftkbj?: Object;
}

class ParsedWeekPart {
  segment: WeekSegment;
  hasZhou: boolean;
  hasExplicitParity: boolean;

  constructor(segment: WeekSegment, hasZhou: boolean, hasExplicitParity: boolean) {
    this.segment = segment;
    this.hasZhou = hasZhou;
    this.hasExplicitParity = hasExplicitParity;
  }
}

class KbListEnvelope {
  kbList?: ZhengfangKbRow[];
}

const WEEKDAY_LONG: string[] = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
const WEEKDAY_SHORT: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

function isAsciiDigit(char: string): boolean {
  return char.length === 1 && char >= '0' && char <= '9';
}

function allDigits(value: string): boolean {
  if (value.length === 0) {
    return false;
  }
  for (let index = 0; index < value.length; index++) {
    if (!isAsciiDigit(value.charAt(index))) {
      return false;
    }
  }
  return true;
}

function removePeriodMarks(text: string): string {
  let result = '';
  for (let index = 0; index < text.length; index++) {
    const char = text.charAt(index);
    if (char === '第' || char === '节' || char === ' ' || char === '\t' || char === '\n') {
      continue;
    }
    result += char;
  }
  return result;
}

function trimParens(text: string): string {
  let result = text.trim();
  while (result.length > 0 && '(（)）'.indexOf(result.charAt(0)) >= 0) {
    result = result.substring(1);
  }
  while (result.length > 0 && '(（)）'.indexOf(result.charAt(result.length - 1)) >= 0) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}

export function parseWeekRange(text: string): WeekSegment[] {
  const segments: WeekSegment[] = [];
  if (text.trim().length === 0) {
    return segments;
  }
  let body = text.trim()
    .replace(/[（(][^）)]*节[^）)]*[）)]/g, ' ')
    .replace(/^(?:第\s*)?\d+(?:\s*[-~～至到]\s*\d+)?\s*节\s*/, '')
    .replace(/[（(]\s*(?:调课?|补课?|停课?|重修|新增|改)\s*[）)]/g, ' ')
    .replace(/调课|补课/g, ' ')
    .replace(/[~～至到—–]/g, '-')
    .replace(/\s*-\s*/g, '-')
    .trim();
  if (body.length === 0) {
    return segments;
  }

  const parts = body.split(/[,，;；、]+|\s+(?=(?:第\s*)?\d)/);
  const parsedParts: ParsedWeekPart[] = [];
  for (const rawPart of parts) {
    const trimmedPart = rawPart.trim();
    if (trimmedPart.length === 0) {
      continue;
    }
    const hasOdd = trimmedPart.indexOf('单') >= 0;
    const hasEven = trimmedPart.indexOf('双') >= 0;
    if (hasOdd && hasEven) {
      return [];
    }
    const hasZhou = trimmedPart.indexOf('周') >= 0;
    const hasExplicitParity = hasOdd || hasEven;
    const parity = hasOdd ? WeekParity.Odd : hasEven ? WeekParity.Even : WeekParity.Every;
    const part = trimmedPart
      .replace(/[()（）]/g, '')
      .replace(/^第\s*/, '')
      .split('周').join('')
      .split('单').join('')
      .split('双').join('')
      .trim();
    if (part.length === 0) {
      return [];
    }
    const match = /^(\d+)(?:-(\d+))?$/.exec(part);
    if (match === null) {
      return [];
    }
    const start = Number(match[1]);
    const end = match[2] !== undefined ? Number(match[2]) : start;
    if (start < 1 || end < start || start > Timetable.MAX_WEEK || end > Timetable.MAX_WEEK) {
      return [];
    }
    const finalParity = start === end && !hasExplicitParity ? WeekParity.Every : parity;
    parsedParts.push(new ParsedWeekPart(new WeekSegment(start, end, finalParity), hasZhou, hasExplicitParity));
  }

  if (parsedParts.length > 1) {
    const last = parsedParts[parsedParts.length - 1];
    if (last.hasExplicitParity) {
      let allPrecedingBare = true;
      for (let index = 0; index < parsedParts.length - 1; index++) {
        if (parsedParts[index].hasZhou || parsedParts[index].hasExplicitParity) {
          allPrecedingBare = false;
          break;
        }
      }
      if (allPrecedingBare) {
        for (let index = 0; index < parsedParts.length - 1; index++) {
          const item = parsedParts[index];
          if (item.segment.startWeek !== item.segment.endWeek) {
            item.segment.parity = last.segment.parity;
          }
        }
      }
    }
  }

  for (const item of parsedParts) {
    segments.push(item.segment);
  }
  return segments;
}

export function parsePeriodLabel(text: string): PeriodRange | null {
  if (text.trim().length === 0) {
    return null;
  }
  const body = trimParens(removePeriodMarks(text))
    .replace(/[~～至到—–]/g, '-')
    .trim();
  if (body.length === 0) {
    return null;
  }
  let start = 0;
  let end = 0;
  const range = /^(\d+)-(\d+)$/.exec(body);
  if (range !== null) {
    start = Number(range[1]);
    end = Number(range[2]);
  } else if (/^\d+(?:[,，]\d+)+$/.test(body)) {
    const tokens = body.split(/[,，]/);
    const first = Number(tokens[0]);
    for (let index = 1; index < tokens.length; index++) {
      if (Number(tokens[index]) !== first + index) {
        return null;
      }
    }
    start = first;
    end = first + tokens.length - 1;
  } else if (body.length === 4 && allDigits(body)) {
    start = Number(body.substring(0, 2));
    end = Number(body.substring(2, 4));
  } else if (allDigits(body)) {
    start = Number(body);
    end = start;
  } else {
    return null;
  }
  if (start < 1 || end < start || end > Timetable.MAX_PERIOD) {
    return null;
  }
  return new PeriodRange(start, end);
}

export function extractPeriodFromMixed(text: string): PeriodRange | null {
  if (text.trim().length === 0) {
    return null;
  }
  const paren = /[（(]([^）)]*)[）)]/.exec(text);
  if (paren !== null) {
    const parsed = parsePeriodLabel(paren[1]);
    if (parsed !== null) {
      return parsed;
    }
  }
  const withJie = /(\d+)\s*[-~～至到—–]\s*(\d+)\s*节/.exec(text);
  if (withJie !== null) {
    const start = Number(withJie[1]);
    const end = Number(withJie[2]);
    if (start >= 1 && end >= start && end <= Timetable.MAX_PERIOD) {
      return new PeriodRange(start, end);
    }
  }
  const commaJie = /(\d+(?:\s*[,，]\s*\d+)+)\s*节/.exec(text);
  if (commaJie !== null) {
    const parsedComma = parsePeriodLabel(commaJie[1]);
    if (parsedComma !== null) {
      return parsedComma;
    }
  }
  const single = /第\s*(\d+)\s*节/.exec(text);
  if (single !== null) {
    const period = Number(single[1]);
    if (period >= 1 && period <= Timetable.MAX_PERIOD) {
      return new PeriodRange(period, period);
    }
  }
  return null;
}

export function parseWeekday(numeric: number | null, label: string): number | null {
  if (numeric !== null && numeric >= 1 && numeric <= 7) {
    return numeric;
  }
  const text = label.trim();
  if (text.length === 0) {
    return null;
  }
  const longIndex = WEEKDAY_LONG.indexOf(text);
  if (longIndex >= 0) {
    return longIndex + 1;
  }
  const shortIndex = WEEKDAY_SHORT.indexOf(text);
  return shortIndex >= 0 ? shortIndex + 1 : null;
}

function numericWeekday(value: Object | undefined): number | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'number') {
    const typed = value as number;
    return Number.isFinite(typed) ? Math.trunc(typed) : null;
  }
  if (typeof value === 'string') {
    const text = (value as string).trim();
    return text.length > 0 && allDigits(text) ? Number(text) : null;
  }
  return null;
}

function deriveTimes(range: PeriodRange, periods: PeriodSlot[]): string[] {
  const startSlot = Timetable.periodTime(periods, range.startPeriod);
  const endSlot = Timetable.periodTime(periods, range.endPeriod);
  const first: PeriodSlot | null = periods.length > 0 ? periods[0] : null;
  let startTime = startSlot !== null ? startSlot.startTime : (first !== null ? first.startTime : '08:00');
  let endTime = endSlot !== null ? endSlot.endTime : (periods.length > 0 ? periods[periods.length - 1].endTime : '09:40');
  if (startTime >= endTime) {
    startTime = first !== null ? first.startTime : '08:00';
    endTime = first !== null ? first.endTime : '08:45';
  }
  return [startTime, endTime];
}

function buildItem(name: string, teacher: string, location: string, weekday: number,
  range: PeriodRange, segment: WeekSegment, periods: PeriodSlot[], term: number): ScheduleItem {
  const times = deriveTimes(range, periods);
  const item = new ScheduleItem();
  item.name = name;
  item.teacher = teacher;
  item.location = location;
  item.weekday = weekday;
  item.startPeriod = range.startPeriod;
  item.endPeriod = range.endPeriod;
  item.startWeek = segment.startWeek;
  item.endWeek = segment.endWeek;
  item.weekParity = segment.parity;
  item.startTime = times[0];
  item.endTime = times[1];
  item.term = term;
  return item;
}

function isMakeupFlag(value: Object | undefined): boolean {
  return value === 1 || value === true || (typeof value === 'string' && value.trim() === '1');
}

function hasMakeupPrefix(name: string): boolean {
  return /^\s*(?:【\s*调\s*】|【\s*tune\s*】|\[\s*调\s*\]|（\s*调\s*）|\(\s*调\s*\))/i.test(name);
}

export function fromKbList(rows: ZhengfangKbRow[], term: number, periods: PeriodSlot[]): ParsedSchedule {
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  for (let index = 0; index < rows.length; index++) {
    const row = rows[index];
    let name = (row.kcmc ?? '').trim();
    if (name.length > 0 && isMakeupFlag(row.jxbsftkbj) && !hasMakeupPrefix(name)) {
      name = `【调】${name}`;
    }
    const teacher = (row.xm ?? '').trim();
    const location = (row.cdmc ?? '').trim();
    const weekday = parseWeekday(numericWeekday(row.xqj), row.xqjmc ?? '');
    const range = parsePeriodLabel(row.jcs ?? row.jc ?? '');
    const weeks = parseWeekRange(row.zcd ?? '');

    const problems: string[] = [];
    if (name.length === 0) {
      problems.push('课程名为空');
    }
    if (weekday === null) {
      problems.push('星期无法识别');
    }
    if (range === null) {
      problems.push('节次无法识别');
    }
    if (weeks.length === 0) {
      problems.push('周次无法识别');
    }
    if (problems.length > 0 || weekday === null || range === null) {
      warnings.push(`「${name.length > 0 ? name : `第 ${index + 1} 条`}」${problems.join('、')}`);
      continue;
    }
    for (const segment of weeks) {
      items.push(buildItem(name, teacher, location, weekday, range, segment, periods, term));
    }
  }
  return new ParsedSchedule(items, warnings);
}

export function fromListViewBlocks(blocks: ListViewBlock[], term: number, periods: PeriodSlot[]): ParsedSchedule {
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  for (const block of blocks) {
    const name = block.name.trim();
    const range = parsePeriodLabel(block.periodText);
    const weeks = parseWeekRange(block.weekText);
    if (name.length === 0 || range === null || weeks.length === 0) {
      const rawWeek = block.weekText.trim();
      const rawPeriod = block.periodText.trim();
      warnings.push(
        `「${name.length > 0 ? name : '空课块'}」无法识别周次或节次（周:${rawWeek.length > 0 ? rawWeek : '空'} / 节:${rawPeriod.length > 0 ? rawPeriod : '空'}）`
      );
      continue;
    }
    for (const segment of weeks) {
      items.push(buildItem(name, block.teacherText.trim(), block.locationText.trim(),
        block.weekday, range, segment, periods, term));
    }
  }
  return new ParsedSchedule(items, warnings);
}

function looksLikeLocation(line: string): boolean {
  if (line.trim().length === 0) {
    return false;
  }
  const placeWords: string[] = ['楼', '教', '室', '馆', '场', '厅', '机房', '实验室', '中心', '校区', '阶梯'];
  for (const word of placeWords) {
    if (line.indexOf(word) >= 0) {
      return true;
    }
  }
  return false;
}

function isCourseNameLine(line: string): boolean {
  return line.length > 0 && parseWeekRange(line).length === 0 && parsePeriodLabel(line) === null &&
    !looksLikeLocation(line) && !allDigits(line);
}

function hasPeriodMarker(line: string): boolean {
  return line.indexOf('节') >= 0 || line.indexOf('第') >= 0 ||
    line.indexOf('(') >= 0 || line.indexOf('（') >= 0;
}

export function splitCellBlocks(text: string): string[][] {
  const blocks: string[][] = [];
  if (text.length === 0) {
    return blocks;
  }
  const lines: string[] = [];
  for (const raw of text.split('\n')) {
    const line = raw.trim();
    if (line.length > 0) {
      lines.push(line);
    }
  }
  let current: string[] = [];
  for (const line of lines) {
    const complete = current.length > 0 && current.some((value: string) => looksLikeLocation(value));
    if (line.indexOf('周') >= 0 && parseWeekRange(line).length > 0 && complete) {
      const courseName = current[current.length - 1];
      if (isCourseNameLine(courseName)) {
        current.splice(current.length - 1, 1);
        if (current.length > 0) {
          blocks.push(current);
        }
        current = [courseName];
      }
    }
    current.push(line);
  }
  if (current.length > 0) {
    blocks.push(current);
  }
  return blocks;
}

function blockToItems(lines: string[], weekday: number, fallback: PeriodRange | null,
  periods: PeriodSlot[], term: number): ParsedSchedule {
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  const name = (lines.length > 0 ? lines[0] : '').trim();
  let weekLine = '';
  let periodLine = '';
  const rest: string[] = [];

  for (let index = 1; index < lines.length; index++) {
    const line = lines[index];
    if (weekLine.length === 0 && line.indexOf('周') >= 0 && parseWeekRange(line).length > 0) {
      weekLine = line;
      continue;
    }
    if (periodLine.length === 0 && hasPeriodMarker(line) &&
      (parsePeriodLabel(line) !== null || extractPeriodFromMixed(line) !== null)) {
      periodLine = line;
      continue;
    }
    rest.push(line);
  }

  const weeks = parseWeekRange(weekLine);
  let range = parsePeriodLabel(periodLine);
  if (range === null) {
    range = extractPeriodFromMixed(periodLine);
  }
  if (range === null) {
    range = extractPeriodFromMixed(weekLine);
  }
  if (range === null) {
    range = parsePeriodLabel(weekLine);
  }
  if (range === null) {
    range = fallback;
  }
  if (name.length === 0 || weeks.length === 0 || range === null) {
    const rawWeek = weekLine.trim().length > 0
      ? weekLine.trim()
      : lines.slice(1).join(' ').trim().substring(0, 40);
    const rawPeriod = periodLine.trim().length > 0
      ? periodLine.trim()
      : (fallback !== null ? `${fallback.startPeriod}-${fallback.endPeriod}` : '');
    warnings.push(
      `「${name.length > 0 ? name : '空课块'}」无法识别周次或节次（周:${rawWeek.length > 0 ? rawWeek : '空'} / 节:${rawPeriod.length > 0 ? rawPeriod : '空'}）`
    );
    return new ParsedSchedule(items, warnings);
  }

  let teacher = '';
  let location = '';
  for (const line of rest) {
    if (location.length === 0 && looksLikeLocation(line)) {
      location = line.trim();
      continue;
    }
    if (teacher.length === 0) {
      teacher = line.trim();
    }
  }

  for (const segment of weeks) {
    items.push(buildItem(name, teacher, location, weekday, range, segment, periods, term));
  }
  return new ParsedSchedule(items, warnings);
}

export function fromTableRows(rows: string[][], term: number, periods: PeriodSlot[]): ParsedSchedule {
  const items: ScheduleItem[] = [];
  const warnings: string[] = [];
  let headerIndex = -1;
  const weekdayByCol: Map<number, number> = new Map<number, number>();

  for (let rowIndex = 0; rowIndex < rows.length; rowIndex++) {
    const map: Map<number, number> = new Map<number, number>();
    for (let col = 0; col < rows[rowIndex].length; col++) {
      const weekday = parseWeekday(null, rows[rowIndex][col]);
      if (weekday !== null) {
        map.set(col, weekday);
      }
    }
    if (map.size >= 2) {
      headerIndex = rowIndex;
      map.forEach((value: number, key: number) => weekdayByCol.set(key, value));
      break;
    }
  }
  if (headerIndex < 0 || weekdayByCol.size === 0) {
    warnings.push('未识别到课表星期表头');
    return new ParsedSchedule(items, warnings);
  }

  let firstWeekdayCol = Number.MAX_SAFE_INTEGER;
  weekdayByCol.forEach((_: number, key: number) => {
    if (key < firstWeekdayCol) {
      firstWeekdayCol = key;
    }
  });
  if (firstWeekdayCol === Number.MAX_SAFE_INTEGER) {
    firstWeekdayCol = 1;
  }

  for (let rowIndex = headerIndex + 1; rowIndex < rows.length; rowIndex++) {
    const row = rows[rowIndex];
    let rowPeriod: PeriodRange | null = null;
    const leftLimit = Math.min(firstWeekdayCol, row.length);
    for (let leftCol = 0; leftCol < leftLimit; leftCol++) {
      const candidate = parsePeriodLabel(row[leftCol]);
      if (candidate !== null) {
        rowPeriod = candidate;
        break;
      }
    }
    for (let col = firstWeekdayCol; col < row.length; col++) {
      const weekday = weekdayByCol.get(col);
      if (weekday === undefined) {
        continue;
      }
      const cell = row[col];
      if (cell.length === 0) {
        continue;
      }
      for (const block of splitCellBlocks(cell)) {
        const parsed = blockToItems(block, weekday, rowPeriod, periods, term);
        for (const warning of parsed.warnings) {
          warnings.push(warning);
        }
        for (const item of parsed.items) {
          items.push(item);
        }
      }
    }
  }
  return new ParsedSchedule(items, warnings);
}

export function unwrapJsonString(raw: string): string {
  let value = raw;
  for (let depth = 0; depth < 3; depth++) {
    if (value.length < 2 || value.charAt(0) !== '"' || value.charAt(value.length - 1) !== '"') {
      return value;
    }
    let decoded = '';
    try {
      const parsed = JSON.parse(value) as Object;
      if (typeof parsed !== 'string') {
        return value;
      }
      decoded = parsed as string;
    } catch (error) {
      return value;
    }
    if (decoded.length === 0 || decoded === value) {
      return value;
    }
    value = decoded;
  }
  return value;
}

export function parseSnapshot(text: string, term: number, periods: PeriodSlot[]): ParsedSchedule {
  const raw = unwrapJsonString(text.trim());
  if (raw.length === 0) {
    return new ParsedSchedule([], []);
  }

  if (raw.charAt(0) === '{' || raw.charAt(0) === '[') {
    try {
      if (raw.charAt(0) === '[') {
        const array = JSON.parse(raw) as ZhengfangKbRow[];
        return fromKbList(array, term, periods);
      }
      const envelope = JSON.parse(raw) as KbListEnvelope;
      if (envelope.kbList !== undefined && envelope.kbList !== null) {
        return fromKbList(envelope.kbList, term, periods);
      }
      return new ParsedSchedule([], ['课表 JSON 缺少课程列表（kbList）']);
    } catch (error) {
      // 形似 JSON 实则不是（例如以 { 开头的脚本片段）→ 继续按 HTML 处理。
    }
  }

  const blocks = extractListViewBlocks(raw);
  if (blocks.length > 0) {
    return fromListViewBlocks(blocks, term, periods);
  }

  const merged: ScheduleItem[] = [];
  const warnings: string[] = [];
  for (const table of extractTableRows(raw)) {
    const parsed = fromTableRows(table, term, periods);
    for (const item of parsed.items) {
      merged.push(item);
    }
    for (const warning of parsed.warnings) {
      warnings.push(warning);
    }
  }
  if (merged.length === 0 && warnings.length === 0) {
    warnings.push('未能从页面中识别出课表结构，请确认已打开课表查询页（或课表以列表/网格形式显示）');
  }
  return new ParsedSchedule(merged, warnings);
}

export function looksLikeLoginPage(html: string): boolean {
  const lower = html.toLowerCase();
  return lower.indexOf('name="yhm"') >= 0 || lower.indexOf('id="yhm"') >= 0 ||
    lower.indexOf('name="mm"') >= 0 || lower.indexOf('用户登录') >= 0 ||
    lower.indexOf('/login') >= 0 && lower.indexOf('passport') >= 0;
}

export function plainTextTitle(html: string): string {
  const match = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(html);
  return match !== null ? stripTags(match[1]).trim() : '';
}
