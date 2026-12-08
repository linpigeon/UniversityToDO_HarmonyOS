import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { wearEngine } from '@kit.WearEngine';

export const WATCH_MAX_MESSAGE_BYTES: number = 960;
const MAX_SNAPSHOT_BYTES: number = 4096;

class WatchChunkPacket {
  v: number = 1;
  type: string = 'chunk';
  id: string = '';
  i: number = 0;
  n: number = 1;
  d: string = '';
}

function utf8ByteLength(text: string): number {
  let bytes = 0;
  for (let index = 0; index < text.length; index++) {
    const code = text.charCodeAt(index);
    if (code < 0x80) {
      bytes += 1;
    } else if (code < 0x800) {
      bytes += 2;
    } else if (code >= 0xd800 && code <= 0xdbff && index + 1 < text.length) {
      const next = text.charCodeAt(index + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        bytes += 4;
        index++;
        continue;
      }
      bytes += 3;
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

function jsonEscapedUtf8Length(unit: string): number {
  return utf8ByteLength(JSON.stringify(unit)) - 2;
}

export function encodeWatchPackets(encodedSnapshot: string, maxBytes: number = WATCH_MAX_MESSAGE_BYTES,
  packetId: string = ''): string[] {
  const limit = Math.max(128, Math.floor(maxBytes));
  if (utf8ByteLength(encodedSnapshot) <= limit) {
    return [encodedSnapshot];
  }
  const id = packetId.trim().length > 0
    ? packetId.trim()
    : `${Date.now().toString(36)}${Math.floor(Math.random() * 1000)}`;
  const sample = new WatchChunkPacket();
  sample.id = id;
  sample.i = 99;
  sample.n = 99;
  sample.d = '';
  const overhead = utf8ByteLength(JSON.stringify(sample));
  const payloadBudget = limit - overhead;
  if (payloadBudget < 8) {
    throw new Error('手表分片大小限制过小');
  }
  const parts: string[] = [];
  let cursor = 0;
  while (cursor < encodedSnapshot.length) {
    let end = cursor;
    let used = 0;
    while (end < encodedSnapshot.length) {
      let step = 1;
      const code = encodedSnapshot.charCodeAt(end);
      if (code >= 0xd800 && code <= 0xdbff && end + 1 < encodedSnapshot.length) {
        const next = encodedSnapshot.charCodeAt(end + 1);
        if (next >= 0xdc00 && next <= 0xdfff) {
          step = 2;
        }
      }
      const unit = encodedSnapshot.substring(end, end + step);
      const unitBytes = jsonEscapedUtf8Length(unit);
      if (used + unitBytes > payloadBudget) {
        if (end === cursor) {
          end += step;
        }
        break;
      }
      used += unitBytes;
      end += step;
    }
    parts.push(encodedSnapshot.substring(cursor, end));
    cursor = end;
  }
  const packets: string[] = [];
  for (let index = 0; index < parts.length; index++) {
    const packet = new WatchChunkPacket();
    packet.id = id;
    packet.i = index;
    packet.n = parts.length;
    packet.d = parts[index];
    packets.push(JSON.stringify(packet));
  }
  return packets;
}

export class WatchClassPayload {
  id: string = '';
  name: string = '';
  location: string = '';
  start: string = '';
  end: string = '';
}

export class WatchTodoPayload {
  id: string = '';
  title: string = '';
  course: string = '';
  due: number | null = null;
}

export class WatchSnapshot {
  v: number = 1;
  type: string = 'snapshot';
  at: number = 0;
  classes: WatchClassPayload[] = [];
  todos: WatchTodoPayload[] = [];
  totalTodos?: number;
  truncated?: boolean;
}

class EncodedWatchClass {
  name: string = '';
  location: string = '';
  start: string = '';
  end: string = '';
}

class EncodedWatchSnapshot {
  v: number = 1;
  type: string = 'snapshot';
  at: number = 0;
  classes: EncodedWatchClass[] = [];
  todos: WatchTodoPayload[] = [];
  totalTodos: number = 0;
  truncated: boolean = false;
}

export interface WatchBridge {
  createSnapshot(): WatchSnapshot;
  setDone(id: string): Promise<void>;
  setStatus(message: string): void;
}

class WatchRequest {
  v: number = 0;
  type: string = '';
  id: string = '';
}

export function watchText(value: string, maximum: number): string {
  const normalized = value.trim().replace(/\s+/g, ' ');
  return normalized.length > maximum ? `${normalized.substring(0, maximum - 1)}…` : normalized;
}

export class WatchSyncService {
  private p2pClient: wearEngine.P2pClient | null = null;
  private deviceId: string = '';
  private appParam: wearEngine.P2pAppParam | null = null;
  private bridge: WatchBridge | null = null;
  private incomingChain: Promise<void> = Promise.resolve();
  private receiver = (message: wearEngine.P2pMessage): void => {
    const text = util.TextDecoder.create().decodeToString(message.content);
    this.incomingChain = this.incomingChain.then(() => this.handleIncoming(text)).catch((error: Object) => {
      if (this.bridge) {
        this.bridge.setStatus(`手表消息处理失败：${this.errorMessage(error)}`);
      }
    });
  };

  async synchronize(context: common.UIAbilityContext, bundleName: string, fingerprint: string,
    bridge: WatchBridge): Promise<string> {
    const remoteBundle = bundleName.trim();
    const remoteFingerprint = fingerprint.trim().toUpperCase();
    if (remoteBundle.length === 0) {
      throw new Error('请填写手表端包名');
    }
    if (!/^[0-9A-F]{64}$/.test(remoteFingerprint)) {
      throw new Error('请填写手表端签名证书的 64 位 SHA256 指纹（不带冒号）');
    }
    this.bridge = bridge;
    let stage = '获取已连接设备';
    try {
      const deviceClient = wearEngine.getDeviceClient(context);
      const devices = await deviceClient.getConnectedDevices();
      stage = '检查手表通信能力';
      const device = await this.findWatch(devices);
      if (!device) {
        throw new Error('未发现支持应用通信的手表，请确认 GT6 已在运动健康中连接');
      }
      const client = wearEngine.getP2pClient(context);
      const appParam: wearEngine.P2pAppParam = {
        remoteApp: {
          bundleName: remoteBundle,
          fingerprint: remoteFingerprint
        }
      };
      stage = '检查手表端安装状态';
      const installed = await client.isRemoteAppInstalled(device.randomId, remoteBundle);
      if (!installed) {
        throw new Error('GT6 尚未安装 UniversityToDo 手表端，请先通过 DevEco 安装 watch 模块');
      }
      stage = '拉起手表端应用';
      await client.startRemoteApp(device.randomId, remoteBundle);
      stage = '注册手机消息接收器';
      await this.prepareReceiver(client, device.randomId, appParam);
      this.p2pClient = client;
      this.deviceId = device.randomId;
      this.appParam = appParam;
      this.bridge = bridge;
      const snapshot = bridge.createSnapshot();
      stage = '发送课程与待办';
      await this.sendSnapshot(snapshot);
      return `已同步到 ${device.name ?? 'GT6'}：${snapshot.todos.length} 项待办，${snapshot.classes.length} 节课程`;
    } catch (error) {
      const code = (error as BusinessError).code;
      const suffix = typeof code === 'number' ? `（错误码 ${code}）` : '';
      throw new Error(`${stage}：${this.errorMessage(error)}${suffix}`);
    }
  }

  async trySilentRegister(context: common.UIAbilityContext, bundleName: string, fingerprint: string,
    bridge: WatchBridge): Promise<void> {
    const remoteBundle = bundleName.trim();
    const remoteFingerprint = fingerprint.trim().toUpperCase();
    if (remoteBundle.length === 0 || !/^[0-9A-F]{64}$/.test(remoteFingerprint)) {
      return;
    }
    try {
      const deviceClient = wearEngine.getDeviceClient(context);
      const devices = await deviceClient.getConnectedDevices();
      const device = await this.findWatch(devices);
      if (!device) {
        return;
      }
      const client = wearEngine.getP2pClient(context);
      const installed = await client.isRemoteAppInstalled(device.randomId, remoteBundle);
      if (!installed) {
        return;
      }
      const appParam: wearEngine.P2pAppParam = {
        remoteApp: {
          bundleName: remoteBundle,
          fingerprint: remoteFingerprint
        }
      };
      await this.prepareReceiver(client, device.randomId, appParam);
      this.p2pClient = client;
      this.deviceId = device.randomId;
      this.appParam = appParam;
      this.bridge = bridge;
    } catch (_) {
    }
  }

  async shutdown(): Promise<void> {
    if (this.p2pClient && this.deviceId.length > 0 && this.appParam) {
      try {
        await this.p2pClient.unregisterMessageReceiver(this.deviceId, this.appParam, this.receiver);
      } catch (_) {
      }
    }
    this.p2pClient = null;
    this.deviceId = '';
    this.appParam = null;
    this.bridge = null;
  }

  private async findWatch(devices: wearEngine.Device[]): Promise<wearEngine.Device | null> {
    for (const device of devices) {
      try {
        const p2p = await device.isWearEngineCapabilitySupported(wearEngine.WearEngineCapability.P2P_COMMUNICATION);
        const installation = await device.isDeviceCapabilitySupported(wearEngine.DeviceCapability.APP_INSTALLATION);
        if (p2p && installation && (device.category === undefined || device.category === wearEngine.DeviceCategory.WATCH)) {
          return device;
        }
      } catch (_) {
      }
    }
    return null;
  }

  private async prepareReceiver(client: wearEngine.P2pClient, deviceId: string,
    appParam: wearEngine.P2pAppParam): Promise<void> {
    if (this.p2pClient && this.deviceId.length > 0 && this.appParam &&
      (this.p2pClient !== client || this.deviceId !== deviceId ||
        this.appParam.remoteApp.bundleName !== appParam.remoteApp.bundleName ||
        this.appParam.remoteApp.fingerprint !== appParam.remoteApp.fingerprint)) {
      try {
        await this.p2pClient.unregisterMessageReceiver(this.deviceId, this.appParam, this.receiver);
      } catch (_) {
      }
      this.deviceId = '';
    }
    if (this.deviceId !== deviceId || !this.appParam) {
      await client.registerMessageReceiver(deviceId, appParam, this.receiver);
    }
  }

  private async handleIncoming(text: string): Promise<void> {
    const parsed: Object | null = JSON.parse(text) as Object | null;
    if (parsed === null || typeof parsed !== 'object') {
      return;
    }
    const request = parsed as WatchRequest;
    if (request.v !== 1 || !this.bridge) {
      return;
    }
    if (request.type === 'refresh') {
      await this.sendSnapshot(this.bridge.createSnapshot());
      this.bridge.setStatus('已响应手表刷新');
      return;
    }
    if (request.type === 'done' && typeof request.id === 'string' && request.id.length > 0) {
      let doneFailed = false;
      try {
        await this.bridge.setDone(request.id);
      } catch (_) {
        doneFailed = true;
      }
      await this.sendSnapshot(this.bridge.createSnapshot());
      this.bridge.setStatus(doneFailed ? '待办已变化，已重新同步手表快照' : '已同步手表的完成操作');
    }
  }

  private async sendSnapshot(snapshot: WatchSnapshot): Promise<void> {
    if (!this.p2pClient || this.deviceId.length === 0 || !this.appParam) {
      throw new Error('手表通信尚未连接');
    }
    const packets = encodeWatchPackets(this.encodeSnapshot(snapshot), WATCH_MAX_MESSAGE_BYTES);
    const encoder = new util.TextEncoder();
    for (const packet of packets) {
      const content = encoder.encodeInto(packet);
      const result = await this.p2pClient.sendMessage(this.deviceId, this.appParam, { content: content });
      if (result.code !== wearEngine.P2pResultCode.COMMUNICATION_SUCCESS) {
        throw new Error(`消息发送未成功（${result.code ?? '未知返回码'}）`);
      }
    }
  }

  private encodeSnapshot(snapshot: WatchSnapshot): string {
    const payload = new EncodedWatchSnapshot();
    payload.v = snapshot.v;
    payload.type = snapshot.type;
    payload.at = snapshot.at;
    const maxClasses = Math.min(4, snapshot.classes.length);
    for (let index = 0; index < maxClasses; index++) {
      const source = snapshot.classes[index];
      const item = new EncodedWatchClass();
      item.name = source.name;
      item.location = source.location;
      item.start = source.start;
      item.end = source.end;
      payload.classes.push(item);
    }
    const totalTodos = typeof snapshot.totalTodos === 'number' ? snapshot.totalTodos : snapshot.todos.length;
    const maxTodos = Math.min(6, snapshot.todos.length);
    for (let index = 0; index < maxTodos; index++) {
      const source = snapshot.todos[index];
      const item = new WatchTodoPayload();
      item.id = source.id;
      item.title = source.title;
      item.course = source.course;
      item.due = source.due;
      payload.todos.push(item);
    }
    payload.totalTodos = totalTodos;
    payload.truncated = snapshot.truncated === true || snapshot.todos.length > maxTodos;

    let encoded = JSON.stringify(payload);
    while (utf8ByteLength(encoded) > MAX_SNAPSHOT_BYTES) {
      if (payload.todos.length > 0) {
        payload.todos.pop();
        payload.truncated = true;
      } else if (payload.classes.length > 0) {
        payload.classes.pop();
      } else {
        throw new Error('手表快照超过消息大小限制');
      }
      encoded = JSON.stringify(payload);
    }
    return encoded;
  }

  private errorMessage(error: Object): string {
    return error instanceof Error ? error.message : '未知错误';
  }
}

export const watchSyncService: WatchSyncService = new WatchSyncService();
