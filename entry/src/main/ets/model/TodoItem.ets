export enum TodoKind {
  Homework = 0,
  Announcement = 1,
  Custom = 2
}

export enum TodoSource {
  Ykt = 0,
  Chaoxing = 1,
  Pigai = 2,
  Manual = 3
}

export enum TodoPriority {
  Low = 0,
  Normal = 1,
  High = 2,
  Urgent = 3
}

export enum TodoStatus {
  Unknown = 0,
  NotStarted = 1,
  InProgress = 2,
  Completed = 3
}

export class TodoItem {
  id: string = '';
  kind: TodoKind = TodoKind.Custom;
  title: string = '';
  courseName: string = '';
  subject: string = '';
  classroomId: number = 0;
  dueAt: number | null = null;
  deadlineAnchor: number | null = null;
  remainingAtSync: number | null = null;
  publishedAt: number | null = null;
  status: TodoStatus = TodoStatus.Unknown;
  platformStatusText: string = '';
  done: number | null = null;
  total: number | null = null;
  score: number | null = null;
  sourceUrl: string = '';
  noticeId: number | null = null;
  priority: TodoPriority = TodoPriority.Normal;
  tags: string[] = [];
  note: string = '';
  remindAt: number | null = null;

  static from(value: TodoItem): TodoItem {
    const item = new TodoItem();
    item.id = value.id;
    item.kind = value.kind;
    item.title = value.title;
    item.courseName = value.courseName ?? '';
    item.subject = value.subject ?? '';
    item.classroomId = value.classroomId ?? 0;
    item.dueAt = value.dueAt ?? null;
    item.deadlineAnchor = value.deadlineAnchor ?? null;
    item.remainingAtSync = value.remainingAtSync ?? null;
    item.publishedAt = value.publishedAt ?? null;
    item.status = value.status;
    item.platformStatusText = value.platformStatusText ?? '';
    item.done = value.done ?? null;
    item.total = value.total ?? null;
    item.score = value.score ?? null;
    item.sourceUrl = value.sourceUrl ?? '';
    item.noticeId = value.noticeId ?? null;
    item.priority = value.priority;
    item.tags = value.tags ?? [];
    item.note = value.note ?? '';
    item.remindAt = value.remindAt ?? null;
    return item;
  }

  effectiveDueAt(): number | null {
    if (this.dueAt !== null) {
      return this.dueAt;
    }
    if (this.deadlineAnchor !== null && this.remainingAtSync !== null) {
      return this.deadlineAnchor + this.remainingAtSync;
    }
    return null;
  }

  priorityAt(now: number = Date.now()): TodoPriority {
    if (this.kind === TodoKind.Custom) {
      return this.priority;
    }
    const due = this.effectiveDueAt();
    if (due === null) {
      return TodoPriority.Normal;
    }
    const remaining = due - now;
    if (remaining <= 3 * 86400000) {
      return TodoPriority.Urgent;
    }
    if (remaining <= 5 * 86400000) {
      return TodoPriority.High;
    }
    if (remaining <= 7 * 86400000) {
      return TodoPriority.Normal;
    }
    return TodoPriority.Low;
  }

  source(): TodoSource {
    if (this.kind === TodoKind.Custom) {
      return TodoSource.Manual;
    }
    if (this.id.startsWith('hw-cx-') || this.id.startsWith('ann-cx-')) {
      return TodoSource.Chaoxing;
    }
    if (this.id.startsWith('hw-pg-')) {
      return TodoSource.Pigai;
    }
    return TodoSource.Ykt;
  }

  sourceText(): string {
    switch (this.source()) {
      case TodoSource.Chaoxing:
        return '学习通';
      case TodoSource.Pigai:
        return '批改网';
      case TodoSource.Manual:
        return '自建待办';
      default:
        return '雨课堂';
    }
  }

  statusText(): string {
    const platform = this.platformStatusText.trim();
    if (platform.length > 0) {
      return platform;
    }
    switch (this.status) {
      case TodoStatus.NotStarted:
        return '未开始';
      case TodoStatus.InProgress:
        return '进行中';
      case TodoStatus.Completed:
        return '已完成';
      default:
        return '未知';
    }
  }

  progressText(): string {
    return this.done !== null && this.total !== null && this.total > 0 ? `${this.done}/${this.total}` : '';
  }

  isOverdue(now: number): boolean {
    const due = this.effectiveDueAt();
    return this.status !== TodoStatus.Completed && due !== null && due < now;
  }
}

export class ManualTodoDraft {
  title: string = '';
  dueAt: number | null = null;
  remindAt: number | null = null;
  priority: TodoPriority = TodoPriority.Normal;
  tags: string[] = [];
  note: string = '';
}

export function normalizeTags(tags: string[]): string[] {
  const result: string[] = [];
  for (const raw of tags) {
    const tag = raw.trim().substring(0, 20);
    if (tag.length === 0 || result.some((item: string) => item.toLowerCase() === tag.toLowerCase())) {
      continue;
    }
    result.push(tag);
    if (result.length >= 8) {
      break;
    }
  }
  return result;
}
