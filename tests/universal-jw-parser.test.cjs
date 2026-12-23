require('../tools/test-runtime.cjs');
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const {
  decodeSchoolIndexProtobuf,
  parseExtraDirectoryJson,
  mergeSchoolIndex,
  searchSchools,
  SchoolIndexEntry,
  SchoolAdapterEntry,
  SchoolAdapterCategory
} = require('../entry/src/main/ets/service/SchoolIndexService.ets');

const {
  JwSystemKind,
  getJwSystemLabel,
  detectJwSystem,
  parseJwAuto
} = require('../entry/src/main/ets/service/UniversalJwParser.ets');

const {
  parseWakeUpSchedule,
  exportWakeUpSchedule,
  parseIcsSchedule,
  exportIcsSchedule
} = require('../entry/src/main/ets/service/ScheduleExchangeService.ets');

const {
  Timetable,
  generatePeriodSlots,
  shouldUpgradePeriods
} = require('../entry/src/main/ets/service/Timetable.ets');

const {
  defaultPeriods,
  ScheduleItem,
  ScheduleOverride,
  ScheduleOverrideType,
  WeekParity
} = require('../entry/src/main/ets/model/Schedule.ets');

const root = path.resolve(__dirname, '..');

// =========================================================================
// 1. 离线 474 校 Protobuf 索引 + 补充目录解码、合并与搜索
// =========================================================================
const pbBytes = new Uint8Array(fs.readFileSync(path.join(root, 'entry/src/main/resources/rawfile/shiguang_school_index.pb')));
const extraJson = fs.readFileSync(path.join(root, 'entry/src/main/resources/rawfile/extra_schools_directory.json'), 'utf8');

const primary = decodeSchoolIndexProtobuf(pbBytes, false);
assert.ok(primary.schools.length >= 290, `pb schools=${primary.schools.length}`);
const extras = parseExtraDirectoryJson(extraJson);
assert.ok(extras.length > 50, `extra schools=${extras.length}`);

const merged = mergeSchoolIndex(primary, [], extras);
assert.ok(merged.schools.length >= 450, `merged schools=${merged.schools.length} 应 >= 450`);

const stuMed = searchSchools(merged, '汕头大学医学院', '');
assert.ok(
  stuMed.some((s) => s.adapters.some((a) => a.adapterName.includes('汕头大学医学院'))),
  '应能搜到汕头大学医学院适配器'
);

const zcst = searchSchools(merged, '珠海科技学院', '');
assert.ok(zcst.some((s) => s.name === '珠海科技学院'), '应能搜到珠海科技学院');

const pku = searchSchools(merged, '北京大学', '');
assert.ok(pku.some((s) => s.name === '北京大学'), '应能搜到北京大学');

// 验证 GENERAL_TOOL_01 / GENERAL_TOOL_02 被过滤且热更新优先
const hotfixSchool = new SchoolIndexEntry();
hotfixSchool.id = 'pku';
hotfixSchool.name = '北京大学';
hotfixSchool.initial = 'B';
const hfAdapter = new SchoolAdapterEntry();
hfAdapter.adapterId = 'HF_01';
hfAdapter.adapterName = '北大热更';
hfAdapter.category = SchoolAdapterCategory.BachelorAndAssociate;
hfAdapter.inlineScript = 'console.log(1)';
hotfixSchool.adapters = [hfAdapter];
const testDummy = new SchoolIndexEntry();
testDummy.id = 'TEST_ONLY';
testDummy.name = '占位测试校';
const dummyAdapter = new SchoolAdapterEntry();
dummyAdapter.adapterId = 'GENERAL_TOOL_01';
testDummy.adapters = [dummyAdapter];
const withHotfix = mergeSchoolIndex(merged, [hotfixSchool, testDummy], []);
const pkuHit = searchSchools(withHotfix, '北京大学', '');
assert.strictEqual(pkuHit[0].adapters[0].adapterId, 'HF_01');
assert.strictEqual(searchSchools(withHotfix, '占位测试校', '').length, 0);

// =========================================================================
// 2. 7 大教务 + 乘方 NTSS + AdapterScriptJson 解析
// =========================================================================
const periods12 = defaultPeriods();

