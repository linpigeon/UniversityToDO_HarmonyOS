export class WidgetNavigation {
  private static listener: ((target: string) => void) | null = null;
  private static target: string = 'myday';

  static open(target: string): void {
    WidgetNavigation.target = target;
    if (WidgetNavigation.listener !== null) {
      WidgetNavigation.listener(target);
    }
  }

  static register(listener: ((target: string) => void) | null): void {
    WidgetNavigation.listener = listener;
    if (listener !== null) {
      listener(WidgetNavigation.target);
    }
  }
}
