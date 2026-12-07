import { ElectricityCacheFile, ElectricityRoom, ElectricityUsageSnapshot } from '../model/Utility';

export class ElectricityUsageDay {
  key: string = '';
  weekLabel: string = '';
  dateLabel: string = '';
  usage: number = 0;
  measured: boolean = false;
}

function snapshot(roomVerify: string, use: number, recordedAt: number): ElectricityUsageSnapshot {
  const result = new ElectricityUsageSnapshot();
  result.roomVerify = roomVerify;
  result.use = use;
  result.recordedAt = recordedAt;
  return result;
}

export function recordElectricitySnapshots(previous: ElectricityCacheFile, rooms: ElectricityRoom[],
  now: number): ElectricityCacheFile {
  const next = ElectricityCacheFile.from(previous);
  const history = next.usageHistory;
  for (const room of rooms) {
    const hasHistory = history.some((item: ElectricityUsageSnapshot): boolean => item.roomVerify === room.roomVerify);
    const old = previous.rooms.find((item: ElectricityRoom): boolean => item.roomVerify === room.roomVerify);
    if (!hasHistory && old && previous.syncedAt > 0 && previous.syncedAt < now) {
      history.push(snapshot(room.roomVerify, old.use, previous.syncedAt));
    }
    history.push(snapshot(room.roomVerify, room.use, now));
    const roomHistory = history.filter((item: ElectricityUsageSnapshot): boolean =>
      item.roomVerify === room.roomVerify).sort((left: ElectricityUsageSnapshot, right: ElectricityUsageSnapshot) =>
      left.recordedAt - right.recordedAt);
    if (roomHistory.length > 400) {
      const keep = roomHistory.slice(roomHistory.length - 400);
      for (let index = history.length - 1; index >= 0; index--) {
        if (history[index].roomVerify === room.roomVerify) history.splice(index, 1);
      }
      history.push(...keep);
    }
  }
  next.rooms = rooms;
  next.usageHistory = history.sort((left: ElectricityUsageSnapshot, right: ElectricityUsageSnapshot) =>
    left.recordedAt - right.recordedAt);
  next.syncedAt = now;
  return next;
}

function latestBefore(history: ElectricityUsageSnapshot[], timestamp: number): ElectricityUsageSnapshot | null {
  let result: ElectricityUsageSnapshot | null = null;
  for (const item of history) {
    if (item.recordedAt >= timestamp) break;
    result = item;
  }
  return result;
}

export function weeklyElectricityUsage(history: ElectricityUsageSnapshot[], roomVerify: string,
  now: number): ElectricityUsageDay[] {
  const current = new Date(now);
  const monday = new Date(current.getFullYear(), current.getMonth(), current.getDate());
  monday.setDate(monday.getDate() - (current.getDay() + 6) % 7);
  const roomHistory = history.filter((item: ElectricityUsageSnapshot): boolean =>
    item.roomVerify === roomVerify && item.recordedAt > 0 && Number.isFinite(item.use))
    .sort((left: ElectricityUsageSnapshot, right: ElectricityUsageSnapshot) => left.recordedAt - right.recordedAt);
  const labels = ['一', '二', '三', '四', '五', '六', '日'];
  const result: ElectricityUsageDay[] = [];
  for (let index = 0; index < 7; index++) {
    const start = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + index);
    const startAt = start.getTime();
    const endAt = Math.min(startAt + 86400000, now + 1);
    const day = new ElectricityUsageDay();
    day.key = `${start.getFullYear()}-${start.getMonth() + 1}-${start.getDate()}`;
    day.weekLabel = labels[index];
    day.dateLabel = `${start.getMonth() + 1}/${start.getDate()}`;
    if (endAt > startAt) {
      const beforeStart = latestBefore(roomHistory, startAt);
      let previousUse: number | null = beforeStart ? beforeStart.use : null;
      let changes = 0;
      for (const item of roomHistory) {
        if (item.recordedAt < startAt) continue;
        if (item.recordedAt >= endAt) break;
        if (previousUse !== null) {
          day.usage += Math.max(0, item.use - previousUse);
          changes++;
        }
        previousUse = item.use;
      }
      day.measured = changes > 0;
    }
    result.push(day);
  }
  return result;
}
