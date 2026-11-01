export class CalendarPlan {
  identifier: string = '';
  target: number = 0;
  title: string = '';
  content: string = '';
}

export class CalendarEventRecord {
  id: number = 0;
  identifier: string = '';
  startTime: number = 0;
  title: string = '';
  content: string = '';
}

export class CalendarSyncResult {
  success: boolean = false;
  unavailable: boolean = false;
  message: string = '';

  static ok(): CalendarSyncResult {
    const result = new CalendarSyncResult();
    result.success = true;
    return result;
  }

  static unavailableReason(message: string): CalendarSyncResult {
    const result = new CalendarSyncResult();
    result.unavailable = true;
    result.message = message;
    return result;
  }

  static failure(message: string): CalendarSyncResult {
    const result = new CalendarSyncResult();
    result.message = message;
    return result;
  }
}

export interface CalendarEventStore {
  calendarExists(): Promise<boolean>;
  ensureCalendar(): Promise<void>;
  listEvents(): Promise<CalendarEventRecord[]>;
  addEvent(plan: CalendarPlan): Promise<number>;
  updateEvent(id: number, plan: CalendarPlan): Promise<void>;
  deleteEvent(id: number): Promise<void>;
}

export interface CalendarFallback {
  sync(plans: CalendarPlan[]): Promise<CalendarSyncResult>;
  clear(): Promise<void>;
}

export class CalendarReminderService implements CalendarFallback {
  private store: CalendarEventStore;

  constructor(store: CalendarEventStore) {
    this.store = store;
  }

  async sync(plans: CalendarPlan[]): Promise<CalendarSyncResult> {
    if (plans.length === 0) {
      await this.clear();
      return CalendarSyncResult.ok();
    }
    try {
      await this.store.ensureCalendar();
    } catch (error) {
      return CalendarSyncResult.unavailableReason((error as Error).message);
    }
    let existing: CalendarEventRecord[] = [];
    try {
      existing = await this.store.listEvents();
    } catch (error) {
      return CalendarSyncResult.failure((error as Error).message);
    }
    const byIdentifier: Map<string, CalendarEventRecord[]> = new Map();
    for (const event of existing) {
      if (event.identifier.length === 0) {
        continue;
      }
      const bucket = byIdentifier.get(event.identifier);
      if (bucket === undefined) {
        byIdentifier.set(event.identifier, [event]);
      } else {
        bucket.push(event);
      }
    }
    const keep: string[] = [];
    for (const plan of plans) {
      keep.push(plan.identifier);
      const matches = byIdentifier.get(plan.identifier);
      try {
        if (matches === undefined || matches.length === 0) {
          await this.store.addEvent(plan);
        } else {
          await this.store.updateEvent(matches[0].id, plan);
          for (let index = 1; index < matches.length; index++) {
            try {
              await this.store.deleteEvent(matches[index].id);
            } catch (_) {
            }
          }
        }
      } catch (error) {
        return CalendarSyncResult.failure((error as Error).message);
      }
    }
    for (const event of existing) {
      const stale = event.identifier.length === 0 || keep.indexOf(event.identifier) < 0;
      if (!stale) {
        continue;
      }
      try {
        await this.store.deleteEvent(event.id);
      } catch (_) {
      }
    }
    return CalendarSyncResult.ok();
  }

  async clear(): Promise<void> {
    try {
      if (!(await this.store.calendarExists())) {
        return;
      }
      const existing = await this.store.listEvents();
      for (const event of existing) {
        try {
          await this.store.deleteEvent(event.id);
        } catch (_) {
        }
      }
    } catch (_) {
    }
  }
}
