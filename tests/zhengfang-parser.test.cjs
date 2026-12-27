require('../tools/test-runtime.cjs');
const assert = require('assert');
const {
  parseWeekRange,
  fromKbList,
  fromListViewBlocks,
  parseSnapshot
} = require('../entry/src/main/ets/service/ZhengfangParser.ets');
const { extractListViewBlocks } = require('../entry/src/main/ets/service/ZhengfangHtml.ets');
const { ScheduleMerge } = require('../entry/src/main/ets/service/ScheduleMerge.ets');
const { ScheduleItem, WeekParity, defaultPeriods } = require('../entry/src/main/ets/model/Schedule.ets');

const periods = defaultPeriods();

// 1. 原有单双周分段解析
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

// 2. 列表视图 HTML 解析：span/u、单双引号、title/title1、多类名、【调】/【Tune】与带空格字段
const html = '<tbody id="xq_1"><tr><td id="jc_1-1-2"></td><td><div class="timetable_con">' +
  '<span class="title">大学物理</span><span>周数：1-16单</span><span>教师：李四</span>' +
  '<span>上课地点：东区 A101 &nbsp; 室</span></div></td></tr></tbody>';
const blocks = extractListViewBlocks(html);
assert.strictEqual(blocks.length, 1);
assert.strictEqual(blocks[0].weekText, '1-16单');
assert.strictEqual(blocks[0].locationText, '东区 A101 室');

const makeupHtml = `<tbody id='xq_3'><tr><td id='jc_3-3-4'></td><td><div class='timetable_con'>` +
  `<u class='title showJxbtkjl' data-jxb_id='x' style='cursor: pointer;'><font color='blue'>【调】信号与系统★</font></u>` +
  `<span>周数：1-5周, 7-16周</span><span>教师：邱杨</span><span>上课地点：六教 M305</span></div></td></tr>` +
  `<tr><td class='festival'>5-6</td><td><div class='timetable_con'>` +
  `<span class='title1'>【Tune】数字电路</span><span>周数：2-14周(双),15周</span>` +
  `<span>教师：王五</span><span>上课地点：二教 204</span></div></td></tr></tbody>`;
const makeupBlocks = extractListViewBlocks(makeupHtml);
assert.strictEqual(makeupBlocks.length, 2);
assert.strictEqual(makeupBlocks[0].name, '【调】信号与系统★');
assert.strictEqual(makeupBlocks[0].weekText, '1-5周, 7-16周');
assert.strictEqual(makeupBlocks[0].locationText, '六教 M305');
assert.strictEqual(makeupBlocks[1].name, '【Tune】数字电路');
assert.strictEqual(makeupBlocks[1].periodText, '5-6');

const parsedList = fromListViewBlocks(makeupBlocks, 202601, periods);
assert.strictEqual(parsedList.warnings.length, 0);
assert.strictEqual(parsedList.items.length, 4);
assert.strictEqual(parsedList.items[0].name, '【调】信号与系统★');
assert.strictEqual(parsedList.items[2].startWeek, 2);
assert.strictEqual(parsedList.items[2].endWeek, 14);
assert.strictEqual(parsedList.items[2].weekParity, WeekParity.Even);
assert.strictEqual(parsedList.items[3].startWeek, 15);
assert.strictEqual(parsedList.items[3].endWeek, 15);
assert.strictEqual(parsedList.items[3].weekParity, WeekParity.Every);

// 3. 混合周次：2-14周(双),15周 / 1-8,10-16周(单) / (1-2节) 1-5周, 7-16周
const mixedEvenSingle = parseWeekRange('2-14周(双),15周');
assert.strictEqual(mixedEvenSingle.length, 2);
assert.strictEqual(mixedEvenSingle[0].parity, WeekParity.Even);
assert.strictEqual(mixedEvenSingle[1].startWeek, 15);
assert.strictEqual(mixedEvenSingle[1].endWeek, 15);
assert.strictEqual(mixedEvenSingle[1].parity, WeekParity.Every);

const sharedOdd = parseWeekRange('1-8,10-16周(单)');
assert.strictEqual(sharedOdd.length, 2);
assert.strictEqual(sharedOdd[0].startWeek, 1);
assert.strictEqual(sharedOdd[0].endWeek, 8);
assert.strictEqual(sharedOdd[0].parity, WeekParity.Odd);
assert.strictEqual(sharedOdd[1].startWeek, 10);
assert.strictEqual(sharedOdd[1].endWeek, 16);
assert.strictEqual(sharedOdd[1].parity, WeekParity.Odd);

const withPeriodPrefix = parseWeekRange('(1-2节) 1-5周, 7-16周');
assert.strictEqual(withPeriodPrefix.length, 2);
assert.strictEqual(withPeriodPrefix[0].startWeek, 1);
assert.strictEqual(withPeriodPrefix[0].endWeek, 5);
assert.strictEqual(withPeriodPrefix[0].parity, WeekParity.Every);
assert.strictEqual(withPeriodPrefix[1].startWeek, 7);
assert.strictEqual(withPeriodPrefix[1].endWeek, 16);
assert.strictEqual(withPeriodPrefix[1].parity, WeekParity.Every);

