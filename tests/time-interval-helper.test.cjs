require('../tools/test-runtime.cjs');
const assert = require('assert');

const {
  buildHourRange,
  buildMinuteRange,
  formatClockTime,
  formatIntervalDuration,
  parseClockTime,
  parseDurationPickerResult,
  splitIntervalDuration
} = require('../entry/src/main/ets/service/TimeIntervalHelper.ets');

// 1. formatIntervalDuration
assert.strictEqual(formatIntervalDuration(0), '关闭');
assert.strictEqual(formatIntervalDuration(-15), '关闭');
assert.strictEqual(formatIntervalDuration(NaN), '关闭');
assert.strictEqual(formatIntervalDuration(Infinity), '关闭');
assert.strictEqual(formatIntervalDuration(0, '不提醒'), '不提醒');
assert.strictEqual(formatIntervalDuration(-1, '不提醒'), '不提醒');
assert.strictEqual(formatIntervalDuration(15), '15 分钟');
assert.strictEqual(formatIntervalDuration(59.4), '59 分钟');
assert.strictEqual(formatIntervalDuration(60), '1 小时');
assert.strictEqual(formatIntervalDuration(120), '2 小时');
assert.strictEqual(formatIntervalDuration(90), '1 小时 30 分钟');
assert.strictEqual(formatIntervalDuration(1440), '24 小时');

// 2. splitIntervalDuration
assert.deepStrictEqual(splitIntervalDuration(0, 24), [0, 0]);
assert.deepStrictEqual(splitIntervalDuration(-10, 24), [0, 0]);
assert.deepStrictEqual(splitIntervalDuration(95, 24), [1, 35]);
assert.deepStrictEqual(splitIntervalDuration(1440, 24), [24, 0]);
assert.deepStrictEqual(splitIntervalDuration(2000, 24), [24, 0]);
assert.deepStrictEqual(splitIntervalDuration(150, 2), [2, 0]);

// 3. buildHourRange & buildMinuteRange
const hours24 = buildHourRange(24);
assert.strictEqual(hours24.length, 25);
assert.strictEqual(hours24[0], '0 小时');
assert.strictEqual(hours24[24], '24 小时');

const hours2 = buildHourRange(2);
assert.strictEqual(hours2.length, 3);
assert.strictEqual(hours2[0], '0 小时');
assert.strictEqual(hours2[2], '2 小时');

const mins = buildMinuteRange();
assert.strictEqual(mins.length, 60);
assert.strictEqual(mins[0], '0 分钟');
assert.strictEqual(mins[59], '59 分钟');

// 4. parseDurationPickerResult
assert.strictEqual(parseDurationPickerResult(0, 0, 5, 1440, true), 0);
assert.strictEqual(parseDurationPickerResult(0, 0, 5, 1440, false), 5);
assert.strictEqual(parseDurationPickerResult(0, 2, 5, 1440, true), 5);
assert.strictEqual(parseDurationPickerResult(0, 2, 5, 1440, false), 5);
assert.strictEqual(parseDurationPickerResult(24, 30, 5, 1440, true), 1440);
assert.strictEqual(parseDurationPickerResult(1, 30, 5, 1440, false), 90);
assert.strictEqual(parseDurationPickerResult(-2, 10, 1, 120, true), 10);

// 5. parseClockTime & formatClockTime
const normalTime = parseClockTime('09:05', 8, 0);
assert.strictEqual(normalTime.getHours(), 9);
assert.strictEqual(normalTime.getMinutes(), 5);
assert.strictEqual(normalTime.getSeconds(), 0);
assert.strictEqual(normalTime.getMilliseconds(), 0);

const singleDigitTime = parseClockTime('8:7', 12, 30);
assert.strictEqual(singleDigitTime.getHours(), 8);
assert.strictEqual(singleDigitTime.getMinutes(), 7);

const invalidHour = parseClockTime('24:00', 8, 15);
assert.strictEqual(invalidHour.getHours(), 8);
assert.strictEqual(invalidHour.getMinutes(), 15);

const invalidMinute = parseClockTime('12:60', 7, 45);
assert.strictEqual(invalidMinute.getHours(), 7);
assert.strictEqual(invalidMinute.getMinutes(), 45);

const invalidFormat = parseClockTime('invalid', 6, 30);
assert.strictEqual(invalidFormat.getHours(), 6);
assert.strictEqual(invalidFormat.getMinutes(), 30);

assert.strictEqual(formatClockTime(8, 5), '08:05');
assert.strictEqual(formatClockTime(23, 59), '23:59');
assert.strictEqual(formatClockTime(-3, -1), '00:00');
assert.strictEqual(formatClockTime(29, 75), '23:59');

console.log('time-interval-helper.test.cjs passed');
