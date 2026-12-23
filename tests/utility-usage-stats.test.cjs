require('../tools/test-runtime.cjs');
const assert = require('assert');
const {
  ElectricityDailyRecord,
  ElectricityRoom,
  ElectricityUsageSnapshot,
  WaterBill
} = require('../entry/src/main/ets/model/Utility.ets');
const {
  MAX_BAR_HEIGHT,
  MIN_POSITIVE_BAR_HEIGHT,
  EMPTY_BAR_HEIGHT,
  computeUsageBarHeight,
  formatUsageNumber,
  dailyElectricityUsageForDate,
  monthlyElectricityUsage,
  dailyWaterUsageForDate,
  monthlyWaterUsage,
  buildElectricityDailySeries,
  buildElectricityMonthlySeries,
  buildWaterDailySeries,
  buildWaterMonthlySeries
} = require('../entry/src/main/ets/service/UtilityUsageStats.ets');

function elecSnap(roomVerify, use, year, month, day, hour = 9, minute = 0) {
  const snap = new ElectricityUsageSnapshot();
  snap.roomVerify = roomVerify;
  snap.use = use;
  snap.recordedAt = new Date(year, month - 1, day, hour, minute).getTime();
  return snap;
}

function waterBill(sequence, waterType, startDate, endDate, usage, fee = 10) {
  const bill = new WaterBill();
  bill.sequence = sequence;
  bill.roomNumber = '313';
  bill.waterType = waterType;
  bill.startDate = startDate;
  bill.endDate = endDate;
  bill.usage = usage;
  bill.fee = fee;
  return bill;
}

// 1. 高度钳位与数字格式化
assert.strictEqual(computeUsageBarHeight(null, 10), EMPTY_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(0, 10), EMPTY_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(-2, 10), EMPTY_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(5, 0), EMPTY_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(0.01, 100), MIN_POSITIVE_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(100, 100), MAX_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(150, 100), MAX_BAR_HEIGHT);
assert.strictEqual(computeUsageBarHeight(50, 100), 56);

assert.strictEqual(formatUsageNumber(null), '—');
assert.strictEqual(formatUsageNumber(NaN), '—');
assert.strictEqual(formatUsageNumber(120.56), '120.6');
assert.strictEqual(formatUsageNumber(120.0), '120');
assert.strictEqual(formatUsageNumber(3.20), '3.2');
assert.strictEqual(formatUsageNumber(3.256), '3.26');
assert.strictEqual(formatUsageNumber(5.00), '5');
assert.strictEqual(formatUsageNumber(0), '0');

// 2. 跨天电费快照日均估算：12-01 用 100 度、12-03 用 106 度 -> 12-02 与 12-03 日均 3 度
const crossDayHistory = [
  elecSnap('r1', 100, 2026, 12, 1, 8, 0),
  elecSnap('r1', 106, 2026, 12, 3, 20, 0),
  elecSnap('r2', 500, 2026, 12, 1, 8, 0)
];
assert.strictEqual(dailyElectricityUsageForDate(crossDayHistory, 'r1', new Date(2026, 11, 1)), null);
assert.strictEqual(dailyElectricityUsageForDate(crossDayHistory, 'r1', new Date(2026, 11, 2)), 3);
assert.strictEqual(dailyElectricityUsageForDate(crossDayHistory, 'r1', new Date(2026, 11, 3)), 3);
assert.strictEqual(dailyElectricityUsageForDate(crossDayHistory, 'r1', new Date(2026, 11, 4)), null);

// 3. 同日多快照兼容（仅当天有 2 条快照时当天返回正增量而非 null）
const sameDayHistory = [
  elecSnap('r1', 200, 2026, 12, 6, 8, 0),
  elecSnap('r1', 202.4, 2026, 12, 6, 20, 0)
];
const sameDayUsage = dailyElectricityUsageForDate(sameDayHistory, 'r1', new Date(2026, 11, 6));
assert(Math.abs(sameDayUsage - 2.4) < 0.0001);

// 4. 电表归零保护（读数下降不产生负数）
const resetCrossHistory = [
  elecSnap('r1', 120, 2026, 12, 1, 8, 0),
  elecSnap('r1', 15, 2026, 12, 3, 8, 0)
];
assert.strictEqual(dailyElectricityUsageForDate(resetCrossHistory, 'r1', new Date(2026, 11, 2)), null);
assert.strictEqual(dailyElectricityUsageForDate(resetCrossHistory, 'r1', new Date(2026, 11, 3)), null);

