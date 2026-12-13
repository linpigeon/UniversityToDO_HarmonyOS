require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const { buildCourseTimeline, compactText } = require('../entry/src/main/ets/service/CourseTimeline.ets');
const { ClassSession } = require('../entry/src/main/ets/model/Schedule.ets');
const { AppSettings } = require('../entry/src/main/ets/model/AppSettings.ets');

function visualUnits(text) {
  let units = 0;
  for (const ch of text) {
    units += ch.codePointAt(0) <= 0x7f ? 0.5 : 1;
  }
  return units;
}

function session(start = '08:00', end = '09:40', name = '测试课程', location = 'A101', teacher = '') {
  const value = new ClassSession();
  value.scheduleItemId = 'class-1';
  value.name = name;
  value.teacher = teacher;
  value.location = location;
  value.date = '2026-11-25';
  value.startTime = start;
  value.endTime = end;
  return value;
}

const classes = [session()];
const at = (hour, minute) => new Date(2026, 10, 25, hour, minute).getTime();

// 1. 课前窗口边界：提前 30 分钟进入 upcoming，提前 31 分钟返回 null
assert.strictEqual(buildCourseTimeline(classes, at(7, 29)), null);
const upcoming = buildCourseTimeline(classes, at(7, 30));
assert.ok(upcoming !== null);
assert.strictEqual(upcoming.phase, 'upcoming');
assert.strictEqual(upcoming.timerMs, 1800000);
assert.strictEqual(upcoming.countdown, true);
assert.strictEqual(upcoming.keepSeconds, 0);
assert.ok(upcoming.contentText.includes('${placeholder.timer}'));

// 2. 课中阶段
const current = buildCourseTimeline(classes, at(8, 20));
assert.strictEqual(current.phase, 'current');
assert.strictEqual(current.timerMs, 1200000);
assert.ok(current.progress > 19 && current.progress < 21);
assert.ok(current.detail.includes('08:00–09:40'));
assert.ok(current.contentText.includes('${placeholder.timer}'));

// 3. 课后窗口边界：下课后 5 分钟进入 after，下课后 6 分钟返回 null
const after = buildCourseTimeline(classes, at(9, 45));
assert.ok(after !== null);
assert.strictEqual(after.phase, 'after');
assert.strictEqual(after.progress, 100);
assert.strictEqual(after.keepSeconds, 300);
assert.strictEqual(buildCourseTimeline(classes, at(9, 46)), null);

// 4. 课间优先逻辑
const breakTimeline = buildCourseTimeline([session('08:00', '09:40'), session('09:50', '11:30')], at(9, 45));
assert.strictEqual(breakTimeline.phase, 'upcoming');
assert.strictEqual(breakTimeline.timerMs, 300000);
const longBreakTimeline = buildCourseTimeline([session('08:00', '09:40'), session('10:10', '11:50')], at(9, 45));
assert.strictEqual(longBreakTimeline.phase, 'after');

// 5. 胶囊副文本与长文本截断
const longCourse = session('08:00', '09:40', '中国近现代史纲要专题研讨课', '公共教学一楼 1203 教室');
const longTimeline = buildCourseTimeline([longCourse], at(8, 10));
assert.ok(visualUnits(longTimeline.capsuleContent) <= 6);
assert.ok(!longTimeline.capsuleContent.includes('08:00'));
assert.ok(longTimeline.capsuleContent.endsWith('…'));
assert.ok(visualUnits(longTimeline.shortName) <= 10);
assert.ok(visualUnits(longTimeline.spaceText) <= 6);
assert.strictEqual(compactText('Signal Lab', 6), 'Signal Lab');

// 6. Cross-midnight preview session (23:22 - 00:12) at 23:40 and 00:05 next day
const midnightSession = session('23:22', '00:12');
const lateNight = buildCourseTimeline([midnightSession], at(23, 40));
assert.ok(lateNight !== null);
assert.strictEqual(lateNight.phase, 'current');
assert.ok(lateNight.progress > 35 && lateNight.progress < 37);
const earlyMorning = buildCourseTimeline([midnightSession], new Date(2026, 10, 26, 0, 5).getTime());
assert.ok(earlyMorning !== null);
assert.strictEqual(earlyMorning.phase, 'current');
assert.ok(earlyMorning.progress > 85 && earlyMorning.progress < 87);
const afterMidnight = buildCourseTimeline([midnightSession], new Date(2026, 10, 26, 0, 15).getTime());
assert.ok(afterMidnight !== null);
assert.strictEqual(afterMidnight.phase, 'after');