// 2.1 乘方 NTSS：多 iframe 隔离 + 剥离 <script> 模板 + 13 节 businessHours + lay-tips <br> 多教室
const bh13 = Array.from({ length: 13 }, (_, idx) => {
  const startH = 8 + idx;
  return {
    jcdm: idx + 1,
    qssj: `${String(startH).padStart(2, '0')}:00`,
    jssj: `${String(startH).padStart(2, '0')}:45`
  };
});
const desktopTip = `<table class="kb-tips"><tr><th>事件类型：</th><td>上课任务</td></tr><tr><th>课程：</th><td>[101]首页月历幽灵课[理论课]</td></tr><tr><th>星期：</th><td>星期一</td></tr><tr><th>节次：</th><td>0102</td></tr><tr><th>上课周次：</th><td>1-16周</td></tr></table>`;
const weekTipMain = `<table class="kb-tips"><tr><th>类型：</th><td>上课任务[实验]</td></tr><tr><th>课程：</th><td>[203]分子生物学</td></tr><tr><th>星期：</th><td>星期三</td></tr><tr><th>节次：</th><td>第11-13节</td></tr><tr><th>上课周次：</th><td>12,14-16周</td></tr><tr><th>授课教师：</th><td>张三,张三,李四</td></tr><tr><th>教学场地：</th><td>413S实验室 [14,16周]<br>417S实验室 [12,15周]</td></tr></table>`;
const weekTipSkip = `<table class="kb-tips"><tr><th>类型：</th><td>考试安排</td></tr><tr><th>课程：</th><td>非上课任务</td></tr><tr><th>星期：</th><td>星期四</td></tr><tr><th>节次：</th><td>第01-02节</td></tr><tr><th>上课周次：</th><td>10周</td></tr></table>`;
const encodeAttr = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

const desktopFrame = `<html><body><div lay-tips="${encodeAttr(desktopTip)}">desktop</div></body></html>`;
const weekFrame = `<html><body>
<select id="zc"><option value="1">1</option><option value="20">20</option></select>
<script>var businessHours = $.parseJSON('${JSON.stringify(bh13)}'); var tpl='<div lay-tips="${encodeAttr(desktopTip)}"></div>';</script>
<div lay-tips="${encodeAttr(weekTipMain)}"></div>
<div lay-tips="${encodeAttr(weekTipSkip)}"></div>
</body></html>`;

const ntssHtmlResult = parseJwAuto(
  'https://jw.example.edu.cn/new/student/xsgrkb/week.page',
  `${desktopFrame}\n<!--__UTODO_FRAME__-->\n${weekFrame}`,
  202601,
  periods12
);
assert.strictEqual(ntssHtmlResult.detectedSystem, JwSystemKind.Ntss);
assert.strictEqual(getJwSystemLabel(ntssHtmlResult.detectedSystem), '乘方新教务（NTSS）');
assert.strictEqual(ntssHtmlResult.inferredPeriods.length, 13);
assert.strictEqual(ntssHtmlResult.inferredTotalWeeks, 20);
assert.strictEqual(shouldUpgradePeriods([], periods12, ntssHtmlResult.items, ntssHtmlResult.inferredPeriods), true);
// desktop 帧应被忽略；考试安排非上课任务应被跳过；413S(14,16) 与 417S(12,15) 应拆分
assert.ok(!ntssHtmlResult.items.some((i) => i.name.includes('首页月历幽灵课')));
assert.ok(!ntssHtmlResult.items.some((i) => i.name.includes('非上课任务')));
const room413 = ntssHtmlResult.items.filter((i) => i.location === '413S实验室');
const room417 = ntssHtmlResult.items.filter((i) => i.location === '417S实验室');
assert.ok(room413.length >= 1 && room413.every((i) => i.teacher === '张三,李四' && i.note === '实验' && i.endPeriod === 13));
assert.ok(room417.length >= 1 && room417.every((i) => i.name === '分子生物学'));

// 2.2 乘方 NTSS 仅首页帧时降级并给出提示
const ntssDesktopOnly = parseJwAuto('https://jw.example.edu.cn/new/desktop', desktopFrame, 202601, periods12);
assert.strictEqual(ntssDesktopOnly.detectedSystem, JwSystemKind.Ntss);
assert.strictEqual(ntssDesktopOnly.items.length, 1);
assert.strictEqual(ntssDesktopOnly.items[0].name, '首页月历幽灵课');
assert.strictEqual(ntssDesktopOnly.items[0].note, '理论课');
assert.ok(ntssDesktopOnly.warnings.some((w) => w.includes('个人课表')));

