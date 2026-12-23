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
assert.deepStrictEqual(WaterService.filterLatest(all, '2026-09-07').map((item) => item.sequence), [3, 2]);
assert.deepStrictEqual(WaterService.filterHistory(all, '2026-09-07').map((item) => item.sequence), [1]);
// 未设 termStartDate 时，按最新抄表月份（2026-10）归 current，更早月份（2026-09, 2026-06）归 history
assert.deepStrictEqual(WaterService.filterLatest(all, '').map((item) => item.sequence), [3]);
assert.deepStrictEqual(WaterService.filterHistory(all, '').map((item) => item.sequence), [2, 1]);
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
  [11, 13, 10, 12]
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
  [15, 17]
);
assert.deepStrictEqual(
  WaterService.filterHistory(edgeBills, 'not-a-date').map((item) => item.sequence),
  [16]
);

// 浮点尾数清洗、perPersonFee 4人均摊、splitCurrentAndHistory 与 groupByMonth
assert.strictEqual(WaterService.round2(6.000000000000002), 6);
assert.strictEqual(WaterService.round2(46.20000000000001), 46.2);
const noisyRaw = JSON.stringify([['99', '313', '冷水', '2026-11-01', '2026-11-30', '6.000000000000002', '18.485']]);
const noisyBills = WaterService.parsePage(noisyRaw);
assert.strictEqual(noisyBills.length, 1);
assert.strictEqual(noisyBills[0].usage, 6);
assert.strictEqual(noisyBills[0].fee, 18.49);

assert.strictEqual(WaterService.perPersonFee(0), 0);
assert.strictEqual(WaterService.perPersonFee(10), 2.5);
assert.strictEqual(WaterService.perPersonFee(10.02), 2.51);
assert.strictEqual(WaterService.perPersonFee(236.6), 59.15);

const multiMonthBills = [
  (() => { const b = bill(20, '冷水', '2026-11-28', 46.2); b.startDate = '2026-10-29'; b.usage = 15; return b; })(),
  (() => { const b = bill(21, '热水', '2026-11-28', 190.4); b.startDate = '2026-10-29'; b.usage = 8; return b; })(),
  (() => { const b = bill(22, '冷水', '2026-10-25', 30.8); b.startDate = '2026-09-26'; b.usage = 10; return b; })()
];
const noTermSplit = WaterService.splitCurrentAndHistory(multiMonthBills, '');
assert.deepStrictEqual(noTermSplit.current.map((b) => b.sequence), [21, 20]);
assert.deepStrictEqual(noTermSplit.history.map((b) => b.sequence), [22]);

const withTermSplit = WaterService.splitCurrentAndHistory(multiMonthBills, '2026-09-01');
assert.deepStrictEqual(withTermSplit.current.map((b) => b.sequence), [21, 20, 22]);
assert.strictEqual(withTermSplit.history.length, 0);

const groups = WaterService.groupByMonth(multiMonthBills);
assert.strictEqual(groups.length, 2);
assert.strictEqual(groups[0].monthKey, '2026-11');
assert.strictEqual(groups[0].monthLabel, '2026年11月');
assert.strictEqual(groups[0].totalUsage, 23);
assert.strictEqual(groups[0].totalFee, 236.6);
assert.strictEqual(groups[0].perPersonFee, 59.15);
assert.strictEqual(groups[0].detailText, '冷水 15 m³ (¥46.20) · 热水 8 m³ (¥190.40)');
assert.strictEqual(groups[1].monthKey, '2026-10');
assert.strictEqual(groups[1].monthLabel, '2026年10月');
assert.strictEqual(groups[1].perPersonFee, 7.7);

const { buildWaterMonthlySeries } = require('../entry/src/main/ets/service/UtilityUsageStats.ets');
const formatWeeks = weeklyWaterUsage([formatBills[0], formatBills[1], formatBills[2], formatBills[3]], []);
assert.strictEqual(formatWeeks.length, 1);
assert.strictEqual(formatWeeks[0].total, 36);
const monthlySeries = buildWaterMonthlySeries([formatBills[0], formatBills[2]], [], new Date(2026, 8, 30).getTime());
assert.strictEqual(monthlySeries.hasAnyData, true);
console.log('水费账单周范围、冷热水分类、重复过滤、多格式日期解析和学期周一边界测试通过');