// 4. fromKbList jxbsftkbj 自动补【调】且不重复叠加
const kbParsed = fromKbList([
  { kcmc: '信号与系统', xm: '邱杨', cdmc: '六教 M305', xqj: 1, jcs: '1-2', zcd: '1-5周, 7-16周', jxbsftkbj: 1 },
  { kcmc: '【调】高等数学', xm: '张三', cdmc: '一教 101', xqj: '2', jcs: '3-4', zcd: '6周', jxbsftkbj: '1' },
  { kcmc: '【Tune】大学英语', xm: '李四', cdmc: '三教 202', xqj: 3, jcs: '5-6', zcd: '8周', jxbsftkbj: '1' }
], 202601, periods);
assert.strictEqual(kbParsed.warnings.length, 0);
assert.strictEqual(kbParsed.items.length, 4);
assert.strictEqual(kbParsed.items[0].name, '【调】信号与系统');
assert.strictEqual(kbParsed.items[1].name, '【调】信号与系统');
assert.strictEqual(kbParsed.items[2].name, '【调】高等数学');
assert.strictEqual(kbParsed.items[3].name, '【Tune】大学英语');

// 5. ScheduleMerge.syncImportedTerm 调课同步清理旧排课并保留手动课与其他学期课
const makeItem = (id, name, weekday, sp, ep, sw, ew, term = 202601) => {
  const item = new ScheduleItem();
  item.id = id;
  item.name = name;
  item.weekday = weekday;
  item.startPeriod = sp;
  item.endPeriod = ep;
  item.startWeek = sw;
  item.endWeek = ew;
  item.weekParity = WeekParity.Every;
  item.startTime = '08:00';
  item.endTime = '09:40';
  item.term = term;
  return item;
};
const existing = [
  makeItem('old-sig', '信号与系统', 1, 1, 2, 1, 16, 202601),
  makeItem('manual-1', '自习研讨', 4, 7, 8, 1, 16, 202601),
  makeItem('other-term', '信号与系统', 1, 1, 2, 1, 16, 202502)
];
const incoming = parseSnapshot(JSON.stringify({
  kbList: [
    { kcmc: '信号与系统', xm: '邱杨', cdmc: '六教 M305', xqj: 1, jcs: '1-2', zcd: '1-5周, 7-16周', jxbsftkbj: '1' },
    { kcmc: '信号与系统', xm: '邱杨', cdmc: '六教 M305', xqj: 6, jcs: '1-2', zcd: '6周', jxbsftkbj: '1' }
  ]
}), 202601, periods).items;
const syncOutcome = ScheduleMerge.syncImportedTerm(existing, incoming, 202601);
assert.strictEqual(syncOutcome.error, '');
assert.strictEqual(syncOutcome.result.removed, 1);
assert.strictEqual(syncOutcome.result.added, 3);
assert.strictEqual(syncOutcome.items.some((i) => i.id === 'old-sig'), false);
assert.strictEqual(syncOutcome.items.some((i) => i.id === 'manual-1'), true);
assert.strictEqual(syncOutcome.items.some((i) => i.id === 'other-term'), true);
assert.ok(syncOutcome.result.describe().includes('清理 1'));

// 验证同名课改名加上【调】后同一槽位触发 updated
const renameOutcome = ScheduleMerge.syncImportedTerm(
  [makeItem('slot-1', '大学物理', 2, 3, 4, 1, 16, 202601)],
  [makeItem('', '【调】大学物理', 2, 3, 4, 1, 16, 202601)],
  202601
);
assert.strictEqual(renameOutcome.result.removed, 0);
assert.strictEqual(renameOutcome.result.updated, 1);
assert.strictEqual(renameOutcome.items[0].name, '【调】大学物理');
assert.strictEqual(renameOutcome.items[0].id, 'slot-1');

// 6. 正方双左侧列表格（时间段 | 节次 | 星期一 | ...）+ 调课变体 + 单节列表 + 反向保护
const { parsePeriodLabel } = require('../entry/src/main/ets/service/ZhengfangParser.ets');
const { stripTags } = require('../entry/src/main/ets/service/ZhengfangHtml.ets');

// 6.1 双左侧列表格中【调】信号与系统☆仅写周次，依赖 col 1 节次列解析成功
const twoColTableHtml = `
<table>
  <tr><th>时间段</th><th>节次</th><th>星期一</th><th>星期二</th></tr>
  <tr>
    <td rowspan="2">上午</td>
    <td>1-2</td>
    <td><u class='title showJxbtkjl'>【调】信号与系统☆</u><p>10周(调)</p><p>邱杨</p><p>六教 M305</p></td>
    <td></td>
  </tr>
  <tr>
    <td>3-4</td>
    <td></td>
    <td><u class='title showJxbtkjl'>【调】信号与系统☆</u><p>(3-4节)12周</p><p>邱杨</p><p>六教 M305</p></td>
  </tr>
</table>`;
const twoColParsed = parseSnapshot(twoColTableHtml, 202601, periods);
assert.strictEqual(twoColParsed.warnings.length, 0);
assert.strictEqual(twoColParsed.items.length, 2);
assert.strictEqual(twoColParsed.items[0].name, '【调】信号与系统☆');
assert.strictEqual(twoColParsed.items[0].weekday, 1);
assert.strictEqual(twoColParsed.items[0].startPeriod, 1);
assert.strictEqual(twoColParsed.items[0].endPeriod, 2);
assert.strictEqual(twoColParsed.items[0].startWeek, 10);
assert.strictEqual(twoColParsed.items[0].endWeek, 10);
assert.strictEqual(twoColParsed.items[0].weekParity, WeekParity.Every);
assert.strictEqual(twoColParsed.items[1].weekday, 2);
assert.strictEqual(twoColParsed.items[1].startPeriod, 3);
assert.strictEqual(twoColParsed.items[1].endPeriod, 4);
assert.strictEqual(twoColParsed.items[1].startWeek, 12);

