import { NetworkClient } from './NetworkClient';
import { ElectricityRoom } from '../model/Utility';

interface ElectricityOuter {
  code_?: number | string;
  body?: string;
}

interface ElectricityRoomRaw {
  roomfullname?: string;
  roomverify?: string;
  odd?: number | string;
  use?: number | string;
  status?: number | string;
  detaillist?: ElectricityRoomRaw[];
}

interface ElectricityInner extends ElectricityRoomRaw {
  roomlist?: ElectricityRoomRaw[];
}

class ElectricityParam {
  cmd: string = 'getbindroom';
  account: string = '';
  timestamp: string = '';
}

export class ElectricityService {
  private static readonly url: string =
    'https://xqh5.17wanxiao.com/smartWaterAndElectricityService/SWAEServlet';
  private static readonly referer: string = 'https://xqh5.17wanxiao.com/userwaterelecmini/index.html';

  static async fetchRooms(account: string): Promise<ElectricityRoom[]> {
    const trimmed = account.trim();
    if (trimmed.length === 0) {
      return [];
    }
    const param = new ElectricityParam();
    param.account = trimmed;
    param.timestamp = ElectricityService.timestamp();
    const body = [
      `param=${encodeURIComponent(JSON.stringify(param))}`,
      'customercode=1399',
      'method=getbindroom',
      'command=JBSWaterElecService'
    ].join('&');
    const response = await NetworkClient.postForm(ElectricityService.url, '',
      ElectricityService.referer, body, {
        'Accept': '*/*',
        'X-Requested-With': 'com.newcapec.mobile.ncp',
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 ' +
          '(KHTML, like Gecko) Version/4.0 Chrome/127.0.6533.103 Mobile Safari/537.36 Wanxiao/5.8.6'
      });
    return ElectricityService.parseRooms(response);
  }

  static parseRooms(response: string): ElectricityRoom[] {
    let outer: ElectricityOuter;
    try {
      outer = JSON.parse(response) as ElectricityOuter;
    } catch (_) {
      throw new Error('电费接口返回非 JSON 数据');
    }
    if (ElectricityService.toNumber(outer.code_) !== 0) {
      throw new Error(`电费接口返回错误（code=${outer.code_ ?? '未知'}）`);
    }
    if (typeof outer.body !== 'string') {
      throw new Error('电费接口返回缺少房间数据');
    }
    let inner: ElectricityInner;
    try {
      inner = JSON.parse(outer.body) as ElectricityInner;
    } catch (_) {
      throw new Error('电费房间数据解析失败');
    }
    if (inner.roomlist !== undefined && inner.roomlist.length > 0) {
      const rooms: ElectricityRoom[] = [];
      for (const raw of inner.roomlist) {
        const room = ElectricityService.parseRoom(raw, true);
        if (room !== null) {
          rooms.push(room);
        }
      }
      return rooms;
    }
    const single = ElectricityService.parseRoom(inner, false);
    return single === null ? [] : [single];
  }

  private static parseRoom(raw: ElectricityRoomRaw, requireDetail: boolean): ElectricityRoom | null {
    const name = typeof raw.roomfullname === 'string' ? raw.roomfullname : '未知房间';
    const verify = typeof raw.roomverify === 'string' ? raw.roomverify.trim() : '';
    if (verify.length === 0) {
      return null;
    }
    const details = raw.detaillist ?? [];
    if (requireDetail && details.length === 0) {
      return null;
    }
    const source = details.length > 0 ? details[0] : raw;
    const odd = ElectricityService.toNumber(source.odd);
    const use = ElectricityService.toNumber(source.use);
    const status = ElectricityService.toNumber(source.status);
    if (odd === null || use === null || status === null) {
      return null;
    }
    const room = new ElectricityRoom();
    room.roomName = name;
    room.roomVerify = verify;
    room.odd = odd;
    room.use = use;
    room.status = Math.round(status);
    return room;
  }

  private static toNumber(value: number | string | undefined): number | null {
    if (typeof value === 'number') {
      return Number.isFinite(value) ? value : null;
    }
    if (typeof value === 'string') {
      const trimmed = value.trim();
      if (trimmed.length === 0) {
        return null;
      }
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) ? parsed : null;
    }
    return null;
  }

  private static timestamp(): string {
    const now = new Date();
    const pad = (value: number, size: number): string => `${value}`.padStart(size, '0');
    return `${now.getFullYear()}${pad(now.getMonth() + 1, 2)}${pad(now.getDate(), 2)}` +
      `${pad(now.getHours(), 2)}${pad(now.getMinutes(), 2)}${pad(now.getSeconds(), 2)}` +
      `${pad(now.getMilliseconds(), 3)}`;
  }
}
