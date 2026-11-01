export class PushTokenStatus {
  static readonly IDLE: number = 0;
  static readonly REQUESTING: number = 1;
  static readonly READY: number = 2;
  static readonly ERROR: number = 3;
}

export function maskPushToken(token: string): string {
  if (token.length === 0) {
    return '';
  }
  const suffix = token.length <= 4 ? token : token.substring(token.length - 4);
  return `••••${suffix}`;
}

export function describePushError(code: number, message: string): string {
  if (code === 1000900010) {
    return '应用身份校验失败（1000900010），请检查 AGC 应用与签名证书是否一致';
  }
  if (code === 1000900012) {
    return 'Push 权益未开通（1000900012），请在 AGC 开通 Push Kit 并重新生成 Profile';
  }
  if (code === 1000900011) {
    return '网络不可用（1000900011），请检查网络后重试';
  }
  if (code === 1000900014) {
    return '当前设备不支持获取 Push Token（1000900014）';
  }
  if (code === 1000900008) {
    return '无法连接 Push 服务（1000900008），请稍后重试';
  }
  if (code === 1000900009) {
    return 'Push 服务内部错误（1000900009），请稍后重试';
  }
  if (code === 1000900001) {
    return 'Push 系统内部错误（1000900001），请稍后重试';
  }
  if (code === 1000900013) {
    return '当前地区不允许获取 Token（1000900013）';
  }
  if (typeof code === 'number' && code !== 0) {
    return `获取 Push Token 失败（${code}）：${message.length > 0 ? message : '未知错误'}`;
  }
  return message.length > 0 ? message : '获取 Push Token 失败';
}

export class PushTokenState {
  token: string = '';
  status: number = PushTokenStatus.IDLE;
  message: string = '';

  applyRequesting(): void {
    this.status = PushTokenStatus.REQUESTING;
    this.message = '';
  }

  applyToken(token: string): void {
    this.token = token;
    this.status = PushTokenStatus.READY;
    this.message = '';
  }

  applyError(message: string): void {
    this.status = PushTokenStatus.ERROR;
    this.message = message;
  }

  ready(): boolean {
    return this.status === PushTokenStatus.READY && this.token.length > 0;
  }

  masked(): string {
    return maskPushToken(this.token);
  }

  copy(): PushTokenState {
    const state = new PushTokenState();
    state.token = this.token;
    state.status = this.status;
    state.message = this.message;
    return state;
  }
}
