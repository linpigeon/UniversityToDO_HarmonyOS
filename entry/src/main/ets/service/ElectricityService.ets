import { NetworkClient } from './NetworkClient';
import { ElectricityDailyRecord, ElectricityRoom } from '../model/Utility';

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

interface ElectricityDailyRowRaw {
  statdate?: string;
  statDate?: string;
  date?: string;
  dayuse?: number | string;
  dayUse?: number | string;
  odd?: number | string;
  sumse?: number | string;
  sumSe?: number | string;
  sumuse?: number | string;
  sumUse?: number | string;
  day_sumbuy?: number | string;
  daySumbuy?: number | string;
  day_sumbuyfare?: number | string;
  daySumbuyfare?: number | string;
}

interface ElectricityDailyInner {
  result?: number | string;
  data?: ElectricityDailyRowRaw[] | string;
}

class ElectricityParam {
  cmd: string = 'getbindroom';
  account: string = '';
  timestamp: string = '';
}

class ElectricityDailyParam {
  cmd: string = 'getstroomday';
  businesstype: string = '0';
  roomverify: string = '';
  account: string = '';
  starttime: string = '';
  endtime: string = '';
  page: number = 1;
  pagesize: number = 250;
  timestamp: string = '';
}

export class ElectricityService {
  private static readonly url: string =
    'https://xqh5.17wanxiao.com/smartWaterAndElectricityService/SWAEServlet';
  private static readonly referer: string = 'https://xqh5.17wanxiao.com/userwaterelecmini/index.html';
  private static readonly maxDailyDaysPerRoom: number = 220;