// 2.3 乘方 NTSS getCalendarWeekDatas JSON（jxcdmc2 拆分、teaxms 去重、jxhjmc 写 note）
const ntssJson = JSON.stringify({
  data: [
    {
      kcmc: '[301]临床技能实训',
      xq: 2,
      ps: 3,
      pe: 4,
      zc: '1,2,3,4',
      teaxms: '王五,王五,赵六',
      jxhjmc: '实验课',
      jxcdmc: 'A101,B202',
      jxcdmc2: 'A101-1,A101-2,B202-3,B202-4'
    }
  ]
});
const ntssJsonRes = parseJwAuto('', ntssJson, 202601, periods12);
assert.strictEqual(ntssJsonRes.detectedSystem, JwSystemKind.Ntss);
assert.strictEqual(ntssJsonRes.items.length, 2);
assert.strictEqual(ntssJsonRes.items[0].teacher, '王五,赵六');
assert.strictEqual(ntssJsonRes.items[0].note, '实验课');
assert.strictEqual(ntssJsonRes.items[0].location, 'A101');
assert.strictEqual(ntssJsonRes.items[0].startWeek, 1);
assert.strictEqual(ntssJsonRes.items[0].endWeek, 2);
assert.strictEqual(ntssJsonRes.items[1].location, 'B202');
assert.strictEqual(ntssJsonRes.items[1].startWeek, 3);
assert.strictEqual(ntssJsonRes.items[1].endWeek, 4);

// 2.4 树维 / EAMS (TaskActivity)
const shuweiHtml = `
<script>
var activity = new TaskActivity("t1","陈老师","c1","高等数学(MATH1001)","r1","一教101","01111000000000000");
index = 0 * unitCount + 0;
index = 0 * unitCount + 1;
</script>`;
const shuweiRes = parseJwAuto('https://eams.example.edu.cn/eams/courseTableForStd.action', shuweiHtml, 202601, periods12);
assert.strictEqual(shuweiRes.detectedSystem, JwSystemKind.ShuweiEams);
assert.strictEqual(shuweiRes.items.length, 1);
assert.strictEqual(shuweiRes.items[0].name, '高等数学');
assert.strictEqual(shuweiRes.items[0].weekday, 1);
assert.strictEqual(shuweiRes.items[0].startPeriod, 1);
assert.strictEqual(shuweiRes.items[0].endPeriod, 2);
assert.strictEqual(shuweiRes.items[0].startWeek, 1);
assert.strictEqual(shuweiRes.items[0].endWeek, 4);

// 2.5 强智教务 (/jsxsd/ kbcontent + 跨大节去重)
const qzBlock = `<div class="kbcontent">数据结构<br><font title="老师">周老师</font><br><font title="周次(节次)">1-16(周)[01-04节]</font><br><font title="教室">明德201</font></div>`;
const qiangzhiHtml = `<table id="kbtable">
<tr><th>节次</th><th>星期一</th><th>星期二</th></tr>
<tr><td>第一大节</td><td>${qzBlock}</td><td></td></tr>
<tr><td>第二大节</td><td>${qzBlock}</td><td></td></tr>
</table>`;
const qzRes = parseJwAuto('https://jw.example.edu.cn/jsxsd/xskb/xskb_list.do', qiangzhiHtml, 202601, periods12);
assert.strictEqual(qzRes.detectedSystem, JwSystemKind.Qiangzhi);
assert.strictEqual(qzRes.items.length, 1);
assert.strictEqual(qzRes.items[0].startPeriod, 1);
assert.strictEqual(qzRes.items[0].endPeriod, 4);
assert.strictEqual(qzRes.items[0].teacher, '周老师');

// 2.6 URP JSON
const urpJson = JSON.stringify({
  dateList: [{
    selectCourseList: [{
      courseName: '计算机网络',
      attendClassTeacher: '吴老师*',
      unit: 3.5,
      timeAndPlaceList: [{
        classDay: 4,
        classSessions: 5,
        continuingSession: 2,
        teachingBuildingName: '信息楼',
        classroomName: '302',
        classWeek: '11110000'
      }]
    }]
  }]
});
const urpRes = parseJwAuto('', urpJson, 202601, periods12);
assert.strictEqual(urpRes.detectedSystem, JwSystemKind.Urp);
assert.strictEqual(urpRes.items.length, 1);
assert.strictEqual(urpRes.items[0].teacher, '吴老师');
assert.strictEqual(urpRes.items[0].location, '信息楼 302');
assert.strictEqual(urpRes.items[0].credit, 3.5);
assert.strictEqual(urpRes.items[0].startPeriod, 5);
assert.strictEqual(urpRes.items[0].endPeriod, 6);

