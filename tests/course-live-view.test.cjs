require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const {
  buildCourseTimeline,
  compactText,
  nextLiveViewTransitionDelayMs
} = require('../entry/src/main/ets/service/CourseTimeline.ets');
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

// 1. 课前窗口边界：提前 30 分钟进入 upcoming，提前 31 分钟返回 null；支持自定义窗口
assert.strictEqual(buildCourseTimeline(classes, at(7, 29)), null);
const customUpcoming = buildCourseTimeline(classes, at(7, 15), 45);
assert.ok(customUpcoming !== null);
assert.strictEqual(customUpcoming.phase, 'upcoming');
assert.strictEqual(customUpcoming.timerMs, 2700000);
assert.strictEqual(buildCourseTimeline(classes, at(7, 14), 45), null);

const upcoming = buildCourseTimeline(classes, at(7, 30));
assert.ok(upcoming !== null);
assert.strictEqual(upcoming.phase, 'upcoming');
assert.strictEqual(upcoming.title, '测试课程');
assert.strictEqual(upcoming.accentColor, '#FF0A59F7');
assert.strictEqual(upcoming.externalBgColor, '#F1F5FF');
assert.strictEqual(upcoming.extensionText, '即将上课');
assert.strictEqual(upcoming.spaceText, '100分钟');
assert.strictEqual(upcoming.timerMs, 1800000);
assert.strictEqual(upcoming.countdown, true);
assert.strictEqual(upcoming.keepSeconds, 0);
assert.ok(upcoming.contentText.includes('${placeholder.timer}'));

// 2. 课中阶段：改用距下课倒计时 + 翡翠绿配色
const current = buildCourseTimeline(classes, at(8, 20));
assert.strictEqual(current.phase, 'current');
assert.strictEqual(current.title, '测试课程');
assert.strictEqual(current.accentColor, '#FF0B8A5E');
assert.strictEqual(current.externalBgColor, '#EEF8F4');
assert.strictEqual(current.extensionText, '08:00-09:40');
assert.strictEqual(current.timerMs, 4800000);
assert.strictEqual(current.countdown, true);
assert.ok(current.progress > 19 && current.progress < 21);
assert.ok(current.detail.includes('距下课'));
assert.ok(current.contentText.includes('距下课 ${placeholder.timer}'));

// 3. 课后窗口边界：下课后 5 分钟进入 after，下课后 6 分钟返回 null
const after = buildCourseTimeline(classes, at(9, 45));
assert.ok(after !== null);
assert.strictEqual(after.phase, 'after');
assert.strictEqual(after.title, '已下课 · 测试课程');
assert.strictEqual(after.extensionText, '已下课');
assert.strictEqual(after.progress, 100);
assert.strictEqual(after.keepSeconds, 300);
assert.strictEqual(buildCourseTimeline(classes, at(9, 46)), null);

// 4. 课间优先逻辑 & after 态下节课预告
const breakTimeline = buildCourseTimeline([session('08:00', '09:40'), session('09:50', '11:30')], at(9, 45));
assert.strictEqual(breakTimeline.phase, 'upcoming');
assert.strictEqual(breakTimeline.timerMs, 300000);
const longBreakTimeline = buildCourseTimeline(
  [session('08:00', '09:40'), session('10:10', '11:50', '高等数学', '二教 301')],
  at(9, 45)
);
assert.strictEqual(longBreakTimeline.phase, 'after');
assert.strictEqual(longBreakTimeline.extensionText, '下节 10:10');
assert.strictEqual(longBreakTimeline.contentHighlight, '10:10');
assert.ok(longBreakTimeline.contentText.includes('高等数学'));

// 5. 胶囊副文本与长文本截断
const longCourse = session('08:00', '09:40', '中国近现代史纲要专题研讨课', '公共教学一楼 1203 教室');
const longTimeline = buildCourseTimeline([longCourse], at(8, 10));
assert.ok(visualUnits(longTimeline.capsuleContent) <= 4);
assert.ok(!longTimeline.capsuleContent.includes('08:00'));
assert.ok(longTimeline.capsuleContent.endsWith('…'));
assert.ok(visualUnits(longTimeline.shortName) <= 12);
assert.ok(visualUnits(longTimeline.spaceText) <= 6);
assert.strictEqual(compactText('Signal Lab', 6), 'Signal Lab');

// 6. 精确边界调度函数 nextLiveViewTransitionDelayMs
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(7, 10), 30), 20 * 60000);
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(7, 45), 30), 15 * 60000);
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(8, 20), 30), 120000);
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(9, 39), 30), 60000);
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(9, 42), 30), 3 * 60000);
assert.strictEqual(nextLiveViewTransitionDelayMs(classes, at(9, 46), 30), 0);

