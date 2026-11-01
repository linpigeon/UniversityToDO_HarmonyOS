import { UIAbility } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { pushService } from '@kit.PushKit';
import { describePushError, PushTokenState } from './PushTokenState';

export type PushStateListener = (state: PushTokenState) => void;

class PushTokenHubClass {
  private ability: UIAbility | null = null;
  private callback: ((token: string) => void) | null = null;
  private registered: boolean = false;
  private requesting: boolean = false;
  private state: PushTokenState = new PushTokenState();
  private listeners: PushStateListener[] = [];

  start(ability: UIAbility): void {
    if (this.registered && this.ability === ability) {
      this.requestToken();
      return;
    }
    if (this.registered) {
      this.unregister();
    }
    this.ability = ability;
    this.callback = (token: string) => {
      if (token.length > 0) {
        this.state.applyToken(token);
        this.notify();
      }
    };
    try {
      pushService.on('tokenUpdate', ability, this.callback);
      this.registered = true;
    } catch (_) {
      this.registered = false;
    }
    this.requestToken();
  }

  stop(): void {
    this.unregister();
    this.ability = null;
    this.listeners = [];
  }

  attach(listener: PushStateListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
    listener(this.snapshot());
  }

  detach(listener: PushStateListener): void {
    this.listeners = this.listeners.filter((value: PushStateListener) => value !== listener);
  }

  snapshot(): PushTokenState {
    return this.state.copy();
  }

  async requestToken(): Promise<void> {
    if (this.requesting) {
      return;
    }
    this.requesting = true;
    this.state.applyRequesting();
    this.notify();
    await new Promise<void>((resolve: () => void) => {
      let finished = false;
      let timer: number = -1;
      const finish = (): void => {
        if (finished) {
          return;
        }
        finished = true;
        if (timer >= 0) {
          clearTimeout(timer);
        }
        this.requesting = false;
        this.notify();
        resolve();
      };
      timer = setTimeout(() => {
        if (finished) {
          return;
        }
        this.state.applyError('获取 Push Token 超时，请稍后重试');
        finish();
      }, 8000);
      try {
        pushService.getToken((error: BusinessError, token: string) => {
          if (finished) {
            return;
          }
          if (error) {
            const code = (error as BusinessError).code;
            const message = (error as BusinessError).message ?? '';
            this.state.applyError(describePushError(typeof code === 'number' ? code : 0, message));
          } else if (token.length > 0) {
            this.state.applyToken(token);
          } else {
            this.state.applyError('获取 Push Token 失败：返回为空');
          }
          finish();
        });
      } catch (error) {
        const code = (error as BusinessError).code;
        const message = (error as BusinessError).message ?? '';
        this.state.applyError(describePushError(typeof code === 'number' ? code : 0, message));
        finish();
      }
    });
  }

  private unregister(): void {
    if (this.registered && this.callback !== null) {
      try {
        pushService.off('tokenUpdate', this.callback);
      } catch (_) {
      }
    }
    this.registered = false;
    this.callback = null;
  }

  private notify(): void {
    for (const listener of this.listeners) {
      try {
        listener(this.snapshot());
      } catch (_) {
      }
    }
  }
}

export const pushTokenHub: PushTokenHubClass = new PushTokenHubClass();