const resetSameDayHistory = [
  elecSnap('r1', 50, 2026, 12, 6, 8, 0),
  elecSnap('r1', 10, 2026, 12, 6, 18, 0)
];
assert.strictEqual(dailyElectricityUsageForDate(resetSameDayHistory, 'r1', new Date(2026, 11, 6)), null);

// 5. 近 7 天日系列与峰值识别
const nowDec6 = new Date(2026, 11, 6, 21, 0).getTime();
const elecSeriesHistory = [
  elecSnap('r1', 100, 2026, 12, 1, 8, 0),
  elecSnap('r1', 106, 2026, 12, 3, 20, 0),
  elecSnap('r1', 111, 2026, 12, 4, 20, 0)
];
const elecDaily = buildElectricityDailySeries(elecSeriesHistory, 'r1', nowDec6);
assert.strictEqual(elecDaily.points.length, 7);
assert.strictEqual(elecDaily.points[0].label, '11-30');
assert.strictEqual(elecDaily.points[6].label, '12-06');
assert.strictEqual(elecDaily.points[2].value, 3); // 12-02
assert.strictEqual(elecDaily.points[3].value, 3); // 12-03
assert.strictEqual(elecDaily.points[4].value, 5); // 12-04 (峰值)
assert.strictEqual(elecDaily.points[4].isPeak, true);
assert.strictEqual(elecDaily.points[4].barHeight, MAX_BAR_HEIGHT);
assert.strictEqual(elecDaily.points[2].isPeak, false);
assert.strictEqual(elecDaily.points[0].valueText, '—');
assert.strictEqual(elecDaily.points[0].barHeight, EMPTY_BAR_HEIGHT);
assert(elecDaily.summary.includes('7 日合计 11 度'));
assert(elecDaily.summary.includes('日均 3.67 度'));

// 6. 近 6 个月电费月累计估算与摘要文案
const elecMonthlyHistory = [
  elecSnap('r1', 10, 2026, 10, 31, 20, 0),
  elecSnap('r1', 40, 2026, 11, 30, 20, 0), // 11月 30 天 -> 每天 1 度 -> 30 度
  elecSnap('r1', 52, 2026, 12, 6, 20, 0)   // 12月 1..6 共 6 天 -> 每天 2 度 -> 12 度
];
assert(Math.abs(monthlyElectricityUsage(elecMonthlyHistory, 'r1', 2026, 11, new Date(nowDec6)) - 30) < 0.0001);
assert(Math.abs(monthlyElectricityUsage(elecMonthlyHistory, 'r1', 2026, 12, new Date(nowDec6)) - 12) < 0.0001);
const elecMonthly = buildElectricityMonthlySeries(elecMonthlyHistory, 'r1', nowDec6);
assert.strictEqual(elecMonthly.points.length, 6);
assert.strictEqual(elecMonthly.points[0].label, '7月');
assert.strictEqual(elecMonthly.points[5].label, '12月');
assert.strictEqual(elecMonthly.points[5].fullLabel, '2026年12月');
assert(Math.abs(elecMonthly.points[4].value - 30) < 0.0001);
assert.strictEqual(elecMonthly.points[4].isPeak, true);
assert(elecMonthly.summary.includes('近 6 月合计 42 度'));
assert(elecMonthly.summary.includes('峰值 30 度'));

// 7. 水费账期跨多天日均分摊、冷热水叠加与重复账单去重
const hotBill = waterBill(1, '热水', '2026-12-01', '2026-12-05', 10, 20); // 5 天, 日均 2
const coldBill = waterBill(2, '冷水', '2026/12/03', '2026/12/06', 8, 12); // 4 天, 日均 2
const dupHot = waterBill(1, '热水', '2026-12-01', '2026-12-05', 10, 20); // 重复账单应去重
const waterDec2 = dailyWaterUsageForDate([hotBill, coldBill], [dupHot], new Date(2026, 11, 2));
const waterDec3 = dailyWaterUsageForDate([hotBill, coldBill], [dupHot], new Date(2026, 11, 3));
const waterDec6 = dailyWaterUsageForDate([hotBill, coldBill], [dupHot], new Date(2026, 11, 6));
assert.strictEqual(waterDec2, 2);
assert.strictEqual(waterDec3, 4); // 冷热水叠加 2 + 2
assert.strictEqual(waterDec6, 2);
assert.strictEqual(dailyWaterUsageForDate([hotBill, coldBill], [dupHot], new Date(2026, 11, 7)), null);

