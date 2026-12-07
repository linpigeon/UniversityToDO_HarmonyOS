import { common } from '@kit.AbilityKit';
import { AppDatabase } from '../data/AppDatabase';
import { contains } from '../model/AppSettings';
import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { formatDateTime, startOfDay } from '../common/DateUtils';
import { Timetable } from '../service/Timetable';
import { WidgetSession, WidgetTodo } from './WidgetModels';

export class WidgetData {
  static open(context: common.Context): AppDatabase {
    const database = new AppDatabase();
    database.initializeSync(context);
    return database;
  }

  static async openAsync(context: common.Context): Promise<AppDatabase> {
    const database = new AppDatabase();
    await database.initializeWidget(context);
    return database;
  }

  static todoRows(database: AppDatabase, tab: string): WidgetTodo[] {
    return WidgetData.todos(database, tab).slice(0, 5).map((item: TodoItem): WidgetTodo => {
      const row = new WidgetTodo();
      row.id = item.id;
      row.title = item.title;
      row.detail = tab === 'announcement' ? item.courseName : formatDateTime(item.effectiveDueAt());
      return row;
    });
  }

  static todos(database: AppDatabase, tab: string): TodoItem[] {
    const cache = database.loadCache();
    const local = database.loadLocalState();
    const settings = database.loadSettings();
    const items = cache.items.concat(database.loadManualTodos());
    const now = Date.now();
    const today = startOfDay(now);
    const compareDue = (left: TodoItem, right: TodoItem): number =>
      (left.effectiveDueAt() ?? Number.MAX_SAFE_INTEGER) - (right.effectiveDueAt() ?? Number.MAX_SAFE_INTEGER);
    if (tab === 'announcement') {
      return items.filter((item: TodoItem) => item.kind === TodoKind.Announcement)
        .sort((left: TodoItem, right: TodoItem) => {
          const unread = Number(contains(local.readAnnouncements, left.id)) - Number(contains(local.readAnnouncements, right.id));
          return unread !== 0 ? unread : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
        });
    }
    const active = items.filter((item: TodoItem) => item.kind !== TodoKind.Announcement &&
      item.status !== TodoStatus.Completed &&
      !(contains(local.done, item.id) && (item.kind === TodoKind.Custom || settings.hideLocallyDone)));
    if (tab === 'planned') {
      return active.filter((item: TodoItem) => item.effectiveDueAt() !== null)
        .sort((left: TodoItem, right: TodoItem) => {
          if (settings.listSortModeIndex === 1) {
            const priority = right.priorityAt() - left.priorityAt();
            return priority !== 0 ? priority : compareDue(left, right);
          }
          const due = compareDue(left, right);
          return due !== 0 ? due : right.priorityAt() - left.priorityAt();
        });
    }
    return active.filter((item: TodoItem) => contains(local.inMyDay, item.id) ||
      (item.effectiveDueAt() !== null && startOfDay(item.effectiveDueAt() as number) <= today))
      .sort(compareDue);
  }

  static upcoming(database: AppDatabase): WidgetSession[] {
    const settings = database.loadSettings();
    if (settings.termStartDate.length === 0) {
      return [];
    }
    const schedule = database.loadSchedule();
    const now = new Date();
    const result: WidgetSession[] = [];
    const sessions = Timetable.sessionsForDate(schedule.items, schedule.periods, now,
      settings.termStartDate, settings.term);
    for (const session of sessions) {
      const start = WidgetData.sessionTime(session.date, session.startTime);
      const end = WidgetData.sessionTime(session.date, session.endTime);
      if (Number.isNaN(start) || Number.isNaN(end) || end <= now.getTime()) {
        continue;
      }
      const item = new WidgetSession();
      item.id = session.id;
      item.scheduleItemId = session.scheduleItemId;
      item.startTime = session.startTime;
      item.endTime = session.endTime;
      item.name = session.name;
      item.location = session.location;
      if (start <= now.getTime()) {
        item.status = '进行中';
      } else if (start - now.getTime() <= 3600000) {
        item.status = `${Math.max(1, Math.ceil((start - now.getTime()) / 60000))} 分钟后`;
      } else {
        item.status = '今日后续';
      }
      result.push(item);
    }
    return result;
  }

  private static sessionTime(date: string, value: string): number {
    const parts = value.split(':');
    const time = new Date(`${date}T00:00:00`);
    time.setHours(Number(parts[0]), Number(parts[1]), 0, 0);
    return time.getTime();
  }
}
