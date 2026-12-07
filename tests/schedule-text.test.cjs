require('../tools/test-runtime.cjs');
const assert = require('assert');
const { ScheduleTextParser } = require('../entry/src/main/ets/service/ScheduleTextParser.ets');
const { PeriodSlot } = require('../entry/src/main/ets/model/Schedule.ets');
function slot(period, start, end) {
  const value = new PeriodSlot();
  value.period = period;
  value.startTime = start;
  value.endTime = end;
  return value;
}
const periods = [slot(1, '08:00', '08:45'), slot(2, '08:50', '09:35'), slot(3, '00:00', '00:00')];
const text = '课程名,教师,地点,星期,起始节,结束节,起始周,结束周,单双周,开始时间,结束时间\n"高等\n数学","张""老师","A\n203",周三,1,2,1,16,每周,,';
const items = ScheduleTextParser.parse(text, periods);
assert.strictEqual(items.length, 1);
assert.strictEqual(items[0].name, '高等\n数学');
assert.strictEqual(items[0].teacher, '张"老师');
assert.strictEqual(items[0].location, 'A\n203');
assert.strictEqual(items[0].startTime, '08:00');
assert.strictEqual(items[0].endTime, '09:35');
assert.throws(() => ScheduleTextParser.parse('数学,教师,地点,周三,1,3,1,16,每周,,', periods), /停用/);
assert.throws(() => ScheduleTextParser.parse('数学,教师,地点,周三,1,2,1,16,每周,08:00,', periods), /同时/);
assert.throws(() => ScheduleTextParser.parse('数学,教师,地点,周三,1,2,1,16,每周,"08:00,09:35', periods), /未闭合/);
console.log('CSV 多行引号、节次回退与停用校验测试通过');
