export class ElectricityRoom {
  roomName: string = '';
  roomVerify: string = '';
  odd: number = 0;
  use: number = 0;
  status: number = 0;

  statusText(): string {
    return this.status === 1 ? '正常' : '异常';
  }
}

export class ElectricityUsageSnapshot {
  recordedAt: number = 0;
  roomVerify: string = '';
  use: number = 0;
}

export class ElectricityDailyRecord {
  roomVerify: string = '';
  date: string = '';
  dayUse: number = 0;
  odd: number = 0;
  sumUse: number = 0;
  daySumBuy: number = 0;
  daySumBuyFare: number = 0;
}

export class ElectricityCacheFile {
  schemaVersion: number = 1;
  rooms: ElectricityRoom[] = [];
  usageHistory: ElectricityUsageSnapshot[] = [];
  dailyRecords: ElectricityDailyRecord[] = [];
  syncedAt: number = 0;

  static from(value: ElectricityCacheFile): ElectricityCacheFile {
    const file = new ElectricityCacheFile();
    file.schemaVersion = value.schemaVersion ?? 1;
    file.rooms = (value.rooms ?? []).map((room: ElectricityRoom): ElectricityRoom => {
      const result = new ElectricityRoom();
      result.roomName = room.roomName ?? '';
      result.roomVerify = room.roomVerify ?? '';
      result.odd = room.odd ?? 0;
      result.use = room.use ?? 0;
      result.status = room.status ?? 0;
      return result;
    });
    file.usageHistory = (value.usageHistory ?? []).map((snapshot: ElectricityUsageSnapshot): ElectricityUsageSnapshot => {
      const result = new ElectricityUsageSnapshot();
      result.recordedAt = snapshot.recordedAt ?? 0;
      result.roomVerify = snapshot.roomVerify ?? '';
      result.use = snapshot.use ?? 0;
      return result;
    });
    file.dailyRecords = (value.dailyRecords ?? []).map((record: ElectricityDailyRecord): ElectricityDailyRecord => {
      const result = new ElectricityDailyRecord();
      result.roomVerify = record.roomVerify ?? '';
      result.date = record.date ?? '';
      result.dayUse = record.dayUse ?? 0;
      result.odd = record.odd ?? 0;
      result.sumUse = record.sumUse ?? 0;
      result.daySumBuy = record.daySumBuy ?? 0;
      result.daySumBuyFare = record.daySumBuyFare ?? 0;
      return result;
    });
    file.syncedAt = value.syncedAt ?? 0;
    return file;
  }
}

export class ElectricityReminderState {
  schemaVersion: number = 1;
  baselineEstablished: boolean = false;
  lowRoomIds: string[] = [];

  static from(value: ElectricityReminderState): ElectricityReminderState {
    const state = new ElectricityReminderState();
    state.schemaVersion = value.schemaVersion ?? 1;
    state.baselineEstablished = value.baselineEstablished ?? false;
    state.lowRoomIds = value.lowRoomIds ?? [];
    return state;
  }
}

export class WaterBill {
  sequence: number = 0;
  roomNumber: string = '';
  waterType: string = '';
  startDate: string = '';
  endDate: string = '';
  usage: number = 0;
  fee: number = 0;
}

export class WaterCacheFile {
  schemaVersion: number = 1;
  latestBills: WaterBill[] = [];
  historyBills: WaterBill[] = [];
  syncedAt: number = 0;

  static from(value: WaterCacheFile): WaterCacheFile {
    const file = new WaterCacheFile();
    file.schemaVersion = value.schemaVersion ?? 1;
    file.latestBills = (value.latestBills ?? []).map((bill: WaterBill): WaterBill => {
      const result = new WaterBill();
      result.sequence = bill.sequence ?? 0;
      result.roomNumber = bill.roomNumber ?? '';
      result.waterType = bill.waterType ?? '';
      result.startDate = bill.startDate ?? '';
      result.endDate = bill.endDate ?? '';
      result.usage = bill.usage ?? 0;
      result.fee = bill.fee ?? 0;
      return result;
    });
    file.historyBills = (value.historyBills ?? []).map((bill: WaterBill): WaterBill => {
      const result = new WaterBill();
      result.sequence = bill.sequence ?? 0;
      result.roomNumber = bill.roomNumber ?? '';
      result.waterType = bill.waterType ?? '';
      result.startDate = bill.startDate ?? '';
      result.endDate = bill.endDate ?? '';
      result.usage = bill.usage ?? 0;
      result.fee = bill.fee ?? 0;
      return result;
    });
    file.syncedAt = value.syncedAt ?? 0;
    return file;
  }
}