// 2.7 金智 / ehall JSON
const jinzhiJson = JSON.stringify({
  datas: {
    cxxszhxqkb: {
      rows: [{
        KCM: '操作系统',
        SKXQ: 5,
        KSJC: 3,
        JSJC: 4,
        SKJS: '刘老师',
        JASMC: '格物105',
        SKZC: '10101010'
      }]
    }
  }
});
const jzRes = parseJwAuto('', jinzhiJson, 202601, periods12);
assert.strictEqual(jzRes.detectedSystem, JwSystemKind.JinzhiEhall);
assert.strictEqual(jzRes.items.length, 1);
assert.strictEqual(jzRes.items[0].weekParity, WeekParity.Odd);
assert.strictEqual(jzRes.items[0].startWeek, 1);
assert.strictEqual(jzRes.items[0].endWeek, 7);

// 2.8 青果 / Kingosoft HTML
const kingoHtml = `<!-- kingosoft --><table><tr><td>节次</td><td>星期一</td><td>星期二</td></tr><tr><td>第1-2节</td><td>离散数学<br>孙老师<br>1-16[1-2节]<br>至善401</td><td></td></tr></table>`;
const kingoRes = parseJwAuto('https://jw.example.edu.cn/ZNPK/KBFB_LessonSel.aspx', kingoHtml, 202601, periods12);
assert.strictEqual(kingoRes.detectedSystem, JwSystemKind.Kingosoft);
assert.strictEqual(kingoRes.items.length, 1);
assert.strictEqual(kingoRes.items[0].name, '离散数学');

// 2.9 AdapterScriptJson
const adapterJson = JSON.stringify({
  startDate: '2026-09-07',
  totalWeeks: 18,
  timeSlots: [
    { number: 1, startTime: '08:00', endTime: '08:45' },
    { number: 2, startTime: '08:55', endTime: '09:40' }
  ],
  courses: [{
    name: '软件工程',
    day: 2,
    sections: [1, 2],
    weeks: [1, 2, 3, 4],
    teacher: '林老师',
    position: '弘毅202',
    color: '#2E74BA',
    credit: 2.0,
    note: '必修'
  }]
});
const adapterRes = parseJwAuto('', adapterJson, 202601, periods12);
assert.strictEqual(adapterRes.detectedSystem, JwSystemKind.AdapterScriptJson);
assert.strictEqual(adapterRes.inferredTermStartDate, '2026-09-07');
assert.strictEqual(adapterRes.inferredTotalWeeks, 18);
assert.strictEqual(adapterRes.items.length, 1);
assert.strictEqual(adapterRes.items[0].customColor, '#2E74BA');
assert.strictEqual(adapterRes.items[0].note, '必修');

// =========================================================================
// 3. WakeUp / ICS 往返编解码 + 一键作息生成 + ScheduleOverride 调休/改课/停课
// =========================================================================
const genSlots = generatePeriodSlots(4, 4, 2, 45, 10);
assert.strictEqual(genSlots.length, 10);
assert.strictEqual(Timetable.validatePeriods(genSlots), '');
assert.strictEqual(genSlots[0].startTime, '08:00');
assert.strictEqual(genSlots[0].endTime, '08:45');

// WakeUp 往返
const baseCourse1 = Object.assign(new ScheduleItem(), {
  id: 'c-mon',
  name: '编译原理',
  teacher: '张老师',
  location: '明德101',
  weekday: 1,
  startPeriod: 1,
  endPeriod: 2,
  startWeek: 1,
  endWeek: 16,
  weekParity: WeekParity.Every,
  startTime: '08:00',
  endTime: '09:40',
  term: 202601,
  customColor: '#2E74BA',
  credit: 3,
  note: '核心课'
});
const baseCourse2 = Object.assign(new ScheduleItem(), {
  id: 'c-fri',
  name: '体育',
  teacher: '李老师',
  location: '操场',
  weekday: 5,
  startPeriod: 5,
  endPeriod: 6,
  startWeek: 1,
  endWeek: 16,
  weekParity: WeekParity.Every,
  startTime: '14:00',
  endTime: '15:40',
  term: 202601
});

const wakeUpText = exportWakeUpSchedule([baseCourse1, baseCourse2], genSlots, '2026-09-07', '秋季课表', 16);
const wakeUpParsed = parseWakeUpSchedule(wakeUpText, 202601, genSlots);
assert.strictEqual(wakeUpParsed.tableName, '秋季课表');
assert.strictEqual(wakeUpParsed.termStartDate, '2026-09-07');
assert.strictEqual(wakeUpParsed.totalWeeks, 16);
assert.strictEqual(wakeUpParsed.items.length, 2);
assert.strictEqual(wakeUpParsed.items[0].name, '编译原理');
assert.strictEqual(wakeUpParsed.items[0].customColor, '#2E74BA');
assert.strictEqual(wakeUpParsed.items[0].credit, 3);
assert.strictEqual(wakeUpParsed.items[0].note, '核心课');