// 7. Cross-midnight preview session (23:22 - 00:12) at 23:40 and 00:05 next day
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
let activeSnapshot = null;
const liveViewManager = {
  LayoutType: { LAYOUT_TYPE_PROGRESS: 3, LAYOUT_TYPE_FLIGHT: 5 },
  LineType: { LINE_TYPE_DOTTED_LINE: 0, LINE_TYPE_NORMAL_SOLID_LINE: 1, LINE_TYPE_THICK_SOLID_LINE: 2 },
  IndicatorType: { INDICATOR_TYPE_UNDISPLAYED: 0, INDICATOR_TYPE_UP: 1, INDICATOR_TYPE_OVERLAY: 2 },
  FlightLayoutStyle: { STYLE_FLIGHT_EMPHASIS: 0, STYLE_FLIGHT_BALANCE: 1 },
  SpaceType: { SPACE_TYPE_ICON: 0, SPACE_TYPE_TEXT: 1 },
  ExtensionType: { EXTENSION_TYPE_DEFAULT: 0, EXTENSION_TYPE_CAPSULE_TEXT: 2 },
  CapsuleType: { CAPSULE_TYPE_TEXT: 1, CAPSULE_TYPE_TIMER: 2 },
  LifeCycleMode: { STOP_BY_APP: 0 },
  isLiveViewEnabled: async () => true,
  getActiveLiveView: async () => {
    if (!activeSnapshot) {
      const err = new Error('not found');
      err.code = 1003500009;
      throw err;
    }
    return activeSnapshot;
  },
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

function assertUniformRichTextColor(parts, expectedColor) {
  const colors = parts.filter((part) => part.textColor !== undefined).map((part) => part.textColor);
  assert.ok(colors.length > 0);
  assert.ok(colors.every((color) => color === expectedColor));
}

(async () => {
  const service = new CourseLiveViewService();

  // upcoming 阶段：LAYOUT_TYPE_FLIGHT、RichText 高亮单色、右上角胶囊、external、isMute === true
  assert.strictEqual(await service.synchronize(upcoming), '');
  const upcomingCall = calls.at(-1);
  assert.strictEqual(upcomingCall[0], 'start');
  const upcomingView = upcomingCall[1];
  assert.strictEqual(upcomingView.event, 'SCHEDULE');
  assert.strictEqual(upcomingView.isMute, true);
  assert.deepStrictEqual(upcomingView.timer, { time: 1800000, isCountdown: true, isPaused: false });
  assert.strictEqual(upcomingView.liveViewData.primary.title, '测试课程');
  assertUniformRichTextColor(upcomingView.liveViewData.primary.content, '#FF0A59F7');
  assert.strictEqual(upcomingView.liveViewData.primary.extensionData.type, 2);
  assert.strictEqual(upcomingView.liveViewData.primary.extensionData.text, '即将上课');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.layoutType, 5);
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.firstTitle, '08:00');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.lastTitle, '09:40');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.spaceText, '100分钟');
  assert.strictEqual(upcomingView.liveViewData.primary.layoutData.additionalText, 'A101');
  assert.strictEqual(upcomingView.liveViewData.capsule.icon, 'course_capsule.png');
  assert.strictEqual(upcomingView.liveViewData.capsule.backgroundColor, '#FF0A59F7');
  assert.strictEqual(upcomingView.liveViewData.capsule.isContentDisplayed, true);
  assert.strictEqual(upcomingView.liveViewData.external.backgroundColor, '#F1F5FF');

  // 无地点无教师时 additionalText 不应出现
  const bareService = new CourseLiveViewService();
  const bareUpcoming = buildCourseTimeline([session('08:00', '09:40', '测试课程', '', '')], at(7, 45));
  assert.strictEqual(await bareService.synchronize(bareUpcoming, true), '');
  assert.strictEqual('additionalText' in calls.at(-1)[1].liveViewData.primary.layoutData, false);

  // 首次进入真实 current：isMute === false、LINE_TYPE_THICK_SOLID_LINE、倒计时至下课、#FF0B8A5E
  assert.strictEqual(await service.synchronize(current), '');
  const created = calls.at(-1)[1];
  assert.strictEqual(calls.at(-1)[0], 'update');
  assert.strictEqual(created.event, 'SCHEDULE');
  assert.strictEqual(created.isMute, false);
  assert.ok(created.sequence > 0);
  assert.deepStrictEqual(created.timer, { time: 4800000, isCountdown: true, isPaused: false });
  assertUniformRichTextColor(created.liveViewData.primary.content, '#FF0B8A5E');
  assert.strictEqual(created.liveViewData.primary.extensionData.text, '08:00-09:40');
  assert.strictEqual(created.liveViewData.primary.layoutData.layoutType, 3);
  assert.strictEqual(created.liveViewData.primary.layoutData.lineType, 2);
  assert.strictEqual(created.liveViewData.primary.layoutData.color, '#FF0B8A5E');
  assert.strictEqual(created.liveViewData.primary.layoutData.backgroundColor, '#240B8A5E');
  assert.strictEqual(created.liveViewData.primary.layoutData.indicatorType, 0);
  assert.strictEqual('indicatorIcon' in created.liveViewData.primary.layoutData, false);
  assert.deepStrictEqual(created.liveViewData.primary.layoutData.nodeIcons, ['course_node_empty.png', 'course_node_empty.png']);
  assert.strictEqual(created.liveViewData.capsule.type, 2);
  assert.strictEqual(created.liveViewData.capsule.status, 1);
  assert.strictEqual(created.liveViewData.capsule.icon, 'course_capsule.png');
  assert.strictEqual(created.liveViewData.capsule.time, 4800000);
  assert.strictEqual(created.liveViewData.capsule.isCountdown, true);
  assert.strictEqual(created.liveViewData.capsule.backgroundColor, '#FF0B8A5E');
  assert.strictEqual(created.liveViewData.external.backgroundColor, '#EEF8F4');

  // 同进度指纹防频控去重：相同进度不发冗余 updateLiveView
  const countBeforeDup = calls.length;
  assert.strictEqual(await service.synchronize(current), '');
  assert.strictEqual(calls.length, countBeforeDup);

  // 进度跨过 2% 桶位后允许刷新，且 isMute === true
  const currentLater = buildCourseTimeline(classes, at(8, 25));
  assert.strictEqual(await service.synchronize(currentLater), '');
  assert.strictEqual(calls.length, countBeforeDup + 1);
  assert.strictEqual(calls.at(-1)[0], 'update');
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // 正常下课 after：keepTime === 300、capsule.status === -1、timer === undefined、isMute === true
  assert.strictEqual(await service.synchronize(after), '');
  const stopped = calls.at(-1)[1];
  assert.strictEqual(calls.at(-1)[0], 'stop');
  assert.strictEqual(stopped.liveViewData.primary.keepTime, 300);
  assert.strictEqual(stopped.liveViewData.primary.title, '已下课 · 测试课程');
  assert.strictEqual(stopped.liveViewData.primary.layoutData.indicatorType, 0);
  assert.strictEqual('indicatorIcon' in stopped.liveViewData.primary.layoutData, false);
  assert.deepStrictEqual(stopped.liveViewData.primary.layoutData.nodeIcons, ['course_node_empty.png', 'course_node_empty.png']);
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
  const origUpdate = liveViewManager.updateLiveView;
  liveViewManager.updateLiveView = async () => { const err = new Error('gone'); err.code = 1003500009; throw err; };
  const callsBeforeFallback = calls.length;
  assert.strictEqual(await service.synchronize(currentLater), '');
  assert.strictEqual(calls.length, callsBeforeFallback + 1);
  assert.strictEqual(calls.at(-1)[0], 'start');
  assert.strictEqual(calls.at(-1)[1].isMute, true);

  // getActiveLiveView 状态恢复 + 1003500011 自动抬高 sequence 重试
  const remoteSeq = Math.floor(Date.now() / 1000) + 500;
  activeSnapshot = { id: 20261125, sequence: remoteSeq };
  let retriedOnce = false;
  liveViewManager.updateLiveView = async (view) => {
    calls.push(['update-seq-test', view]);
    if (!retriedOnce && view.sequence <= remoteSeq + 1) {
      activeSnapshot = { id: 20261125, sequence: remoteSeq + 5 };
      const err = new Error('sequence too small');
      err.code = 1003500011;
      retriedOnce = true;
      throw err;
    }
    return { resultCode: 0, message: '' };
  };
  const hydratedService = new CourseLiveViewService();
  assert.strictEqual(await hydratedService.synchronize(current), '');
  const seqAttempt1 = calls.at(-2)[1];
  const seqAttempt2 = calls.at(-1)[1];
  assert.ok(seqAttempt1.sequence > remoteSeq);
  assert.ok(seqAttempt2.sequence > remoteSeq + 5);
  liveViewManager.updateLiveView = origUpdate;
  activeSnapshot = null;

  // 有授课教师与教室的 upcoming 阶段应合并为 "邱杨 · 六教 M206"
  const teacherService = new CourseLiveViewService();
  const upcomingWithTeacher = buildCourseTimeline([session('08:00', '09:40', '信号与系统', '六教 M206', '邱杨')], at(7, 45));
  assert.ok(upcomingWithTeacher !== null);
  assert.strictEqual(upcomingWithTeacher.additionalText, '邱杨 · 六教 M206');
  assert.strictEqual(await teacherService.synchronize(upcomingWithTeacher, true), '');
  assert.strictEqual(calls.at(-1)[1].liveViewData.primary.layoutData.additionalText, '邱杨 · 六教 M206');

  console.log('课程时间线、精确边界调度、视觉模板、防频控与自愈测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
