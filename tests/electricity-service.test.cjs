require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const original = Module._load;
Module._load = function(name, ...args) {
  if (name.startsWith('@kit.')) return {};
  return original.call(this, name, ...args);
};
const { ElectricityService } = require('../entry/src/main/ets/service/ElectricityService.ets');
const { ElectricityCacheFile, ElectricityDailyRecord } = require('../entry/src/main/ets/model/Utility.ets');

assert.throws(() => ElectricityService.parseRooms('<html>error</html>'), /非 JSON/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: -1, body: '{}' })), /错误/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: 0 })), /缺少房间/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: 0, body: 'bad-json' })), /解析失败/);

const rooms = ElectricityService.parseRooms(JSON.stringify({
  code_: 0,
  body: JSON.stringify({
    roomlist: [{
      roomfullname: '1号楼101',
      roomverify: 'r-101',
      detaillist: [{ odd: '42.5', use: '100', status: 1 }]
    }]
  })
}));
assert.strictEqual(rooms.length, 1);
assert.strictEqual(rooms[0].roomName, '1号楼101');
assert.strictEqual(rooms[0].odd, 42.5);

// 1. parseDailyRecords 校验
assert.throws(() => ElectricityService.parseDailyRecords('bad', 'r-101'), /非 JSON/);
assert.throws(() => ElectricityService.parseDailyRecords(JSON.stringify({ code_: 1, body: '{}' }), 'r-101'), /错误/);
const dailyRaw = JSON.stringify({
  code_: 0,
  body: JSON.stringify({
    result: 0,
    data: [
      { statdate: '2026/12/5 00:00:00', dayuse: '4.126', odd: '38.4', sumse: '104.126', day_sumbuy: '50', day_sumbuyfare: '25.5' },
      { statdate: '20261206', dayuse: 3.5, odd: 34.9, sumse: 107.626 }
    ]
  })
});
const dailyParsed = ElectricityService.parseDailyRecords(dailyRaw, 'r-101');
assert.strictEqual(dailyParsed.length, 2);
assert.strictEqual(dailyParsed[0].roomVerify, 'r-101');
assert.strictEqual(dailyParsed[0].date, '2026-12-05');
assert.strictEqual(dailyParsed[0].dayUse, 4.13);
assert.strictEqual(dailyParsed[0].sumUse, 104.13);
assert.strictEqual(dailyParsed[0].daySumBuy, 50);
assert.strictEqual(dailyParsed[0].daySumBuyFare, 25.5);
assert.strictEqual(dailyParsed[1].date, '2026-12-06');
assert.strictEqual(dailyParsed[1].dayUse, 3.5);

// 2. mergeDailyRecords 去重覆盖、升序与每房 220 天上限
const makeDaily = (roomVerify, date, dayUse) => {
  const rec = new ElectricityDailyRecord();
  rec.roomVerify = roomVerify;
  rec.date = date;
  rec.dayUse = dayUse;
  return rec;
};
const base230 = [];
for (let i = 0; i < 230; i++) {
  const d = new Date(2026, 0, 1 + i);
  const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  base230.push(makeDaily('r-101', key, 1));
}
const mergedDaily = ElectricityService.mergeDailyRecords(base230, [
  makeDaily('r-101', base230[229].date, 9.99),
  makeDaily('r-202', '2026-12-01', 2.5)
]);
const r101Daily = mergedDaily.filter((r) => r.roomVerify === 'r-101');
const r202Daily = mergedDaily.filter((r) => r.roomVerify === 'r-202');
assert.strictEqual(r101Daily.length, 220);
assert.strictEqual(r101Daily[0].date, base230[10].date);
assert.strictEqual(r101Daily[219].dayUse, 9.99);
assert.strictEqual(r202Daily.length, 1);

// 3. ElectricityCacheFile.from 深拷贝 dailyRecords 且兼容缺失字段
const compatCache = ElectricityCacheFile.from({ rooms, usageHistory: [], syncedAt: 100 });
assert.deepStrictEqual(compatCache.dailyRecords, []);
const fullCache = ElectricityCacheFile.from({ rooms, usageHistory: [], dailyRecords: dailyParsed, syncedAt: 200 });
assert.strictEqual(fullCache.dailyRecords.length, 2);
assert.strictEqual(fullCache.dailyRecords[0].date, '2026-12-05');
assert.strictEqual(fullCache.dailyRecords[0].dayUse, 4.13);

const range = ElectricityService.sixMonthRange(new Date(2026, 11, 20).getTime());
assert.strictEqual(range[0], '2026-06-01');
assert.strictEqual(range[1], '2026-12-20');

console.log('电费响应校验与异常抛出测试通过');