assert.strictEqual(new AppSettings().courseLiveViewEnabled, true);
assert.strictEqual(AppSettings.from({ courseLiveViewEnabled: false }).courseLiveViewEnabled, false);

const calls = [];
const liveViewManager = {
  LayoutType: { LAYOUT_TYPE_PROGRESS: 3, LAYOUT_TYPE_FLIGHT: 5 },
  LineType: { LINE_TYPE_DOTTED_LINE: 0, LINE_TYPE_NORMAL_SOLID_LINE: 1, LINE_TYPE_THICK_SOLID_LINE: 2 },
  IndicatorType: { INDICATOR_TYPE_UNDISPLAYED: 0, INDICATOR_TYPE_UP: 1, INDICATOR_TYPE_OVERLAY: 2 },
  FlightLayoutStyle: { STYLE_FLIGHT_EMPHASIS: 0, STYLE_FLIGHT_BALANCE: 1 },
  SpaceType: { SPACE_TYPE_ICON: 0, SPACE_TYPE_TEXT: 1 },
  CapsuleType: { CAPSULE_TYPE_TEXT: 1, CAPSULE_TYPE_TIMER: 2 },
  LifeCycleMode: { STOP_BY_APP: 0 },
  isLiveViewEnabled: async () => true,
  startLiveView: async (view) => { calls.push(['start', view]); return { resultCode: 0, message: '' }; },
  updateLiveView: async (view) => { calls.push(['update', view]); return { resultCode: 0, message: '' }; },
  stopLiveView: async (view) => { calls.push(['stop', view]); return { resultCode: 0, message: '' }; }
};
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.LiveViewKit') return { liveViewManager };
  if (name === '@kit.AbilityKit') return { wantAgent: {
    OperationType: { START_ABILITIES: 1 },
    WantAgentFlags: { UPDATE_PRESENT_FLAG: 1 },
    getWantAgent: async () => ({})
  } };
  if (name.startsWith('@kit.')) return {};
  return original.call(this, name, ...args);
};