// ScheduleOverride：停课 + 改课 + 调休
const ovCancel = Object.assign(new ScheduleOverride(), {
  id: 'ov1',
  type: ScheduleOverrideType.CancelCourse,
  date: '2026-09-07',
  scheduleItemId: 'c-mon'
});
const ovModify = Object.assign(new ScheduleOverride(), {
  id: 'ov2',
  type: ScheduleOverrideType.ModifyCourse,
  date: '2026-09-14',
  scheduleItemId: 'c-mon',
  newLocation: '新实验楼505',
  newTeacher: '代课王老师',
  newStartPeriod: 3,
  newEndPeriod: 4
});
const ovSwap = Object.assign(new ScheduleOverride(), {
  id: 'ov3',
  type: ScheduleOverrideType.SwapWeekday,
  date: '2026-09-21',
  targetWeekday: 5
});

// 第 1 周周一（2026-09-07）被停课
assert.strictEqual(Timetable.sessionsForDate([baseCourse1, baseCourse2], genSlots, new Date(2026, 8, 7), '2026-09-07', 202601, [ovCancel]).length, 0);
assert.strictEqual(Timetable.weekClasses([baseCourse1, baseCourse2], genSlots, 1, 1, 202601, [ovCancel], '2026-09-07').length, 0);

// 第 2 周周一（2026-09-14）被修改地点/教师/节次
const modSessions = Timetable.sessionsForDate([baseCourse1, baseCourse2], genSlots, new Date(2026, 8, 14), '2026-09-07', 202601, [ovModify]);
assert.strictEqual(modSessions.length, 1);
assert.strictEqual(modSessions[0].location, '新实验楼505');
assert.strictEqual(modSessions[0].teacher, '代课王老师');
assert.strictEqual(modSessions[0].startTime, genSlots[2].startTime);
assert.strictEqual(modSessions[0].endTime, genSlots[3].endTime);

// 第 3 周周一（2026-09-21）调休按周五课表上课
const swapClasses = Timetable.weekClasses([baseCourse1, baseCourse2], genSlots, 3, 1, 202601, [ovSwap], '2026-09-07');
assert.strictEqual(swapClasses.length, 1);
assert.strictEqual(swapClasses[0].name, '体育');

// ICS 导出（包含 ScheduleOverride）与导入往返
const icsText = exportIcsSchedule([baseCourse1], genSlots, '2026-09-07', [ovCancel], 4, '测试课表');
assert.ok(icsText.includes('BEGIN:VCALENDAR'));
assert.ok(!icsText.includes('DTSTART;TZID=Asia/Shanghai:20260907'), '2026-09-07 停课后不应出现在 ICS');
assert.ok(icsText.includes('DTSTART;TZID=Asia/Shanghai:20260914T080000'));

const icsSample = [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  'BEGIN:VEVENT',
  'SUMMARY:线性代数',
  'LOCATION:至善202',
  'DESCRIPTION:教师：陈老师',
  'DTSTART;TZID=Asia/Shanghai:20260907T080000',
  'DTEND;TZID=Asia/Shanghai:20260907T094000',
  'RRULE:FREQ=WEEKLY;COUNT=4',
  'END:VEVENT',
  'END:VCALENDAR'
].join('\r\n');
const icsParsed = parseIcsSchedule(icsSample, 202601, genSlots, '2026-09-07');
assert.strictEqual(icsParsed.inferredTermStartDate, '2026-09-07');
assert.strictEqual(icsParsed.items.length, 1);
assert.strictEqual(icsParsed.items[0].name, '线性代数');
assert.strictEqual(icsParsed.items[0].teacher, '陈老师');
assert.strictEqual(icsParsed.items[0].location, '至善202');
assert.strictEqual(icsParsed.items[0].startWeek, 1);
assert.strictEqual(icsParsed.items[0].endWeek, 4);
assert.strictEqual(icsParsed.items[0].startPeriod, 1);
assert.strictEqual(icsParsed.items[0].endPeriod, 2);

console.log('474校离线索引、7大教务+NTSS解析、WakeUp/ICS编解码与调休规则测试通过');
