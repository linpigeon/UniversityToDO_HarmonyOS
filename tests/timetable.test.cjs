require('../tools/test-runtime.cjs');
const assert = require('assert');
const { Timetable } = require('../entry/src/main/ets/service/Timetable.ets');
const { defaultPeriods, ScheduleItem, WeekParity } = require('../entry/src/main/ets/model/Schedule.ets');
const { computeWeekNumber } = require('../entry/src/main/ets/common/DateUtils.ets');
const periods = defaultPeriods();
assert.strictEqual(Timetable.validatePeriods(periods), '');
assert.strictEqual(Timetable.isPeriodDisabled(periods[0]), false);
periods[1].startTime = '00:00';
periods[1].endTime = '00:00';
assert.strictEqual(Timetable.rangeIncludesDisabled(periods, 1, 3), true);
assert.strictEqual(Timetable.resolveTime(Object.assign(new ScheduleItem(), { startPeriod: 1, endPeriod: 2, startTime: '07:00', endTime: '08:00' }), periods)[0], '07:00');
assert.strictEqual(Timetable.resolveTime(Object.assign(new ScheduleItem(), { startPeriod: 1, endPeriod: 1, startTime: '07:00', endTime: '08:00' }), periods)[0], periods[0].startTime);
assert.strictEqual(computeWeekNumber(new Date(2026, 8, 14), '2026-09-07'), 2);
assert.strictEqual(computeWeekNumber(new Date(2026, 8, 6), '2026-09-07'), null);
assert.deepStrictEqual(Timetable.sessionsForDate([Object.assign(new ScheduleItem(), {
  id: 'c1', name: '高数', weekday: 7, startPeriod: 1, endPeriod: 2, startWeek: 1, endWeek: 16, term: 202601
})], periods, new Date(2026, 8, 6), '2026-09-07', 202601), []);
assert.strictEqual(Timetable.parityMatches(3, WeekParity.Odd), true);
assert.strictEqual(Timetable.parityMatches(3, WeekParity.Even), false);
console.log('课表周次、节次时间与单双周测试通过');
