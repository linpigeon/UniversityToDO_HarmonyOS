require('../tools/test-runtime.cjs');
const assert = require('assert');
const { parseWeekRange } = require('../entry/src/main/ets/service/ZhengfangParser.ets');
const { extractListViewBlocks } = require('../entry/src/main/ets/service/ZhengfangHtml.ets');
const { WeekParity } = require('../entry/src/main/ets/model/Schedule.ets');

const oddOnly = parseWeekRange('1-16单');
assert.strictEqual(oddOnly.length, 1);
assert.strictEqual(oddOnly[0].startWeek, 1);
assert.strictEqual(oddOnly[0].endWeek, 16);
assert.strictEqual(oddOnly[0].parity, WeekParity.Odd);

const segmented = parseWeekRange('1-8单,9-16双');
assert.strictEqual(segmented.length, 2);
assert.strictEqual(segmented[0].startWeek, 1);
assert.strictEqual(segmented[0].endWeek, 8);
assert.strictEqual(segmented[0].parity, WeekParity.Odd);
assert.strictEqual(segmented[1].startWeek, 9);
assert.strictEqual(segmented[1].endWeek, 16);
assert.strictEqual(segmented[1].parity, WeekParity.Even);

const parenSegmented = parseWeekRange('1-8周(单),9-16周(双)');
assert.strictEqual(parenSegmented.length, 2);
assert.strictEqual(parenSegmented[0].parity, WeekParity.Odd);
assert.strictEqual(parenSegmented[1].parity, WeekParity.Even);

const html = '<tbody id="xq_1"><tr><td id="jc_1-1-2"></td><td><div class="timetable_con">' +
  '<span class="title">大学物理</span><span>周数：1-16单</span><span>教师：李四</span>' +
  '<span>上课地点：东区 A101 &nbsp; 室</span></div></td></tr></tbody>';
const blocks = extractListViewBlocks(html);
assert.strictEqual(blocks.length, 1);
assert.strictEqual(blocks[0].weekText, '1-16单');
assert.strictEqual(blocks[0].locationText, '东区 A101 室');
console.log('正方课表单双周与列表地点空格解析测试通过');
