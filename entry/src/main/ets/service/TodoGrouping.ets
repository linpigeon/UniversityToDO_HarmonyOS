import { TodoItem, TodoKind, TodoPriority } from '../model/TodoItem';

export class TodoGrouping {
  static readonly SUPPORTED_NAV: string[] = ['myday', 'planned', 'homework'];
  static readonly OPTIONS: string[] = ['不分组', '按来源', '按课程', '按优先程度'];
  static readonly PRIORITY_LABELS: string[] = ['紧急', '高优先级', '普通优先级', '低优先级'];
  static readonly CUSTOM_LABEL: string = '自建待办';
  static readonly UNCLASSIFIED_LABEL: string = '未分类课程';

  static supports(nav: string): boolean {
    return TodoGrouping.SUPPORTED_NAV.indexOf(nav) >= 0;
  }

  static normalize(mode: number): number {
    return Number.isInteger(mode) && mode >= 1 && mode <= 3 ? mode : 0;
  }

  static label(item: TodoItem, mode: number): string {
    const active = TodoGrouping.normalize(mode);
    if (active === 1) {
      return item.sourceText();
    }
    if (active === 2) {
      if (item.kind === TodoKind.Custom) {
        return TodoGrouping.CUSTOM_LABEL;
      }
      const subject = (item.subject ?? '').trim();
      if (subject.length > 0) {
        return subject;
      }
      const course = (item.courseName ?? '').trim();
      return course.length > 0 ? course : TodoGrouping.UNCLASSIFIED_LABEL;
    }
    if (active === 3) {
      const priority = item.priorityAt();
      if (priority === TodoPriority.Urgent) {
        return TodoGrouping.PRIORITY_LABELS[0];
      }
      if (priority === TodoPriority.High) {
        return TodoGrouping.PRIORITY_LABELS[1];
      }
      if (priority === TodoPriority.Low) {
        return TodoGrouping.PRIORITY_LABELS[3];
      }
      return TodoGrouping.PRIORITY_LABELS[2];
    }
    return '';
  }

  static groupOrder(labels: string[], mode: number): string[] {
    if (TodoGrouping.normalize(mode) === 3) {
      return TodoGrouping.PRIORITY_LABELS.slice();
    }
    const order: string[] = [];
    for (const label of labels) {
      if (order.indexOf(label) < 0) {
        order.push(label);
      }
    }
    return order;
  }

  static regroup(items: TodoItem[], mode: number): TodoItem[] {
    const active = TodoGrouping.normalize(mode);
    if (active === 0 || items.length === 0) {
      return items;
    }
    const labels: string[] = items.map((item: TodoItem) => TodoGrouping.label(item, active));
    const order = TodoGrouping.groupOrder(labels, active);
    const result: TodoItem[] = [];
    for (const label of order) {
      for (let index = 0; index < items.length; index++) {
        if (labels[index] === label) {
          result.push(items[index]);
        }
      }
    }
    return result;
  }

  static count(items: TodoItem[], label: string, mode: number): number {
    const active = TodoGrouping.normalize(mode);
    if (active === 0 || label.length === 0) {
      return 0;
    }
    let total = 0;
    for (const item of items) {
      if (TodoGrouping.label(item, active) === label) {
        total++;
      }
    }
    return total;
  }
}
