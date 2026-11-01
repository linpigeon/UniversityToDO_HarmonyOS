import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { calendarManager } from '@kit.CalendarKit';
import { CalendarEventRecord, CalendarEventStore, CalendarPlan } from './CalendarReminderService';

const CALENDAR_ACCOUNT_NAME: string = 'university_todos';
const CALENDAR_DISPLAY_NAME: string = '大学事项';
const EVENT_DURATION_MS: number = 60000;

export class LocalCalendarStore implements CalendarEventStore {
  private manager: calendarManager.CalendarManager;
  private calendar: calendarManager.Calendar | null = null;

  constructor(context: common.Context) {
    this.manager = calendarManager.getCalendarManager(context);
  }

  private account(): calendarManager.CalendarAccount {
    const account: calendarManager.CalendarAccount = {
      name: CALENDAR_ACCOUNT_NAME,
      type: calendarManager.CalendarType.LOCAL,
      displayName: CALENDAR_DISPLAY_NAME
    };
    return account;
  }

  private describe(error: Object): string {
    const code = (error as BusinessError).code;
    const message = (error as BusinessError).message ?? '';
    if (code === 201) {
      return '未授予日历权限，请点击“开启日历提醒”';
    }
    if (code === 801) {
      return '设备不支持应用日历提醒';
    }
    if (typeof code === 'number') {
      return `日历操作失败（${code}）：${message.length > 0 ? message : '未知错误'}`;
    }
    return message.length > 0 ? message : '日历操作失败';
  }

  async calendarExists(): Promise<boolean> {
    try {
      this.calendar = await this.manager.getCalendar(this.account());
      return true;
    } catch (_) {
      this.calendar = null;
      return false;
    }
  }

  async ensureCalendar(): Promise<void> {
    if (this.calendar !== null) {
      return;
    }
    let calendar: calendarManager.Calendar | null = null;
    try {
      calendar = await this.manager.getCalendar(this.account());
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code !== 23900003) {
        throw new Error(this.describe(error));
      }
    }
    if (calendar === null) {
      try {
        calendar = await this.manager.createCalendar(this.account());
      } catch (createError) {
        throw new Error(this.describe(createError));
      }
    }
    await calendar.setConfig({ enableReminder: true });
    this.calendar = calendar;
  }

  async listEvents(): Promise<CalendarEventRecord[]> {
    if (this.calendar === null) {
      throw new Error('日历尚未初始化');
    }
    const events = await this.calendar.getEvents();
    return events.map((event: calendarManager.Event): CalendarEventRecord => {
      const record = new CalendarEventRecord();
      record.id = event.id ?? 0;
      record.identifier = event.identifier ?? '';
      record.startTime = event.startTime;
      record.title = event.title ?? '';
      record.content = event.description ?? '';
      return record;
    });
  }

  async addEvent(plan: CalendarPlan): Promise<number> {
    if (this.calendar === null) {
      throw new Error('日历尚未初始化');
    }
    return this.calendar.addEvent(this.toEvent(plan));
  }

  async updateEvent(id: number, plan: CalendarPlan): Promise<void> {
    if (this.calendar === null) {
      throw new Error('日历尚未初始化');
    }
    const event = this.toEvent(plan);
    event.id = id;
    await this.calendar.updateEvent(event);
  }

  async deleteEvent(id: number): Promise<void> {
    if (this.calendar === null) {
      throw new Error('日历尚未初始化');
    }
    await this.calendar.deleteEvent(id);
  }

  private toEvent(plan: CalendarPlan): calendarManager.Event {
    const event: calendarManager.Event = {
      type: calendarManager.EventType.NORMAL,
      title: plan.title,
      description: plan.content,
      startTime: plan.target,
      endTime: plan.target + EVENT_DURATION_MS,
      reminderTime: [0],
      identifier: plan.identifier
    };
    return event;
  }
}
