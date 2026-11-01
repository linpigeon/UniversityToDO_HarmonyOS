import { ScheduleItem, WeekParity } from '../model/Schedule';
import { createId } from '../common/DateUtils';
import { Timetable } from './Timetable';

export class ScheduleMergeResult {
  added: number = 0;
  updated: number = 0;
  skipped: number = 0;

  hasChanges(): boolean {
    return this.added > 0 || this.updated > 0;
  }

  describe(): string {
    return `新增 ${this.added}、更新 ${this.updated}、跳过 ${this.skipped}`;
  }
}

export class ScheduleMergeOutcome {
  items: ScheduleItem[] = [];
  result: ScheduleMergeResult = new ScheduleMergeResult();
  error: string = '';
}

export class ScheduleMerge {
  static matchKey(item: ScheduleItem): string {
    return `${item.term}|${item.name.trim().toLowerCase()}|${item.weekday}|${item.startPeriod}|` +
      `${item.endPeriod}|${item.startWeek}|${item.endWeek}|${item.weekParity}`;
  }

  static sameContent(left: ScheduleItem, right: ScheduleItem): boolean {
    return left.weekParity === right.weekParity &&
      (left.teacher ?? '') === (right.teacher ?? '') &&
      (left.location ?? '') === (right.location ?? '') &&
      left.startTime === right.startTime && left.endTime === right.endTime;
  }

  static merge(existing: ScheduleItem[], incoming: ScheduleItem[], term: number): ScheduleMergeOutcome {
    const outcome = new ScheduleMergeOutcome();
    const normalized: ScheduleItem[] = [];
    for (const raw of incoming) {
      const item = ScheduleItem.from(raw);
      item.term = term !== 0 ? term : item.term;
      if (!Timetable.isValid(item)) {
        outcome.error = `导入数据存在不合法课程（${item.name.length > 0 ? item.name : '未命名'}），已整批取消`;
        return outcome;
      }
      normalized.push(item);
    }

    const merged: ScheduleItem[] = existing.map((item: ScheduleItem) => ScheduleItem.from(item));
    const byKey: Map<string, number> = new Map<string, number>();
    for (let index = 0; index < merged.length; index++) {
      byKey.set(ScheduleMerge.matchKey(merged[index]), index);
    }

    for (const item of normalized) {
      const key = ScheduleMerge.matchKey(item);
      const hitIndex = byKey.get(key);
      if (hitIndex === undefined) {
        item.id = item.id.length > 0 ? item.id : createId('class-');
        merged.push(item);
        byKey.set(key, merged.length - 1);
        outcome.result.added++;
        continue;
      }
      const hit = merged[hitIndex];
      if (ScheduleMerge.sameContent(hit, item)) {
        outcome.result.skipped++;
        continue;
      }
      item.id = hit.id;
      merged[hitIndex] = item;
      outcome.result.updated++;
    }

    outcome.items = merged;
    return outcome;
  }
}

export function parityLabel(parity: WeekParity): string {
  if (parity === WeekParity.Odd) {
    return '单周';
  }
  if (parity === WeekParity.Even) {
    return '双周';
  }
  return '每周';
}