const { CourseLiveViewService } = require('../entry/src/main/ets/service/CourseLiveViewService.ets');
(async () => {
  const service = new CourseLiveViewService();

  // upcoming 阶段：LAYOUT_TYPE_FLIGHT、timer、无 textColor、isMute === true
  assert.strictEqual(await service.synchronize(upcoming), '');
  const upcomingCall = calls.at(-1);
  assert.strictEqual(upcomingCall[0], 'start');
  const upcomingView = upcomingCall[1];
  assert.strictEqual(upcomingView.event, 'SCHEDULE');
  assert.strictEqual(upcomingView.isMute, true);
  assert.deepStrictEqual(upcomingView.timer, { time: 1800000, isCountdown: true, isPaused: false });
  assert.ok(upcomingView.liveViewData.primary.content[0].text.includes('${placeholder.timer}'));
  assert.strictEqual(upcomingView.liveViewData.primary.content[0].textColor, undefined);
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.layoutType, 5);
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.firstTitle, '08:00');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.lastTitle, '09:40');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.spaceText, 'A101');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.additionalText, undefined);
  assert.strictEqual('additionalText' in upcomingView.liveViewData.primary.layoutData, false);
  assert.strictEqual(upcomingView.liveViewData.capsule.icon, 'course_capsule.png');

  // 首次进入真实 current：isMute === false、LAYOUT_TYPE_PROGRESS、indicatorIcon & nodeIcons
  assert.strictEqual(await service.synchronize(current), '');
  const created = calls.at(-1)[1];
  assert.strictEqual(calls.at(-1)[0], 'update');
  assert.strictEqual(created.event, 'SCHEDULE');
  assert.strictEqual(created.isMute, false);
  assert.ok(created.sequence > 0);
  assert.deepStrictEqual(created.timer, { time: 1200000, isCountdown: false, isPaused: false });
  assert.ok(created.liveViewData.primary.content[0].text.includes('${placeholder.timer}'));
  assert.strictEqual(created.liveViewData.primary.content[0].textColor, undefined);
  assert.strictEqual(created.liveViewData.primary.layoutData.layoutType, 3);
  assert.strictEqual(created.liveViewData.primary.layoutData.lineType, 1);
  assert.strictEqual(created.liveViewData.primary.layoutData.indicatorType, 2);
  assert.strictEqual(created.liveViewData.primary.layoutData.indicatorIcon, 'course_indicator.png');
  assert.deepStrictEqual(created.liveViewData.primary.layoutData.nodeIcons, ['course_start.png', 'course_end.png']);
  assert.strictEqual(created.liveViewData.capsule.type, 2);
  assert.strictEqual(created.liveViewData.capsule.status, 1);
  assert.strictEqual(created.liveViewData.capsule.icon, 'course_capsule.png');
  assert.strictEqual(created.liveViewData.capsule.time, 1200000);
  assert.strictEqual(created.liveViewData.capsule.content, '测试课程');

  // 同节课同阶段 60s 定时刷新：必须 isMute === true
  assert.strictEqual(await service.synchronize(current), '');
  const refreshed = calls.at(-1)[1];
  assert.strictEqual(calls.at(-1)[0], 'update');
  assert.strictEqual(refreshed.isMute, true);

  // 正常下课 after：keepTime === 300、capsule.status === -1、timer === undefined、isMute === true
  assert.strictEqual(await service.synchronize(after), '');
  const stopped = calls.at(-1)[1];
  assert.strictEqual(calls.at(-1)[0], 'stop');
  assert.strictEqual(stopped.liveViewData.primary.keepTime, 300);
  assert.strictEqual(stopped.liveViewData.primary.title, '已下课 · 测试课程');
  assert.strictEqual(stopped.liveViewData.capsule.status, -1);
  assert.strictEqual(stopped.timer, undefined);
  assert.strictEqual(stopped.isMute, true);
  assert.ok(stopped.sequence > created.sequence);

  // 重复 after 去重
  const countAfterFirstStop = calls.length;
  assert.strictEqual(await service.synchronize(after), '');
  assert.strictEqual(calls.length, countAfterFirstStop);

  // 预览模式 probe=true 即使首次进入 current 也必须 isMute === true
  liveViewManager.isLiveViewEnabled = async () => false;
  assert.strictEqual(await service.synchronize(current, true), '');
  assert.strictEqual(calls.at(-1)[0], 'start');
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // 主动 forceStop() 立即消失：keepTime === 0、capsule.status === -1、isMute === true
  assert.strictEqual(await service.forceStop(), '');
  assert.strictEqual(calls.at(-1)[0], 'stop');
  assert.strictEqual(calls.at(-1)[1].liveViewData.primary.keepTime, 0);
  assert.strictEqual(calls.at(-1)[1].liveViewData.capsule.status, -1);
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // synchronize(null) 立即消失验证
  assert.strictEqual(await service.synchronize(current, true), '');
  assert.strictEqual(await service.synchronize(null, true), '');
  assert.strictEqual(calls.at(-1)[0], 'stop');
  assert.strictEqual(calls.at(-1)[1].liveViewData.primary.keepTime, 0);
  assert.strictEqual(calls.at(-1)[1].liveViewData.capsule.status, -1);
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // 1003500009 降级重建测试（首次真正进入 current，isMute === false）
  liveViewManager.isLiveViewEnabled = async () => true;
  assert.strictEqual(await service.synchronize(current), '');
  assert.strictEqual(calls.at(-1)[0], 'start');
  assert.strictEqual(calls.at(-1)[1].isMute, false);
  liveViewManager.updateLiveView = async () => { const err = new Error('gone'); err.code = 1003500009; throw err; };
  const callsBeforeFallback = calls.length;
  assert.strictEqual(await service.synchronize(current), '');
  assert.strictEqual(calls.length, callsBeforeFallback + 1);
  assert.strictEqual(calls.at(-1)[0], 'start');
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // 有授课教师的 upcoming 阶段应附加 additionalText
  const teacherService = new CourseLiveViewService();
  const upcomingWithTeacher = buildCourseTimeline([session('08:00', '09:40', '信号与系统', '六教 M206', '邱杨')], at(7, 45));
  assert.ok(upcomingWithTeacher !== null);
  assert.strictEqual(upcomingWithTeacher.teacherText, '授课教师：邱杨');
  assert.strictEqual(await teacherService.synchronize(upcomingWithTeacher, true), '');
  assert.strictEqual(calls.at(-1)[1].liveViewData.primary.layoutData.additionalText, '授课教师：邱杨');

  console.log('课程时间线、递增版本、静默防骚扰与实况窗生命周期测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
