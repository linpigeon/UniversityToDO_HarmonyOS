require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const { buildCourseTimeline } = require('../entry/src/main/ets/service/CourseTimeline.ets');
const { ClassSession } = require('../entry/src/main/ets/model/Schedule.ets');
const { AppSettings } = require('../entry/src/main/ets/model/AppSettings.ets');
function session(start = '08:00', end = '09:40') {
  const value = new ClassSession();
  value.scheduleItemId = 'class-1';
  value.name = '测试课程';
  value.location = 'A101';
  value.date = '2026-11-25';
  value.startTime = start;
  value.endTime = end;
  return value;
}
const classes = [session()];
const at = (hour, minute) => new Date(2026, 10, 25, hour, minute).getTime();
const upcoming = buildCourseTimeline(classes, at(7, 30));
assert.strictEqual(upcoming.phase, 'upcoming');
assert.strictEqual(upcoming.timerMs, 1800000);
assert.strictEqual(upcoming.countdown, true);
const current = buildCourseTimeline(classes, at(8, 20));
assert.strictEqual(current.phase, 'current');
assert.strictEqual(current.timerMs, 1200000);
assert.ok(current.progress > 19 && current.progress < 21);
assert.ok(current.detail.includes('08:00–09:40'));
const after = buildCourseTimeline(classes, at(9, 45));
assert.strictEqual(after.phase, 'after');
assert.strictEqual(after.progress, 100);
assert.strictEqual(buildCourseTimeline(classes, at(9, 51)), null);
const breakTimeline = buildCourseTimeline([session('08:00', '09:40'), session('09:50', '11:30')], at(9, 45));
assert.strictEqual(breakTimeline.phase, 'upcoming');
assert.strictEqual(breakTimeline.timerMs, 300000);
const longBreakTimeline = buildCourseTimeline([session('08:00', '09:40'), session('10:10', '11:50')], at(9, 45));
assert.strictEqual(longBreakTimeline.phase, 'after');

// Cross-midnight preview session (23:22 - 00:12) at 23:40 and 00:05 next day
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
  LayoutType: { LAYOUT_TYPE_PROGRESS: 3 },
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
  assert.strictEqual(await service.synchronize(current), '');
  const created = calls[0][1];
  assert.strictEqual(created.event, 'SCHEDULE');
  assert.ok(created.sequence > 0);
  assert.strictEqual(created.liveViewData.capsule.type, 2);
  assert.strictEqual(created.liveViewData.capsule.time, 1200000);
  assert.ok(created.liveViewData.capsule.content.includes('08:00–09:40'));
  assert.strictEqual(await service.synchronize(after), '');
  const stopped = calls.at(-1)[1];
  assert.strictEqual(stopped.liveViewData.primary.keepTime, 600);
  assert.strictEqual(stopped.liveViewData.primary.title, '已下课 · 测试课程');
  assert.ok(stopped.sequence > created.sequence);
  assert.strictEqual(calls.at(-1)[0], 'stop');
  const countAfterFirstStop = calls.length;
  assert.strictEqual(await service.synchronize(after), '');
  assert.strictEqual(calls.length, countAfterFirstStop);
  liveViewManager.isLiveViewEnabled = async () => false;
  assert.strictEqual(await service.synchronize(current, true), '');
  assert.strictEqual(calls.at(-1)[0], 'start');
  liveViewManager.isLiveViewEnabled = async () => true;
  liveViewManager.updateLiveView = async () => { const err = new Error('gone'); err.code = 1003500009; throw err; };
  const callsBeforeFallback = calls.length;
  assert.strictEqual(await service.synchronize(current), '');
  assert.strictEqual(calls.length, callsBeforeFallback + 1);
  assert.strictEqual(calls.at(-1)[0], 'start');
  console.log('课程时间线、递增版本与实况窗预览生命周期测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
