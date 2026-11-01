import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppSettings } from '../model/AppSettings';
import { ScheduleFile } from '../model/Schedule';
import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { Timetable } from './Timetable';
import { CalendarFallback, CalendarPlan, CalendarSyncResult } from './CalendarReminderService';

function notificationId(id: string): number {
  let hash = 17;
  for (let index = 0; index < id.length; index++) {
    hash = ((hash * 31) + id.charCodeAt(index)) & 0x3FFFFFFF;
  }
  return Math.max(1, hash);
}

class ReminderEntry {
  target: number;
  title: string;
  content: string;
  id: string;

  constructor(target: number, title: string, content: string, id: string) {
    this.target = target;
    this.title = title;
    this.content = content;
    this.id = id;
  }
}

export class ReminderService {
  static readonly MAX_REMINDERS: number = 30;
  calendarFallbackUsed: boolean = false;

  async reschedule(todos: TodoItem[], schedule: ScheduleFile, settings: AppSettings,
    locallyDone: string[], newHomework: TodoItem[] = [],
    calendarService: CalendarFallback | null = null): Promise<string> {
    this.calendarFallbackUsed = false;
    const now = Date.now();
    const entries: ReminderEntry[] = [];
    for (const item of todos) {
      if (item.kind === TodoKind.Announcement || item.status === TodoStatus.Completed ||
        locallyDone.indexOf(item.id) >= 0) {
        continue;
      }
      const due = item.effectiveDueAt();
      const target = settings.notifyDueSoon
        ? item.remindAt ?? (due !== null ? due - settings.normalizedDueSoonMinutes() * 60000 : null)
        : item.remindAt;
      if (target !== null && target > now) {
        entries.push(new ReminderEntry(target, item.title,
          due !== null ? `截止：${new Date(due).toLocaleString()}` : '个人待办提醒', item.id));
      }
    }
    if (settings.notifyOnNewHomework && newHomework.length > 0) {
      const titles = newHomework.slice(0, 3).map((item: TodoItem) => item.title).join('、');
      entries.push(new ReminderEntry(now + 60000, `发现 ${newHomework.length} 项新作业`, titles,
        `new-homework-${newHomework.map((item: TodoItem) => item.id).join('-')}`));
    }
    if (settings.normalizedClassReminderMinutes() > 0 && settings.termStartDate.length > 0) {
      for (let offset = 0; offset < 7; offset++) {
        const date = new Date();
        date.setDate(date.getDate() + offset);
        const sessions = Timetable.sessionsForDate(schedule.items, schedule.periods, date,
          settings.termStartDate, settings.term);
        for (const session of sessions) {
          const time = session.startTime.split(':');
          const targetDate = new Date(date.getFullYear(), date.getMonth(), date.getDate(),
            Number(time[0]), Number(time[1]), 0, 0);
          const target = targetDate.getTime() - settings.normalizedClassReminderMinutes() * 60000;
          if (target > now) {
            entries.push(new ReminderEntry(target, session.name,
              `${session.startTime} 上课${session.location ? ` · ${session.location}` : ''}`, session.id));
          }
        }
      }
    }
    if (settings.notifyOverdue) {
      const overdue = todos.filter((item: TodoItem) => item.kind !== TodoKind.Announcement &&
        item.status !== TodoStatus.Completed && locallyDone.indexOf(item.id) < 0 && item.isOverdue(now));
      const digest = this.nextDigest(settings.overdueDigestTime, now);
      if (overdue.length > 0 && digest !== null) {
        entries.push(new ReminderEntry(digest, '逾期事项提醒', `有 ${overdue.length} 项事项已逾期`, 'overdue-digest'));
      }
    }
    entries.sort((left: ReminderEntry, right: ReminderEntry) => left.target - right.target);
    if (entries.length === 0) {
      try {
        await reminderAgentManager.cancelAllReminders();
      } catch (error) {
        return `提醒安排失败：${this.describeError(error, '无法清理旧提醒')}`;
      }
      if (calendarService !== null) {
        await calendarService.clear();
      }
      return '';
    }
    const permissionError = await this.checkNotificationPermission();
    if (permissionError.length > 0) {
      return `系统提醒未启用：${permissionError}`;
    }
    try {
      await reminderAgentManager.cancelAllReminders();
    } catch (error) {
      return `提醒安排失败：${this.describeError(error, '无法清理旧提醒')}`;
    }
    let scheduled = 0;
    for (const entry of entries) {
      if (scheduled >= ReminderService.MAX_REMINDERS) {
        break;
      }
      try {
        await this.publish(entry.target, entry.title, entry.content, entry.id);
        scheduled++;
      } catch (error) {
        const code = (error as BusinessError).code;
        if (code === 1700002) {
          return this.useCalendarFallback(entries, calendarService);
        }
        const reason = this.describeError(error, '提醒发布失败');
        if (code === 1700001 || code === 201) {
          return `系统提醒未启用：${reason}`;
        }
        return `提醒安排失败：${reason}，已成功安排 ${scheduled} 条提醒`;
      }
    }
    if (calendarService !== null) {
      await calendarService.clear();
    }
    return '';
  }

