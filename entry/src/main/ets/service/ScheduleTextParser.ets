import { defaultPeriods, PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from './Timetable';

class HeaderColumnMap {
  nameIdx: number = -1;
  teacherIdx: number = -1;
  locationIdx: number = -1;
  weekdayIdx: number = -1;
  periodRangeIdx: number = -1;
  startPeriodIdx: number = -1;
  endPeriodIdx: number = -1;
  weekRangeIdx: number = -1;
  startWeekIdx: number = -1;
  endWeekIdx: number = -1;
  parityIdx: number = -1;
  startTimeIdx: number = -1;
  endTimeIdx: number = -1;
  noteIdx: number = -1;
  creditIdx: number = -1;
}

class WeekSegmentSpec {
  startWeek: number = 1;
  endWeek: number = 20;
  parity: WeekParity = WeekParity.Every;

  constructor(startWeek: number, endWeek: number, parity: WeekParity) {
    this.startWeek = startWeek;
    this.endWeek = endWeek;
    this.parity = parity;
  }
}

export class ScheduleTextParser {
  static parse(text: string, periods: PeriodSlot[] = []): ScheduleItem[] {
    const content = text.replace(/^\uFEFF/, '').trim();
    if (content.length === 0) {
      throw new Error('课表文本为空');
    }
    const delimiter = content.indexOf('\t') >= 0 ? '\t' : ',';
    const records = ScheduleTextParser.records(content, delimiter);
    if (records.length === 0) {
      throw new Error('没有可导入的课程记录');
    }

    const headerMap = ScheduleTextParser.detectHeaderMap(records[0]);
    const items: ScheduleItem[] = [];
    const startIndex = headerMap !== null ? 1 : 0;

    for (let index = startIndex; index < records.length; index++) {
      const row = records[index];
      try {
        if (headerMap !== null) {
          const parsedRowItems = ScheduleTextParser.parseHeaderRow(row, headerMap, periods);
          for (const it of parsedRowItems) {
            items.push(it);
          }
        } else {
          items.push(ScheduleTextParser.parseLegacyRow(row, periods));
        }
      } catch (error) {
        const detail = error instanceof Error ? error.message : '格式错误';
        throw new Error(`第 ${index + 1} 行：${detail}`);
      }
    }
    if (items.length === 0) {
      throw new Error('没有可导入的课程记录');
    }
    return items;
  }

  static exportCsv(items: ScheduleItem[]): string {
    const lines: string[] = ['课程名称,星期,开始节数,结束节数,老师,地点,周数,开始时间,结束时间'];
    for (const item of items) {
      const weekPart = item.startWeek === item.endWeek
        ? `${item.startWeek}`
        : `${item.startWeek}-${item.endWeek}`;
      const paritySuffix = item.weekParity === WeekParity.Odd
        ? '单'
        : (item.weekParity === WeekParity.Even ? '双' : '');
      const cells: string[] = [
        ScheduleTextParser.csvEscape(item.name),
        `${item.weekday}`,
        `${item.startPeriod}`,
        `${item.endPeriod}`,
        ScheduleTextParser.csvEscape(item.teacher),
        ScheduleTextParser.csvEscape(item.location),
        ScheduleTextParser.csvEscape(`${weekPart}${paritySuffix}`),
        ScheduleTextParser.csvEscape(item.startTime),
        ScheduleTextParser.csvEscape(item.endTime)
      ];
      lines.push(cells.join(','));
    }
    return lines.join('\n');
  }

  private static csvEscape(raw: string): string {
    const val = raw ?? '';
    if (val.indexOf(',') >= 0 || val.indexOf('"') >= 0 || val.indexOf('\n') >= 0 || val.indexOf('\r') >= 0) {
      return `"${val.replace(/"/g, '""')}"`;
    }
    return val;
  }

  private static detectHeaderMap(firstRow: string[]): HeaderColumnMap | null {
    const map = new HeaderColumnMap();
    for (let i = 0; i < firstRow.length; i++) {
      const raw = firstRow[i].replace(/^\uFEFF/, '').trim();
      const norm = raw.toLowerCase().replace(/[\s_-]+/g, '');
      if (norm.length === 0) {
        continue;
      }
      if (map.nameIdx < 0 && /^(课程名称|课程名|课程|科目|coursename|course|subject|name)$/.test(norm)) {
        map.nameIdx = i;
      } else if (map.teacherIdx < 0 && /^(教师|老师|任课教师|授课教师|teacher|instructor)$/.test(norm)) {
        map.teacherIdx = i;
      } else if (map.locationIdx < 0 && /^(地点|教室|上课地点|上课教室|location|room|classroom)$/.test(norm)) {
        map.locationIdx = i;
      } else if (map.weekdayIdx < 0 && /^(星期|周几|礼拜|weekday|day|周)$/.test(norm)) {
        map.weekdayIdx = i;
      } else if (map.startPeriodIdx < 0 && /^(开始节数|起始节数|起始节|开始节|startperiod)$/.test(norm)) {
        map.startPeriodIdx = i;
      } else if (map.endPeriodIdx < 0 && /^(结束节数|结束节|终止节数|终止节|endperiod)$/.test(norm)) {
        map.endPeriodIdx = i;
      } else if (map.periodRangeIdx < 0 && /^(节次|上课节次|节数|节|periods|period|node|section)$/.test(norm)) {
        map.periodRangeIdx = i;
      } else if (map.startWeekIdx < 0 && /^(起始周|开始周|startweek)$/.test(norm)) {
        map.startWeekIdx = i;
      } else if (map.endWeekIdx < 0 && /^(结束周|终止周|endweek)$/.test(norm)) {
        map.endWeekIdx = i;
      } else if (map.parityIdx < 0 && /^(单双周|单双|weekparity|parity)$/.test(norm)) {
        map.parityIdx = i;
      } else if (map.weekRangeIdx < 0 && /^(周数|周次|上课周次|上课周|周|weeks|week)$/.test(norm)) {
        map.weekRangeIdx = i;
      } else if (map.startTimeIdx < 0 && /^(开始时间|上课时间|starttime)$/.test(norm)) {
        map.startTimeIdx = i;
      } else if (map.endTimeIdx < 0 && /^(结束时间|下课时间|endtime)$/.test(norm)) {
        map.endTimeIdx = i;
      } else if (map.noteIdx < 0 && /^(备注|说明|note|remark)$/.test(norm)) {
        map.noteIdx = i;
      } else if (map.creditIdx < 0 && /^(学分|credit)$/.test(norm)) {
        map.creditIdx = i;
      }
    }
    const hasCourse = map.nameIdx >= 0;
    const hasWeekday = map.weekdayIdx >= 0;
    const hasPeriod = map.periodRangeIdx >= 0 || map.startPeriodIdx >= 0;
    return (hasCourse && hasWeekday && hasPeriod) ? map : null;
  }

  private static cell(row: string[], index: number): string {
    return index >= 0 && index < row.length ? row[index].replace(/^\uFEFF/, '').trim() : '';
  }

  private static parseLegacyRow(row: string[], periods: PeriodSlot[]): ScheduleItem {
    if (row.length < 11) {
      throw new Error(`只有 ${row.length} 列，应为 11 列`);
    }
    const item = new ScheduleItem();
    item.name = row[0].replace(/^\uFEFF/, '').trim();
    item.teacher = row[1].trim();
    item.location = row[2].trim();
    item.weekday = ScheduleTextParser.weekday(row[3]);
    item.startPeriod = ScheduleTextParser.integer(row[4], '起始节');
    item.endPeriod = ScheduleTextParser.integer(row[5], '结束节');
    item.startWeek = ScheduleTextParser.integer(row[6], '起始周');
    item.endWeek = ScheduleTextParser.integer(row[7], '结束周');
    item.weekParity = ScheduleTextParser.parity(row[8]);
    ScheduleTextParser.assignItemTimes(item, row[9].trim(), row[10].trim(), periods, true);
    if (!Timetable.isValid(item)) {
      throw new Error('课程时间、星期、节次或周次超出有效范围');
    }
    return item;
  }

  private static parseHeaderRow(row: string[], map: HeaderColumnMap, periods: PeriodSlot[]): ScheduleItem[] {
    const name = ScheduleTextParser.cell(row, map.nameIdx);
    if (name.length === 0) {
      throw new Error('课程名称不能为空');
    }
    const teacher = ScheduleTextParser.cell(row, map.teacherIdx);
    const location = ScheduleTextParser.cell(row, map.locationIdx);
    const weekday = ScheduleTextParser.weekday(ScheduleTextParser.cell(row, map.weekdayIdx));

    let startPeriod = 0;
    let endPeriod = 0;
    if (map.startPeriodIdx >= 0 && map.endPeriodIdx >= 0) {
      startPeriod = ScheduleTextParser.integer(ScheduleTextParser.cell(row, map.startPeriodIdx), '起始节');
      endPeriod = ScheduleTextParser.integer(ScheduleTextParser.cell(row, map.endPeriodIdx), '结束节');
    } else if (map.periodRangeIdx >= 0) {
      const range = ScheduleTextParser.parsePeriodRange(ScheduleTextParser.cell(row, map.periodRangeIdx));
      startPeriod = range[0];
      endPeriod = range[1];
    } else if (map.startPeriodIdx >= 0) {
      startPeriod = ScheduleTextParser.integer(ScheduleTextParser.cell(row, map.startPeriodIdx), '起始节');
      endPeriod = startPeriod;
    } else {
      throw new Error('缺少节次信息');
    }

    const explicitParity = map.parityIdx >= 0
      ? ScheduleTextParser.parity(ScheduleTextParser.cell(row, map.parityIdx))
      : WeekParity.Every;

    let segments: WeekSegmentSpec[] = [];
    if (map.startWeekIdx >= 0 && map.endWeekIdx >= 0) {
      const sw = ScheduleTextParser.integer(ScheduleTextParser.cell(row, map.startWeekIdx), '起始周');
      const ew = ScheduleTextParser.integer(ScheduleTextParser.cell(row, map.endWeekIdx), '结束周');
      segments = [new WeekSegmentSpec(sw, ew, explicitParity)];
    } else if (map.weekRangeIdx >= 0) {
      const weekExpr = ScheduleTextParser.cell(row, map.weekRangeIdx);
      segments = ScheduleTextParser.parseWeekSegments(weekExpr, explicitParity);
    } else {
      segments = [new WeekSegmentSpec(1, 20, explicitParity)];
    }

    const hasTimeCols = map.startTimeIdx >= 0 && map.endTimeIdx >= 0;
    const rawStartTime = ScheduleTextParser.cell(row, map.startTimeIdx);
    const rawEndTime = ScheduleTextParser.cell(row, map.endTimeIdx);
    const note = ScheduleTextParser.cell(row, map.noteIdx);
    const creditText = ScheduleTextParser.cell(row, map.creditIdx);
    let credit = 0;
    if (creditText.length > 0) {
      const parsedCredit = Number(creditText);
      if (Number.isFinite(parsedCredit) && parsedCredit >= 0) {
        credit = parsedCredit;
      }
    }

    const built: ScheduleItem[] = [];
    for (const seg of segments) {
      const item = new ScheduleItem();
      item.name = name;
      item.teacher = teacher;
      item.location = location;
      item.weekday = weekday;
      item.startPeriod = startPeriod;
      item.endPeriod = endPeriod;
      item.startWeek = seg.startWeek;
      item.endWeek = seg.endWeek;
      item.weekParity = seg.parity;
      item.note = note;
      item.credit = credit;
      ScheduleTextParser.assignItemTimes(item, rawStartTime, rawEndTime, periods, hasTimeCols);
      if (!Timetable.isValid(item)) {
        throw new Error('课程时间、星期、节次或周次超出有效范围');
      }
      built.push(item);
    }
    return built;
  }

  private static assignItemTimes(
    item: ScheduleItem,
    rawStartTime: string,
    rawEndTime: string,
    periods: PeriodSlot[],
    strictTimePair: boolean
  ): void {
    const hasStart = rawStartTime.length > 0;
    const hasEnd = rawEndTime.length > 0;
    if (strictTimePair && hasStart !== hasEnd) {
      throw new Error('开始时间和结束时间必须同时填写或同时留空');
    }
    const effectivePeriods = periods.length > 0 ? periods : defaultPeriods();
    const startSlot = effectivePeriods.find((slot: PeriodSlot): boolean => slot.period === item.startPeriod);
    const endSlot = effectivePeriods.find((slot: PeriodSlot): boolean => slot.period === item.endPeriod);
    if (periods.length > 0 && (!startSlot || !endSlot ||
      Timetable.rangeIncludesDisabled(periods, item.startPeriod, item.endPeriod))) {
      throw new Error('所选节次不存在或包含已停用的节次');
    }
    if (!hasStart || !hasEnd) {
      if (!startSlot || !endSlot) {
        throw new Error('时间留空时需要有效的节次时间表');
      }
      item.startTime = startSlot.startTime;
      item.endTime = endSlot.endTime;
    } else {
      item.startTime = ScheduleTextParser.time(rawStartTime);
      item.endTime = ScheduleTextParser.time(rawEndTime);
    }
  }

  private static parsePeriodRange(raw: string): number[] {
    const cleaned = raw.replace(/[第节\s]/g, '').trim();
    const rangeMatch = /^(\d{1,2})\s*[-–—~～至到]\s*(\d{1,2})$/.exec(cleaned);
    if (rangeMatch !== null) {
      return [Number(rangeMatch[1]), Number(rangeMatch[2])];
    }
    const single = ScheduleTextParser.integer(cleaned, '节次');
    return [single, single];
  }

  private static parseWeekSegments(raw: string, fallbackParity: WeekParity): WeekSegmentSpec[] {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return [new WeekSegmentSpec(1, 20, fallbackParity)];
    }
    const tokens = trimmed.split(/[,，、;；]+/).map((t: string) => t.trim()).filter((t: string) => t.length > 0);
    if (tokens.length === 0) {
      throw new Error(`无法识别周数“${raw}”`);
    }

    let trailingGlobalParity: WeekParity = WeekParity.Every;
    let earlierHasExplicitParity = false;
    const lastToken = tokens[tokens.length - 1];
    if (tokens.length > 1) {
      for (let i = 0; i < tokens.length - 1; i++) {
        if (tokens[i].indexOf('单') >= 0 || tokens[i].indexOf('双') >= 0) {
          earlierHasExplicitParity = true;
          break;
        }
      }
      if (!earlierHasExplicitParity) {
        if (lastToken.indexOf('单') >= 0) {
          trailingGlobalParity = WeekParity.Odd;
        } else if (lastToken.indexOf('双') >= 0) {
          trailingGlobalParity = WeekParity.Even;
        }
      }
    }

    const segments: WeekSegmentSpec[] = [];
    const singleWeeks: number[] = [];

    for (const token of tokens) {
      let partParity = WeekParity.Every;
      if (token.indexOf('单') >= 0) {
        partParity = WeekParity.Odd;
      } else if (token.indexOf('双') >= 0) {
        partParity = WeekParity.Even;
      } else if (trailingGlobalParity !== WeekParity.Every) {
        partParity = trailingGlobalParity;
      } else if (fallbackParity !== WeekParity.Every) {
        partParity = fallbackParity;
      }

      const cleaned = token.replace(/[第周单双()（）\[\]【】\s]/g, '');
      const rangeMatch = /^(\d{1,2})\s*[-–—~～至到]\s*(\d{1,2})$/.exec(cleaned);
      if (rangeMatch !== null) {
        if (singleWeeks.length > 0) {
          for (const compressed of Timetable.compressWeeksToSegments(singleWeeks)) {
            segments.push(new WeekSegmentSpec(compressed.startWeek, compressed.endWeek,
              compressed.parity !== WeekParity.Every ? compressed.parity : fallbackParity));
          }
          singleWeeks.length = 0;
        }
        segments.push(new WeekSegmentSpec(Number(rangeMatch[1]), Number(rangeMatch[2]), partParity));
        continue;
      }
      const singleNum = Number(cleaned);
      if (Number.isInteger(singleNum) && singleNum >= 1 && singleNum <= Timetable.MAX_WEEK) {
        if (partParity !== WeekParity.Every) {
          segments.push(new WeekSegmentSpec(singleNum, singleNum, partParity));
        } else {
          singleWeeks.push(singleNum);
        }
        continue;
      }
      throw new Error(`无法识别周数“${token}”`);
    }

    if (singleWeeks.length > 0) {
      for (const compressed of Timetable.compressWeeksToSegments(singleWeeks)) {
        segments.push(new WeekSegmentSpec(compressed.startWeek, compressed.endWeek,
          compressed.parity !== WeekParity.Every ? compressed.parity : fallbackParity));
      }
    }
    return segments;
  }

  private static records(text: string, delimiter: string): string[][] {
    const result: string[][] = [];
    let row: string[] = [];
    let field = '';
    let quoted = false;
    for (let index = 0; index < text.length; index++) {
      const char = text[index];
      if (quoted) {
        if (char === '"') {
          if (index + 1 < text.length && text[index + 1] === '"') {
            field += '"';
            index++;
          } else {
            quoted = false;
          }
        } else {
          field += char;
        }
        continue;
      }
      if (char === '"' && field.trim().length === 0) {
        quoted = true;
      } else if (char === delimiter) {
        row.push(field);
        field = '';
      } else if (char === '\n') {
        row.push(field);
        if (row.some((value: string): boolean => value.trim().length > 0)) {
          result.push(row);
        }
        row = [];
        field = '';
      } else if (char !== '\r') {
        field += char;
      }
    }
    if (quoted) {
      throw new Error('存在未闭合的引号');
    }
    row.push(field);
    if (row.some((value: string): boolean => value.trim().length > 0)) {
      result.push(row);
    }
    return result;
  }

  private static weekday(value: string): number {
    const text = value.trim();
    const numeric = Number(text);
    if (Number.isInteger(numeric) && numeric >= 1 && numeric <= 7) {
      return numeric;
    }
    const lower = text.toLowerCase();
    const enMap: Record<string, number> = {
      'mon': 1, 'monday': 1,
      'tue': 2, 'tues': 2, 'tuesday': 2,
      'wed': 3, 'wednesday': 3,
      'thu': 4, 'thur': 4, 'thurs': 4, 'thursday': 4,
      'fri': 5, 'friday': 5,
      'sat': 6, 'saturday': 6,
      'sun': 7, 'sunday': 7
    };
    if (enMap[lower] !== undefined) {
      return enMap[lower];
    }
    const normalizedZh = text
      .replace(/^星期/, '')
      .replace(/^礼拜/, '')
      .replace(/^周/, '')
      .replace('天', '日')
      .replace('七', '日');
    const zhTokens: string[] = ['一', '二', '三', '四', '五', '六', '日'];
    const idx = zhTokens.indexOf(normalizedZh);
    if (idx >= 0) {
      return idx + 1;
    }
    throw new Error(`无法识别星期“${text}”`);
  }

  private static integer(value: string, label: string): number {
    const parsed = Number(value.trim());
    if (!Number.isInteger(parsed)) {
      throw new Error(`${label}必须为整数`);
    }
    return parsed;
  }

  private static parity(value: string): WeekParity {
    const text = value.trim();
    if (text === '单周' || text === '单' || text === 'Odd' || text === 'odd' || text === '1') {
      return WeekParity.Odd;
    }
    if (text === '双周' || text === '双' || text === 'Even' || text === 'even' || text === '2') {
      return WeekParity.Even;
    }
    if (text.length === 0 || text === '每周' || text === '全部' || text === 'Every' || text === 'every' || text === '0') {
      return WeekParity.Every;
    }
    throw new Error(`无法识别单双周“${text}”`);
  }

  private static time(value: string): string {
    const match = /^(\d{1,2}):(\d{2})(?::\d{2})?$/.exec(value.trim());
    if (!match) {
      throw new Error(`时间“${value}”应为 H:mm`);
    }
    const result = `${match[1].padStart(2, '0')}:${match[2]}`;
    if (!Timetable.isValidTime(result)) {
      throw new Error(`时间“${value}”超出有效范围`);
    }
    return result;
  }
}
