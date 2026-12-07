require('../tools/test-runtime.cjs');
const assert = require('assert');
const { ElectricityCacheFile, ElectricityRoom } = require('../entry/src/main/ets/model/Utility.ets');
const { recordElectricitySnapshots, weeklyElectricityUsage } = require('../entry/src/main/ets/service/ElectricityUsage.ets');

function room(use) {
  const value = new ElectricityRoom();
  value.roomName = '测试宿舍';
  value.roomVerify = 'room-1';
  value.use = use;
  value.odd = 50;
  value.status = 1;
  return value;
}

const monday = new Date(2026, 10, 23, 8, 0).getTime();
const tuesday = new Date(2026, 10, 24, 9, 0).getTime();
const wednesday = new Date(2026, 10, 25, 10, 0).getTime();
const previous = new ElectricityCacheFile();
previous.rooms = [room(100)];
previous.syncedAt = monday;

const first = recordElectricitySnapshots(previous, [room(103)], tuesday);
assert.strictEqual(first.usageHistory.length, 2);
assert.strictEqual(first.usageHistory[0].use, 100);
assert.strictEqual(first.usageHistory[1].use, 103);
assert.strictEqual(ElectricityCacheFile.from(first).usageHistory.length, 2);

let days = weeklyElectricityUsage(first.usageHistory, 'room-1', wednesday);
assert.strictEqual(days.length, 7);
assert.strictEqual(days[0].weekLabel, '一');
assert.strictEqual(days[1].usage, 3);
assert.strictEqual(days[1].measured, true);
assert.strictEqual(days[2].measured, false);
assert.strictEqual(days[0].usage, 0);

const second = recordElectricitySnapshots(first, [room(103.5)], wednesday);
days = weeklyElectricityUsage(second.usageHistory, 'room-1', wednesday);
assert.strictEqual(days[2].usage, 0.5);

const afterReset = recordElectricitySnapshots(second, [room(20)], wednesday + 60000);
days = weeklyElectricityUsage(afterReset.usageHistory, 'room-1', wednesday + 120000);
assert.strictEqual(days[2].usage, 0.5);
assert.strictEqual(days[2].measured, true);

const single = recordElectricitySnapshots(new ElectricityCacheFile(), [room(8)], tuesday);
days = weeklyElectricityUsage(single.usageHistory, 'room-1', wednesday);
assert.strictEqual(days.some((day) => day.measured), false);
assert.strictEqual(single.syncedAt, tuesday);
console.log('电费快照、周用量、仪表归零与缓存兼容测试通过');