  private async useCalendarFallback(entries: ReminderEntry[], calendarService: CalendarFallback | null): Promise<string> {
    if (calendarService === null) {
      return '系统提醒未启用：设备未开放后台代理提醒（1700002），请在设置 → 提醒中开启日历提醒';
    }
    try {
      await reminderAgentManager.cancelAllReminders();
    } catch (_) {
    }
    const plans: CalendarPlan[] = [];
    for (const entry of entries) {
      if (plans.length >= ReminderService.MAX_REMINDERS) {
        break;
      }
      const plan = new CalendarPlan();
      plan.identifier = `university_todos:${entry.id}`;
      plan.target = entry.target;
      plan.title = entry.title;
      plan.content = entry.content;
      plans.push(plan);
    }
    let result: CalendarSyncResult;
    try {
      result = await calendarService.sync(plans);
    } catch (error) {
      result = CalendarSyncResult.failure((error as Error).message);
    }
    if (result.success) {
      this.calendarFallbackUsed = true;
      return '';
    }
    if (result.unavailable) {
      return `系统提醒未启用：设备未开放后台代理提醒（1700002），${result.message}`;
    }
    return `提醒安排失败：设备未开放后台代理提醒（1700002），${result.message}`;
  }

  private async checkNotificationPermission(): Promise<string> {
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      return enabled ? '' : '系统通知未开启（1700001），请在设置 → 提醒中开启通知授权';
    } catch (error) {
      return `无法查询系统通知状态：${this.describeError(error, '请稍后重试')}`;
    }
  }

  private describeError(error: Object, fallback: string): string {
    const code = (error as BusinessError).code;
    const message = (error as BusinessError).message ?? '';
    if (code === 1700001) {
      return '系统通知未开启（1700001），请在设置 → 提醒中开启通知授权';
    }
    if (code === 201) {
      return '缺少通知权限（201），请检查应用的通知权限设置';
    }
    if (code === 1700002) {
      return '设备未开放后台代理提醒（1700002）';
    }
    if (typeof code === 'number') {
      return `${fallback}（${code}）：${message.length > 0 ? message : '未知错误'}`;
    }
    return message.length > 0 ? message : fallback;
  }

  private nextDigest(value: string, now: number): number | null {
    if (!Timetable.isValidTime(value)) {
      return null;
    }
    const parts = value.split(':');
    const target = new Date();
    target.setHours(Number(parts[0]), Number(parts[1]), 0, 0);
    if (target.getTime() <= now) {
      target.setDate(target.getDate() + 1);
    }
    return target.getTime();
  }

  private async publish(timestamp: number, title: string, content: string, id: string): Promise<void> {
    const date = new Date(timestamp);
    const request: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: date.getFullYear(),
        month: date.getMonth() + 1,
        day: date.getDate(),
        hour: date.getHours(),
        minute: date.getMinutes(),
        second: 0
      },
      title: title,
      content: content,
      expiredContent: '该提醒已到期',
      notificationId: notificationId(id),
      wantAgent: {
        pkgName: 'com.CompanyName.UniversityTodos',
        abilityName: 'EntryAbility'
      },
      ringDuration: 0,
      tapDismissed: true
    };
    await reminderAgentManager.publishReminder(request);
  }
}
