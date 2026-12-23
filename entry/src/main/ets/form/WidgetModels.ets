export class WidgetTodo {
  id: string = '';
  title: string = '';
  detail: string = '';
  source: string = '';
  course: string = '';
  overdue: boolean = false;
  urgent: boolean = false;
  starred: boolean = false;
  unread: boolean = false;
  accent: string = '';
}

export class WidgetSession {
  id: string = '';
  scheduleItemId: string = '';
  startTime: string = '';
  endTime: string = '';
  name: string = '';
  location: string = '';
  teacher: string = '';
  status: string = '';
  ongoing: boolean = false;
  soon: boolean = false;
  accent: string = '';
}
