export class WidgetNavigation {
  private static listener: ((target: string) => void) | null = null;
  private static target: string = '';

  static open(target: string): void {
    WidgetNavigation.target = target;
    if (WidgetNavigation.listener !== null) {
      WidgetNavigation.listener(target);
      WidgetNavigation.target = '';
    }
  }

  static register(listener: ((target: string) => void) | null): void {
    WidgetNavigation.listener = listener;
    if (listener !== null && WidgetNavigation.target.length > 0) {
      const target = WidgetNavigation.target;
      WidgetNavigation.target = '';
      listener(target);
    }
  }
}
