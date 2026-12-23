import { ScheduleItem, WeekParity } from '../model/Schedule';
import { createId } from '../common/DateUtils';
import { Timetable } from './Timetable';

export class ScheduleMergeResult {
  added: number = 0;
  updated: number = 0;
  removed: number = 0;
  skipped: number = 0;

  hasChanges(): boolean {
    return this.added > 0 || this.updated > 0 || this.removed > 0;
  }

  describe(): string {
    if (this.removed > 0) {
      return `新增 ${this.added}、更新 ${this.updated}、清理 ${this.removed}、跳过 ${this.skipped}`;
    }
    return `新增 ${this.added}、更新 ${this.updated}、跳过 ${this.skipped}`;
  }
}

export class ScheduleMergeOutcome {
  items: ScheduleItem[] = [];
  result: ScheduleMergeResult = new ScheduleMergeResult();
  error: string = '';
}

export class ScheduleMerge {
  static normalizeCourseName(name: string): string {
    let cleaned = name.trim();
    const prefixRe = /^(?:【\s*(?:调|tune|重修)\s*】|\[\s*调\s*\]|（\s*调\s*）|\(\s*调\s*\))\s*/i;
    while (prefixRe.test(cleaned)) {
      cleaned = cleaned.replace(prefixRe, '').trim();
    }
    return cleaned.replace(/\s+/g, '').toLowerCase();
  }

  static matchKey(item: ScheduleItem): string {
    return `${item.term}|${ScheduleMerge.normalizeCourseName(item.name)}|${item.weekday}|${item.startPeriod}|` +
      `${item.endPeriod}|${item.startWeek}|${item.endWeek}|${item.weekParity}`;
  }

  static sameContent(left: ScheduleItem, right: ScheduleItem): boolean {
    return left.name.trim() === right.name.trim() &&
      left.weekParity === right.weekParity &&
      (left.teacher ?? '') === (right.teacher ?? '') &&
      (left.location ?? '') === (right.location ?? '') &&
      left.startTime === right.startTime && left.endTime === right.endTime;
  }

  private static normalizeIncoming(incoming: ScheduleItem[], term: number, outcome: ScheduleMergeOutcome): ScheduleItem[] | null {
    const normalized: ScheduleItem[] = [];
    for (const raw of incoming) {
      const item = ScheduleItem.from(raw);
      item.term = term !== 0 ? term : item.term;
      if (!Timetable.isValid(item)) {
        outcome.error = `导入数据存在不合法课程（${item.name.length > 0 ? item.name : '未命名'}），已整批取消`;
        return null;
      }
      normalized.push(item);
    }
    return normalized;
  }

  private static applyMerge(base: ScheduleItem[], normalized: ScheduleItem[], outcome: ScheduleMergeOutcome): ScheduleMergeOutcome {
    const merged: ScheduleItem[] = base.map((item: ScheduleItem) => ScheduleItem.from(item));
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

  static merge(existing: ScheduleItem[], incoming: ScheduleItem[], term: number): ScheduleMergeOutcome {
    const outcome = new ScheduleMergeOutcome();
    const normalized = ScheduleMerge.normalizeIncoming(incoming, term, outcome);
    if (normalized === null) {
      return outcome;
    }
    return ScheduleMerge.applyMerge(existing, normalized, outcome);
  }

  static syncImportedTerm(existing: ScheduleItem[], incoming: ScheduleItem[], term: number): ScheduleMergeOutcome {
    const outcome = new ScheduleMergeOutcome();
    const normalized = ScheduleMerge.normalizeIncoming(incoming, term, outcome);
    if (normalized === null) {
      return outcome;
    }

    const incomingCourses: Set<string> = new Set<string>();
    const incomingKeys: Set<string> = new Set<string>();
    for (const item of normalized) {
      incomingCourses.add(ScheduleMerge.normalizeCourseName(item.name));
      incomingKeys.add(ScheduleMerge.matchKey(item));
    }

    const retained: ScheduleItem[] = [];
    for (const rawExisting of existing) {
      const item = ScheduleItem.from(rawExisting);
      const sameTerm = term === 0 || item.term === term;
      const normName = ScheduleMerge.normalizeCourseName(item.name);
      if (sameTerm && incomingCourses.has(normName) && !incomingKeys.has(ScheduleMerge.matchKey(item))) {
        outcome.result.removed++;
        continue;
      }
      retained.push(item);
    }

    return ScheduleMerge.applyMerge(retained, normalized, outcome);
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
