require('../tools/test-runtime.cjs');
const assert = require('assert');
const { WaterService } = require('../entry/src/main/ets/service/WaterService.ets');
const { WaterBill, WaterCacheFile } = require('../entry/src/main/ets/model/Utility.ets');
function bill(sequence, type, end, fee) {
  const value = new WaterBill();
  value.sequence = sequence;
  value.waterType = type;
  value.startDate = '2026/6/25';
  value.endDate = end;
  value.roomNumber = '313';
  value.usage = 9;
  value.fee = fee;
  return value;
}
const raw = JSON.stringify([['1', '313', '冷水', '2026/06/25', '2026/09/29', '17', '46.75'], ['2', '313', '热水', '2026/06/25', '2026/09/29', '9', '214.20']]);
assert.strictEqual(WaterService.parsePage(JSON.stringify(raw)).length, 2);
const all = [bill(1, '冷水', '2026/6/25', 10), bill(2, '热水', '2026/09/29', 20), bill(3, '冷水', '2026-10-01', 30)];
assert.deepStrictEqual(WaterService.filterLatest(all, '2026-09-07').map((item) => item.sequence), [2, 3]);
assert.deepStrictEqual(WaterService.filterHistory(all, '2026-09-07').map((item) => item.sequence), [1]);
assert.strictEqual(WaterService.filterHistory(all, '').length, 0);
const cache = WaterCacheFile.from({ latestBills: all, historyBills: [], syncedAt: 123 });
assert.strictEqual(cache.latestBills[0].waterType, '冷水');
assert.strictEqual(cache.syncedAt, 123);
console.log('水费解析、缓存与学期日期划分测试通过');


const { weeklyWaterUsage } = require('../entry/src/main/ets/service/WaterUsage.ets');
const weeks = weeklyWaterUsage(all, [all[1]]);
assert.strictEqual(weeks.length, 2);
assert.strictEqual(weeks[0].cold, 9);
assert.strictEqual(weeks[1].hot, 9);
assert.strictEqual(weeks[1].cold, 9);
assert.strictEqual(weeks[1].total, 18);
assert.strictEqual(weeks[1].dateLabel, '9/28–10/4');
assert.strictEqual(weeklyWaterUsage(all, [], 1).length, 1);
assert.strictEqual(weeklyWaterUsage([], []).length, 0);
const beforeTerm = bill(4, '冷水', '2026-09-06', 5);
const onTermMonday = bill(5, '热水', '2026-09-07', 6);
const boundary = [beforeTerm, onTermMonday];
assert.deepStrictEqual(WaterService.filterLatest(boundary, '2026-09-07').map((item) => item.sequence), [5]);
assert.deepStrictEqual(WaterService.filterHistory(boundary, '2026-09-07').map((item) => item.sequence), [4]);

assert.strictEqual(WaterService.normalizeDate('2026-09-29 00:00:00'), '2026-09-29');
assert.strictEqual(WaterService.normalizeDate('2026.9.29'), '2026-09-29');
assert.strictEqual(WaterService.normalizeDate('2026年9月29日'), '2026-09-29');
assert.strictEqual(WaterService.normalizeDate('20260929'), '2026-09-29');
assert.strictEqual(WaterService.normalizeDate('2026-02-30'), '');
assert.strictEqual(WaterService.normalizeDate('invalid-date'), '');

const formatBills = [
  bill(10, '冷水', '2026-09-29 00:00:00', 12),
  bill(11, '热水', '2026.09.29', 15),
  bill(12, '冷水', '2026年9月29日', 18),
  bill(13, '热水', '20260929', 21),
  bill(14, '冷水', '2026.08.31 12:30:00', 9)
];
assert.deepStrictEqual(
  WaterService.filterLatest(formatBills, '2026-09-07').map((item) => item.sequence),
  [10, 11, 12, 13]
);
assert.deepStrictEqual(
  WaterService.filterHistory(formatBills, '2026-09-07').map((item) => item.sequence),
  [14]
);

const fallbackCurrent = bill(15, '冷水', '', 8);
fallbackCurrent.startDate = '2026年9月15日';
const fallbackOld = bill(16, '热水', '', 7);
fallbackOld.startDate = '20260820';
const unparseable = bill(17, '冷水', '待定', 6);
unparseable.startDate = '未知';
const edgeBills = [fallbackCurrent, fallbackOld, unparseable];
assert.deepStrictEqual(
  WaterService.filterLatest(edgeBills, '2026-09-07').map((item) => item.sequence),
  [15, 17]
);
assert.deepStrictEqual(
  WaterService.filterHistory(edgeBills, '2026-09-07').map((item) => item.sequence),
  [16]
);
assert.deepStrictEqual(
  WaterService.filterLatest(edgeBills, 'not-a-date').map((item) => item.sequence),
  [15, 16, 17]
);
assert.strictEqual(WaterService.filterHistory(edgeBills, 'not-a-date').length, 0);

const { buildWaterMonthlySeries } = require('../entry/src/main/ets/service/UtilityUsageStats.ets');
const formatWeeks = weeklyWaterUsage([formatBills[0], formatBills[1], formatBills[2], formatBills[3]], []);
assert.strictEqual(formatWeeks.length, 1);
assert.strictEqual(formatWeeks[0].total, 36);
const monthlySeries = buildWaterMonthlySeries([formatBills[0], formatBills[2]], [], new Date(2026, 8, 30).getTime());
assert.strictEqual(monthlySeries.hasAnyData, true);
console.log('水费账单周范围、冷热水分类、重复过滤、多格式日期解析和学期周一边界测试通过');