// 6.2 stripTags 正确分隔 <u>...</u><p>(1-2节)10周</p>
const stripped = stripTags("<u class='title showJxbtkjl'>【调】信号与系统☆</u><p>(1-2节)10周</p>");
assert.strictEqual(stripped, '【调】信号与系统☆\n(1-2节)10周');

// 6.3 调课周次变体与节次兼容
const diWeek = parseWeekRange('第10周');
assert.strictEqual(diWeek.length, 1);
assert.strictEqual(diWeek[0].startWeek, 10);
assert.strictEqual(diWeek[0].endWeek, 10);
assert.strictEqual(diWeek[0].parity, WeekParity.Every);

const adjWeek = parseWeekRange('10周(调)');
assert.strictEqual(adjWeek.length, 1);
assert.strictEqual(adjWeek[0].startWeek, 10);
assert.strictEqual(adjWeek[0].parity, WeekParity.Every);

const spaceSep = parseWeekRange('1-5周 7-16周');
assert.strictEqual(spaceSep.length, 2);
assert.strictEqual(spaceSep[0].startWeek, 1);
assert.strictEqual(spaceSep[0].endWeek, 5);
assert.strictEqual(spaceSep[1].startWeek, 7);
assert.strictEqual(spaceSep[1].endWeek, 16);

const tildeMakeup = parseWeekRange('5~7周(单),10周(补)');
assert.strictEqual(tildeMakeup.length, 2);
assert.strictEqual(tildeMakeup[0].startWeek, 5);
assert.strictEqual(tildeMakeup[0].endWeek, 7);
assert.strictEqual(tildeMakeup[0].parity, WeekParity.Odd);
assert.strictEqual(tildeMakeup[1].startWeek, 10);
assert.strictEqual(tildeMakeup[1].endWeek, 10);
assert.strictEqual(tildeMakeup[1].parity, WeekParity.Every);

const barePeriodPrefix = parseWeekRange('1-2节 10周');
assert.strictEqual(barePeriodPrefix.length, 1);
assert.strictEqual(barePeriodPrefix[0].startWeek, 10);

const evenAndSingle = parseWeekRange('2-14周(双),15周');
assert.strictEqual(evenAndSingle.length, 2);
assert.strictEqual(evenAndSingle[0].parity, WeekParity.Even);
assert.strictEqual(evenAndSingle[1].startWeek, 15);
assert.strictEqual(evenAndSingle[1].parity, WeekParity.Every);

const tildePeriod = parsePeriodLabel('1~2节');
assert.ok(tildePeriod !== null);
assert.strictEqual(tildePeriod.startPeriod, 1);
assert.strictEqual(tildePeriod.endPeriod, 2);

const commaPeriod = parsePeriodLabel('1,2节');
assert.ok(commaPeriod !== null);
assert.strictEqual(commaPeriod.startPeriod, 1);
assert.strictEqual(commaPeriod.endPeriod, 2);

// 6.4 单节列表视图 id="jc_5-5"
const singlePeriodListHtml = `<tbody id="xq_5"><tr><td id="jc_5-5"></td><td><div class="timetable_con">` +
  `<span class="title">形式与政策</span><span>周数：第10周</span><span>教师：赵六</span><span>上课地点：一教 105</span>` +
  `</div></td></tr></tbody>`;
const singleListBlocks = extractListViewBlocks(singlePeriodListHtml);
assert.strictEqual(singleListBlocks.length, 1);
assert.strictEqual(singleListBlocks[0].periodText, '5');
const singleListParsed = fromListViewBlocks(singleListBlocks, 202601, periods);
assert.strictEqual(singleListParsed.warnings.length, 0);
assert.strictEqual(singleListParsed.items.length, 1);
assert.strictEqual(singleListParsed.items[0].startPeriod, 5);
assert.strictEqual(singleListParsed.items[0].endPeriod, 5);
assert.strictEqual(singleListParsed.items[0].startWeek, 10);

// 6.5 反向保护：课程代码与学时字符串不得误判为周次
assert.deepStrictEqual(parseWeekRange('(2026-2027-1)-B32211'), []);
assert.deepStrictEqual(parseWeekRange('理论:42,实践:3'), []);

console.log('正方课表单双周与列表地点空格解析测试通过');
