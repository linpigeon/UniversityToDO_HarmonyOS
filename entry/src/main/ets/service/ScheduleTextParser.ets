import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from './Timetable';

export class ScheduleTextParser {
  static parse(text: string, periods: PeriodSlot[] = []): ScheduleItem[] {
    const content = text.trim();
    if (content.length === 0) {
      throw new Error('课表文本为空');
    }
    const delimiter = content.indexOf('\t') >= 0 ? '\t' : ',';
    const records = ScheduleTextParser.records(content, delimiter);
    const items: ScheduleItem[] = [];
    for (let index = 0; index < records.length; index++) {
      const row = records[index];
      if (index === 0 && row.length > 0 && row[0].replace(/^\uFEFF/, '').trim() === '课程名') {
        continue;
      }
      if (row.length < 11) {
        throw new Error(`第 ${index + 1} 行只有 ${row.length} 列，应为 11 列`);
      }
      try {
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
        const hasStart = row[9].trim().length > 0;
        const hasEnd = row[10].trim().length > 0;
        if (hasStart !== hasEnd) {
          throw new Error('开始时间和结束时间必须同时填写或同时留空');
        }
        const startSlot = periods.find((slot: PeriodSlot): boolean => slot.period === item.startPeriod);
        const endSlot = periods.find((slot: PeriodSlot): boolean => slot.period === item.endPeriod);
        if (!hasStart) {
          if (!startSlot || !endSlot) {
            throw new Error('时间留空时需要有效的节次时间表');
          }
          item.startTime = startSlot.startTime;
          item.endTime = endSlot.endTime;
        } else {
          item.startTime = ScheduleTextParser.time(row[9]);
          item.endTime = ScheduleTextParser.time(row[10]);
        }
        if (periods.length > 0 && (!startSlot || !endSlot ||
          Timetable.rangeIncludesDisabled(periods, item.startPeriod, item.endPeriod))) {
          throw new Error('所选节次不存在或包含已停用的节次');
        }
        if (!Timetable.isValid(item)) {
          throw new Error('课程时间、星期、节次或周次超出有效范围');
        }
        items.push(item);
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
    const labels: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    const index = labels.indexOf(text.replace('星期', '周').replace('周天', '周日'));
    if (index < 0) {
      throw new Error(`无法识别星期“${text}”`);
    }
    return index + 1;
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
    if (text === '单周' || text === 'Odd' || text === '1') {
      return WeekParity.Odd;
    }
    if (text === '双周' || text === 'Even' || text === '2') {
      return WeekParity.Even;
    }
    if (text.length === 0 || text === '每周' || text === 'Every' || text === '0') {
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
