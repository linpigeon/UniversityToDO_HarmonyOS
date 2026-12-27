import { common } from '@kit.AbilityKit';
import { AppDatabase } from '../data/AppDatabase';
import { contains, setMarker } from '../model/AppSettings';
import { TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { computeWeekNumber, formatDateTime, startOfDay } from '../common/DateUtils';
import { Timetable } from '../service/Timetable';
import { coursePaletteFor } from '../service/CourseColor';
import { WidgetSession, WidgetTodo } from './WidgetModels';

export class WidgetTodoSummary {
  rows: WidgetTodo[] = [];
  totalCount: number = 0;
  overdueCount: number = 0;
}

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

  static async toggleTodoDone(database: AppDatabase, todoId: string, tab: string = 'myday'): Promise<boolean> {
    const id = todoId.trim();
    if (id.length === 0) {
      return false;
    }
    const items = database.loadCache().items.concat(database.loadManualTodos());
    const target = items.find((item: TodoItem): boolean => item.id === id);
    const local = database.loadLocalState();
    const isAnnouncement = tab === 'announcement' ||
      (target !== undefined && target.kind === TodoKind.Announcement);
    if (isAnnouncement) {
      const nextRead = !contains(local.readAnnouncements, id);
      local.readAnnouncements = setMarker(local.readAnnouncements, id, nextRead);
    } else {
      if (target !== undefined && target.status === TodoStatus.Completed) {
        return false;
      }
      const nextDone = !contains(local.done, id);
      local.done = setMarker(local.done, id, nextDone);
    }
    await database.saveLocalState(local);
    return true;
  }

  static dateLabel(now: Date = new Date()): string {
    const weekdays: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return `${now.getMonth() + 1}月${now.getDate()}日 ${weekdays[now.getDay()]}`;
  }

  static weekLabel(database: AppDatabase, now: Date = new Date()): string {
    const termStartDate = database.loadSettings().termStartDate;
    if (termStartDate.length === 0) {
      return '';
    }
    const week = computeWeekNumber(now, termStartDate);
    return week !== null && week > 0 ? `第${week}周` : '';
  }

  static sourceLabel(item: TodoItem): string {
    if (item.kind === TodoKind.Custom) {
      return '自建';
    }
    switch (item.source()) {
      case TodoSource.Ykt:
        return '雨课堂';
      case TodoSource.Chaoxing:
        return '学习通';
      case TodoSource.Pigai:
        return '批改网';
      case TodoSource.Manual:
        return '自建';
      default:
        return '事项';
    }
  }

  static todoAccent(item: TodoItem, overdue: boolean, dark: boolean): string {
    if (overdue) {
      return dark ? '#FF8A94' : '#C42B1C';
    }
    if (item.kind === TodoKind.Announcement) {
      return dark ? '#52E3C7' : '#085E4C';
    }
    if (item.priority === TodoPriority.Urgent || item.priority === TodoPriority.High) {
      return dark ? '#F5B041' : '#B8620A';
    }
    const source = item.source();
    if (source === TodoSource.Chaoxing) {
      return dark ? '#C79EFF' : '#6D28D9';
    }
    if (source === TodoSource.Pigai) {
      return dark ? '#52E3C7' : '#085E4C';
    }
    return dark ? '#75ACFF' : '#1B58C4';
  }

  static todoSummary(database: AppDatabase, tab: string, dark: boolean = false): WidgetTodoSummary {
    const matched = WidgetData.todos(database, tab);
    const local = database.loadLocalState();
    const now = Date.now();
    const summary = new WidgetTodoSummary();
    summary.totalCount = matched.length;
    if (tab !== 'announcement') {
      let overdueCount = 0;
      for (const item of matched) {
        const due = item.effectiveDueAt();
        if (due !== null && due < now) {
          overdueCount++;
        }
      }
      summary.overdueCount = overdueCount;
    }
    summary.rows = matched.slice(0, 6).map((item: TodoItem): WidgetTodo => {
      const row = new WidgetTodo();
      const due = item.effectiveDueAt();
      const overdue = tab !== 'announcement' && due !== null && due < now;
      const course = item.courseName.trim();
      row.id = item.id;
      row.title = item.title;
      row.source = WidgetData.sourceLabel(item);
      row.course = course;
      row.overdue = overdue;
      row.urgent = item.priority === TodoPriority.High || item.priority === TodoPriority.Urgent;
      row.starred = contains(local.starred, item.id);
      row.unread = tab === 'announcement' && !contains(local.readAnnouncements, item.id);
      row.accent = WidgetData.todoAccent(item, overdue, dark);
      if (tab === 'announcement') {
        row.detail = course.length > 0 ? course : '课程公告';
      } else if (due !== null) {
        row.detail = overdue ? `已逾期 · ${formatDateTime(due)}` : formatDateTime(due);
      } else {
        row.detail = course.length > 0 ? course : '无截止时间';
      }
      return row;
    });
    return summary;
  }

  static todoRows(database: AppDatabase, tab: string, dark: boolean = false): WidgetTodo[] {
    return WidgetData.todoSummary(database, tab, dark).rows;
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
      item.status !== TodoStatus.Completed && !contains(local.done, item.id));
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

  static upcoming(database: AppDatabase, dark: boolean = false): WidgetSession[] {
    const settings = database.loadSettings();
    if (settings.termStartDate.length === 0) {
      return [];
    }
    const schedule = database.loadSchedule();
    const now = new Date();
    const nowMs = now.getTime();
    const result: WidgetSession[] = [];
    const sessions = Timetable.sessionsForDate(schedule.items, schedule.periods, now,
      settings.termStartDate, settings.term);
    for (const session of sessions) {
      const start = WidgetData.sessionTime(session.date, session.startTime);
      const end = WidgetData.sessionTime(session.date, session.endTime);
      if (Number.isNaN(start) || Number.isNaN(end) || end <= nowMs) {
        continue;
      }
      const item = new WidgetSession();
      item.id = session.id;
      item.scheduleItemId = session.scheduleItemId;
      item.startTime = session.startTime;
      item.endTime = session.endTime;
      item.name = session.name;
      item.location = session.location;
      item.teacher = session.teacher ?? '';
      item.ongoing = start <= nowMs;
      item.soon = !item.ongoing && start - nowMs <= 3600000;
      item.accent = coursePaletteFor(session.name, dark).accent;
      if (item.ongoing) {
        item.status = '进行中';
      } else if (item.soon) {
        item.status = `${Math.max(1, Math.ceil((start - nowMs) / 60000))} 分钟后`;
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
