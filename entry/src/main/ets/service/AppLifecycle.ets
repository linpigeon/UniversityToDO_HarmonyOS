let foregroundListener: (() => void) | null = null;

export function registerForegroundListener(listener: (() => void) | null): void {
  foregroundListener = listener;
}

export function notifyForeground(): void {
  if (foregroundListener !== null) {
    foregroundListener();
  }
}