  private static requestHeaders(): Record<string, string> {
    return {
      'Accept': '*/*',
      'X-Requested-With': 'com.newcapec.mobile.ncp',
      'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 ' +
        '(KHTML, like Gecko) Version/4.0 Chrome/127.0.6533.103 Mobile Safari/537.36 Wanxiao/5.8.6'
    };
  }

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
      ElectricityService.referer, body, ElectricityService.requestHeaders());
    return ElectricityService.parseRooms(response);
  }

  static async fetchDailyRecords(
    account: string,
    roomVerify: string,
    startDate: string,
    endDate: string
  ): Promise<ElectricityDailyRecord[]> {
    const trimmed = account.trim();
    const verify = roomVerify.trim();
    if (trimmed.length === 0 || verify.length === 0) {
      return [];
    }
    const param = new ElectricityDailyParam();
    param.roomverify = verify;
    param.account = trimmed;
    param.starttime = startDate;
    param.endtime = endDate;
    param.timestamp = ElectricityService.timestamp();
    const body = [
      `param=${encodeURIComponent(JSON.stringify(param))}`,
      'customercode=1399',
      'method=getstroomday',
      'command=JBSWaterElecService'
    ].join('&');
    const response = await NetworkClient.postForm(ElectricityService.url, '',
      ElectricityService.referer, body, ElectricityService.requestHeaders());
    return ElectricityService.parseDailyRecords(response, verify);
  }

  static parseDailyRecords(response: string, roomVerify: string): ElectricityDailyRecord[] {
    let outer: ElectricityOuter;
    try {
      outer = JSON.parse(response) as ElectricityOuter;
    } catch (_) {
      throw new Error('电费日报接口返回非 JSON 数据');
    }
    if (ElectricityService.toNumber(outer.code_) !== 0) {
      throw new Error(`电费日报接口返回错误（code=${outer.code_ ?? '未知'}）`);
    }
    if (typeof outer.body !== 'string' || outer.body.trim().length === 0) {
      return [];
    }
    let inner: ElectricityDailyInner;
    try {
      inner = JSON.parse(outer.body) as ElectricityDailyInner;
    } catch (_) {
      throw new Error('电费日报数据解析失败');
    }
    let rows: ElectricityDailyRowRaw[] = [];
    if (Array.isArray(inner.data)) {
      rows = inner.data;
    } else if (typeof inner.data === 'string' && inner.data.trim().length > 0) {
      try {
        const parsedData: Object = JSON.parse(inner.data) as Object;
        if (Array.isArray(parsedData)) {
          rows = parsedData as ElectricityDailyRowRaw[];
        }
      } catch (_) {
        rows = [];
      }
    }
    if (rows.length === 0) {
      return [];
    }
    const result: ElectricityDailyRecord[] = [];
    for (const raw of rows) {
      const date = ElectricityService.normalizeStatDate(raw.statdate ?? raw.statDate ?? raw.date ?? '');
      const dayUse = ElectricityService.toNumber(raw.dayuse ?? raw.dayUse);
      if (date.length === 0 || dayUse === null) {
        continue;
      }
      const record = new ElectricityDailyRecord();
      record.roomVerify = roomVerify.trim();
      record.date = date;
      record.dayUse = ElectricityService.round2(Math.max(0, dayUse));
      record.odd = ElectricityService.round2(ElectricityService.toNumber(raw.odd) ?? 0);
      record.sumUse = ElectricityService.round2(Math.max(0,
        ElectricityService.toNumber(raw.sumse ?? raw.sumSe ?? raw.sumuse ?? raw.sumUse) ?? 0));
      record.daySumBuy = ElectricityService.round2(Math.max(0,
        ElectricityService.toNumber(raw.day_sumbuy ?? raw.daySumbuy) ?? 0));
      record.daySumBuyFare = ElectricityService.round2(Math.max(0,
        ElectricityService.toNumber(raw.day_sumbuyfare ?? raw.daySumbuyfare) ?? 0));
      result.push(record);
    }
    return result;
  }

  static mergeDailyRecords(
    existing: ElectricityDailyRecord[],
    incoming: ElectricityDailyRecord[]
  ): ElectricityDailyRecord[] {
    const byKey: Map<string, ElectricityDailyRecord> = new Map<string, ElectricityDailyRecord>();
    const put = (item: ElectricityDailyRecord): void => {
      const verify = item.roomVerify.trim();
      const date = ElectricityService.normalizeStatDate(item.date);
      if (verify.length === 0 || date.length === 0) {
        return;
      }
      const copy = new ElectricityDailyRecord();
      copy.roomVerify = verify;
      copy.date = date;
      copy.dayUse = ElectricityService.round2(item.dayUse);
      copy.odd = ElectricityService.round2(item.odd);
      copy.sumUse = ElectricityService.round2(item.sumUse);
      copy.daySumBuy = ElectricityService.round2(item.daySumBuy);
      copy.daySumBuyFare = ElectricityService.round2(item.daySumBuyFare);
      byKey.set(`${verify}|${date}`, copy);
    };
    for (const item of existing) {
      put(item);
    }
    for (const item of incoming) {
      put(item);
    }

    const byRoom: Map<string, ElectricityDailyRecord[]> = new Map<string, ElectricityDailyRecord[]>();
    byKey.forEach((record: ElectricityDailyRecord): void => {
      const bucket = byRoom.get(record.roomVerify);
      if (bucket === undefined) {
        byRoom.set(record.roomVerify, [record]);
      } else {
        bucket.push(record);
      }
    });

    const merged: ElectricityDailyRecord[] = [];
    byRoom.forEach((list: ElectricityDailyRecord[]): void => {
      list.sort((left: ElectricityDailyRecord, right: ElectricityDailyRecord): number =>
        left.date.localeCompare(right.date));
      const trimmed = list.length > ElectricityService.maxDailyDaysPerRoom
        ? list.slice(list.length - ElectricityService.maxDailyDaysPerRoom)
        : list;
      for (const item of trimmed) {
        merged.push(item);
      }
    });

    merged.sort((left: ElectricityDailyRecord, right: ElectricityDailyRecord): number => {
      const byDate = left.date.localeCompare(right.date);
      return byDate !== 0 ? byDate : left.roomVerify.localeCompare(right.roomVerify);
    });
    return merged;
  }

  static sixMonthRange(now: number = Date.now()): string[] {
    const today = new Date(now);
    const pad = (value: number): string => `${value}`.padStart(2, '0');
    const start = new Date(today.getFullYear(), today.getMonth() - 6, 1);
    const startText = `${start.getFullYear()}-${pad(start.getMonth() + 1)}-01`;
    const endText = `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}`;
    return [startText, endText];
  }

  private static normalizeStatDate(raw: string): string {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    let year = 0;
    let month = 0;
    let day = 0;
    const sep = /^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})/.exec(trimmed);
    if (sep) {
      year = Number(sep[1]);
      month = Number(sep[2]);
      day = Number(sep[3]);
    } else {
      const compact = /^(\d{4})(\d{2})(\d{2})(?:\D|$)/.exec(trimmed);
      if (!compact) {
        return '';
      }
      year = Number(compact[1]);
      month = Number(compact[2]);
      day = Number(compact[3]);
    }
    const date = new Date(year, month - 1, day);
    if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
      return '';
    }
    return `${year}-${`${month}`.padStart(2, '0')}-${`${day}`.padStart(2, '0')}`;
  }

  private static round2(value: number): number {
    if (!Number.isFinite(value)) {
      return 0;
    }
    const sign = value < 0 ? -1 : 1;
    const rounded = Math.round(Math.abs(value) * 100 + 1e-9) / 100;
    return rounded === 0 ? 0 : sign * rounded;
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