const waterDaily = buildWaterDailySeries([hotBill, coldBill], [dupHot], nowDec6);
assert.strictEqual(waterDaily.points.length, 7);
assert.strictEqual(waterDaily.points[3].value, 4); // 12-03
assert.strictEqual(waterDaily.points[3].isPeak, true);
assert(waterDaily.summary.includes('7 日合计 18 m³'));
assert(waterDaily.summary.includes('日均 3 m³'));

// 8. 近 6 个月水费月累计估算与摘要文案
const octBill = waterBill(3, '冷水', '2026-10-10', '2026-10-19', 15, 30);
const waterMonthly = buildWaterMonthlySeries([hotBill, coldBill], [octBill, dupHot], nowDec6);
assert.strictEqual(waterMonthly.points.length, 6);
assert.strictEqual(waterMonthly.points[3].label, '10月');
assert(Math.abs(waterMonthly.points[3].value - 15) < 0.0001);
assert(Math.abs(waterMonthly.points[5].value - 18) < 0.0001);
assert.strictEqual(waterMonthly.points[5].isPeak, true);
assert(waterMonthly.summary.includes('近 6 月合计 33 m³'));
assert(waterMonthly.summary.includes('峰值 18 m³'));

// 9. 空数据摘要校验
const emptyElecDaily = buildElectricityDailySeries([], 'r1', nowDec6);
assert.strictEqual(emptyElecDaily.hasAnyData, false);
assert.strictEqual(emptyElecDaily.summary, '暂无足够读数差值');
const emptyWaterMonthly = buildWaterMonthlySeries([], [], nowDec6);
assert.strictEqual(emptyWaterMonthly.hasAnyData, false);
assert.strictEqual(emptyWaterMonthly.summary, '暂无月度水费账单记录');

// 10. 电费 3 级日用电优先级（官方 dailyRecords > 今日实时 room.use - yesterday.sumUse > 快照）
const recDec5 = new ElectricityDailyRecord();
recDec5.roomVerify = 'r1';
recDec5.date = '2026-12-05';
recDec5.dayUse = 4.25;
recDec5.sumUse = 115.25;

const recDec4 = new ElectricityDailyRecord();
recDec4.roomVerify = 'r1';
recDec4.date = '2026-12-04';
recDec4.dayUse = 3.1;
recDec4.sumUse = 111;

const roomLive = new ElectricityRoom();
roomLive.roomVerify = 'r1';
roomLive.use = 118.6;

// 10a: 12-04 同时存在快照(5度)和官方日报(3.1度) -> 优先官方日报 3.1
assert.strictEqual(
  dailyElectricityUsageForDate(elecSeriesHistory, 'r1', new Date(2026, 11, 4), [recDec4, recDec5], [roomLive], nowDec6),
  3.1
);
// 10b: 12-06 无当日日报，但昨日(12-05) sumUse=115.25 且今日已同步(nowDec6) room.use=118.6 -> 3.35
assert.strictEqual(
  dailyElectricityUsageForDate(elecSeriesHistory, 'r1', new Date(2026, 11, 6), [recDec4, recDec5], [roomLive], nowDec6),
  3.35
);
// 10c: 12-02 无日报且非今日 -> 回落快照差值 3
assert.strictEqual(
  dailyElectricityUsageForDate(elecSeriesHistory, 'r1', new Date(2026, 11, 2), [recDec4, recDec5], [roomLive], nowDec6),
  3
);
// 10d: 月累计复用官方日报 + 今日实时 + 12月无其他快照 -> 3.1 + 3.35 + 4.25 + 3(12-02) + 3(12-03) = 16.7
const decMonthlyWithOfficial = monthlyElectricityUsage(
  elecSeriesHistory, 'r1', 2026, 12, new Date(nowDec6), [recDec4, recDec5], [roomLive], nowDec6
);
assert(Math.abs(decMonthlyWithOfficial - 16.7) < 0.0001);

// 11. 水费按归属月份直接汇总，跨月账单不再按天摊分
const crossMonthWater = waterBill(88, '冷水', '2026-10-28', '2026-11-05', 12, 33);
assert.strictEqual(monthlyWaterUsage([], [crossMonthWater], 2026, 10, new Date(nowDec6)), null);
assert.strictEqual(monthlyWaterUsage([], [crossMonthWater], 2026, 11, new Date(nowDec6)), 12);
const crossMonthSeries = buildWaterMonthlySeries([], [crossMonthWater], nowDec6);
assert.strictEqual(crossMonthSeries.points[3].value, null);
assert.strictEqual(crossMonthSeries.points[4].value, 12);
assert.strictEqual(crossMonthSeries.points[4].tipText, '2026年11月 · 用水 12 m³');

console.log('水电用量日/月统计、柱高钳位、去重与边界测试通过');
