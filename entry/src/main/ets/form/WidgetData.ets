import { common } from '@kit.AbilityKit';
import { AppDatabase } from '../data/AppDatabase';
import { contains } from '../model/AppSettings';
import { ClassSession } from '../model/Schedule';
import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { dateKey, formatDateTime, startOfDay } from '../common/DateUtils';
import { Timetable } from '../service/Timetable';

export class WidgetTodo {
  id: string = '';
  title: string = '';
  detail: string = '';
}

export class WidgetSession {
  session: ClassSession = new ClassSession();
  status: string = '';
}

export class WidgetData {
  static open(context: common.Context): AppDatabase {
    const database = new AppDatabase();
    database.initializeSync(context);
    return database;
  }

  static todoRows(database: AppDatabase, tab: string): WidgetTodo[] {
    return WidgetData.todos(database, tab).map((item: TodoItem): WidgetTodo => {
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
      item.status !== TodoStatus.Completed && !(item.kind === TodoKind.Custom && contains(local.done, item.id)));
    if (tab === 'planned') {
      return active.filter((item: TodoItem) => item.effectiveDueAt() !== null)
        .sort((left: TodoItem, right: TodoItem) => {
          if (settings.listSortModeIndex === 1) {
            const priority = right.priority - left.priority;
            return priority !== 0 ? priority : compareDue(left, right);
          }
          const due = compareDue(left, right);
          return due !== 0 ? due : right.priority - left.priority;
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
    for (let offset = 0; offset < 3 && result.length < 2; offset++) {
      const date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
      const sessions = Timetable.sessionsForDate(schedule.items, schedule.periods, date,
        settings.termStartDate, settings.term);
      for (const session of sessions) {
        const start = WidgetData.sessionTime(session.date, session.startTime);
        const end = WidgetData.sessionTime(session.date, session.endTime);
        if (end <= now.getTime()) {
          continue;
        }
        const item = new WidgetSession();
        item.session = session;
        if (start <= now.getTime()) {
          item.status = '进行中';
        } else if (start - now.getTime() <= 3600000) {
          item.status = `${Math.max(1, Math.ceil((start - now.getTime()) / 60000))} 分钟后`;
        } else if (session.date === dateKey(now)) {
          item.status = '今日后续';
        } else {
          item.status = '后续课程';
        }
        result.push(item);
        if (result.length >= 2) {
          break;
        }
      }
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
