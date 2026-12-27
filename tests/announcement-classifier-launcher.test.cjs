require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');

global.Observed = () => {};

let canOpenLinkResult = false;
const originalLoad = Module._load;
Module._load = function (name, ...args) {
  if (name === '@kit.AbilityKit') {
    return {
      bundleManager: {
        canOpenLink: () => canOpenLinkResult
      },
      common: {}
    };
  }
  if (name.startsWith('@kit.') || name.startsWith('@ohos.')) {
    return {
      default: {},
      bundleManager: {},
      notificationManager: {},
      fileIo: {},
      fileUri: {},
      pasteboard: {},
      BusinessError: Error,
      common: {}
    };
  }
  return originalLoad.call(this, name, ...args);
};

const {
  ANNOUNCEMENT_CATEGORY_OPTIONS,
  ANNOUNCEMENT_KEY_ALL,
  ANNOUNCEMENT_KEY_COURSE,
  ANNOUNCEMENT_KEY_EXAM,
  ANNOUNCEMENT_KEY_MATERIAL,
  ANNOUNCEMENT_KEY_SCHEDULE,
  ANNOUNCEMENT_KEY_SYSTEM,
  AnnouncementCategory,
  announcementCategoryColors,
  announcementCategoryToKey,
  announcementCategoryToLabel,
  classifyAnnouncement,
  normalizeAnnouncementCategoryKey
} = require('../entry/src/main/ets/service/AnnouncementClassifier.ets');
const {
  externalAppButtonLabel,
  openSourceAppOrFallback,
  resolveExternalAppLaunchPlan
} = require('../entry/src/main/ets/service/ExternalAppLauncher.ets');
const { AppSettings, LocalState } = require('../entry/src/main/ets/model/AppSettings.ets');
const { TodoItem, TodoKind, TodoSource, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');
const { AppStore } = require('../entry/src/main/ets/viewmodel/AppStore.ets');

function makeTodo(overrides) {
  const item = new TodoItem();
  item.id = overrides.id;
  item.kind = overrides.kind !== undefined ? overrides.kind : TodoKind.Homework;
  item.title = overrides.title || overrides.id;
  item.courseName = overrides.courseName || '';
  item.subject = overrides.subject || '';
  item.classroomId = overrides.classroomId || 0;
  item.dueAt = overrides.dueAt !== undefined ? overrides.dueAt : null;
  item.publishedAt = overrides.publishedAt !== undefined ? overrides.publishedAt : null;
  item.status = overrides.status !== undefined ? overrides.status : TodoStatus.NotStarted;
  item.note = overrides.note || '';
  item.sourceUrl = overrides.sourceUrl || '';
  return item;
}

(async () => {
  // 1. AnnouncementClassifier: all 5 categories, title priority over body, Ykt/course fallback vs system fallback
  assert.strictEqual(ANNOUNCEMENT_CATEGORY_OPTIONS.length, 6);
  assert.strictEqual(normalizeAnnouncementCategoryKey('EXAM'), ANNOUNCEMENT_KEY_EXAM);
  assert.strictEqual(normalizeAnnouncementCategoryKey('invalid'), ANNOUNCEMENT_KEY_ALL);

  const scheduleAnn = makeTodo({
    id: 'ann-cx-1',
    kind: TodoKind.Announcement,
    title: '本周五换教室通知（腾讯会议同步）',
    note: '请顺便提交作业'
  });
  assert.strictEqual(classifyAnnouncement(scheduleAnn), AnnouncementCategory.ScheduleAndAttendance);
  assert.strictEqual(announcementCategoryToKey(AnnouncementCategory.ScheduleAndAttendance), ANNOUNCEMENT_KEY_SCHEDULE);
  assert.strictEqual(announcementCategoryToLabel(AnnouncementCategory.ScheduleAndAttendance), '调课考勤');

  const examAnn = makeTodo({
    id: 'ann-cx-2',
    kind: TodoKind.Announcement,
    title: '第4章实验报告提交提醒',
    note: '可参考群里的复习资料'
  });
  assert.strictEqual(classifyAnnouncement(examAnn), AnnouncementCategory.ExamAndHomework);
  assert.strictEqual(announcementCategoryToKey(AnnouncementCategory.ExamAndHomework), ANNOUNCEMENT_KEY_EXAM);
  assert.strictEqual(announcementCategoryToLabel(AnnouncementCategory.ExamAndHomework), '作业考试');

  // Title keyword beats body keyword (Material in title vs Homework in body)
  const titleBeatsBody = makeTodo({
    id: 'ann-cx-3',
    kind: TodoKind.Announcement,
    title: '第5章PPT课件与讲义已上传',
    note: '本周没有作业，也不用参加考试'
  });
  assert.strictEqual(classifyAnnouncement(titleBeatsBody), AnnouncementCategory.MaterialAndCourseware);
  assert.strictEqual(announcementCategoryToKey(AnnouncementCategory.MaterialAndCourseware), ANNOUNCEMENT_KEY_MATERIAL);
  assert.strictEqual(announcementCategoryToLabel(AnnouncementCategory.MaterialAndCourseware), '课件资料');

  // Body keyword match when title has no keyword
  const bodyHit = makeTodo({
    id: 'ann-cx-4',
    kind: TodoKind.Announcement,
    title: '重要提醒',
    note: '下周二上午进行随堂测验，请准时到场'
  });
  assert.strictEqual(classifyAnnouncement(bodyHit), AnnouncementCategory.ExamAndHomework);

  // Fallback to CourseNotice for Ykt or items with classroomId / subject
  const yktFallback = makeTodo({
    id: 'ann-ykt-1',
    kind: TodoKind.Announcement,
    title: '开课欢迎辞',
    note: '欢迎大家选修本课程'
  });
  assert.strictEqual(classifyAnnouncement(yktFallback), AnnouncementCategory.CourseNotice);
  assert.strictEqual(announcementCategoryToKey(AnnouncementCategory.CourseNotice), ANNOUNCEMENT_KEY_COURSE);
  assert.strictEqual(announcementCategoryToLabel(AnnouncementCategory.CourseNotice), '课程通知');

  const cxWithCourseFallback = makeTodo({
    id: 'ann-cx-5',
    kind: TodoKind.Announcement,
    title: '本周学习提示',
    subject: '操作系统',
    classroomId: 888,
    note: '请大家注意进度'
  });
  assert.strictEqual(classifyAnnouncement(cxWithCourseFallback), AnnouncementCategory.CourseNotice);

  // Fallback to SystemAndOther when no keyword and no course attribution
  const sysFallback = makeTodo({
    id: 'ann-cx-6',
    kind: TodoKind.Announcement,
    title: '平台维护公告',
    courseName: '学习通系统',
    subject: '',
    classroomId: 0,
    note: '今晚例行升级'
  });
  assert.strictEqual(classifyAnnouncement(sysFallback), AnnouncementCategory.SystemAndOther);
  assert.strictEqual(announcementCategoryToKey(AnnouncementCategory.SystemAndOther), ANNOUNCEMENT_KEY_SYSTEM);
  assert.strictEqual(announcementCategoryToLabel(AnnouncementCategory.SystemAndOther), '系统通知');

  // Colors return distinct light/dark fg/bg pairs
  for (const cat of [
    AnnouncementCategory.ScheduleAndAttendance,
    AnnouncementCategory.ExamAndHomework,
    AnnouncementCategory.MaterialAndCourseware,
    AnnouncementCategory.CourseNotice,
    AnnouncementCategory.SystemAndOther
  ]) {
    const light = announcementCategoryColors(cat, false);
    const dark = announcementCategoryColors(cat, true);
    assert.ok(light.fg.startsWith('#') && light.bg.startsWith('#'));
    assert.ok(dark.fg.startsWith('#') && dark.bg.startsWith('#'));
  }

  // 2. ExternalAppLauncher: plans, labels, and fallback behavior
  assert.strictEqual(externalAppButtonLabel(TodoSource.Chaoxing), '打开学习通');
  assert.strictEqual(externalAppButtonLabel(TodoSource.Ykt), '打开雨课堂');
  assert.strictEqual(externalAppButtonLabel(TodoSource.Pigai), '打开批改网');
  assert.strictEqual(externalAppButtonLabel(TodoSource.Manual), '打开原页面');

  const cxPlan = resolveExternalAppLaunchPlan(TodoSource.Chaoxing, 'https://mooc1-2.chaoxing.com/work');
  assert.strictEqual(cxPlan.mode, 'scheme');
  assert.strictEqual(cxPlan.schemeUri, 'cxstudy://');
  assert.strictEqual(cxPlan.fallbackUrl, 'https://mooc1-2.chaoxing.com/work');

  const yktPlan = resolveExternalAppLaunchPlan(TodoSource.Ykt, 'https://changjiang.yuketang.cn/v2/web');
  assert.strictEqual(yktPlan.mode, 'ability');
  assert.strictEqual(yktPlan.bundleName, 'com.xuetangx.ykt.hos');
  assert.strictEqual(yktPlan.abilityName, 'EntryAbility');
  assert.strictEqual(yktPlan.fallbackUrl, 'https://changjiang.yuketang.cn/v2/web');

  const pgPlan = resolveExternalAppLaunchPlan(TodoSource.Pigai, 'https://www.pigai.org/index.php?c=v2&a=write&rid=1');
  assert.strictEqual(pgPlan.mode, 'browser');
  assert.strictEqual(pgPlan.fallbackUrl, 'https://www.pigai.org/index.php?c=v2&a=write&rid=1');

  const openedLinks = [];
  const startedWants = [];
  let shouldThrowStartAbility = false;
  const fakeContext = {
    openLink: async (url) => { openedLinks.push(url); },
    startAbility: async (want) => {
      if (shouldThrowStartAbility) throw new Error('not installed');
      startedWants.push(want);
    }
  };

  canOpenLinkResult = true;
  assert.strictEqual(await openSourceAppOrFallback(fakeContext, TodoSource.Chaoxing, 'https://mooc1-2.chaoxing.com/work'), 'app');
  assert.strictEqual(openedLinks[0], 'cxstudy://');

  canOpenLinkResult = false;
  assert.strictEqual(await openSourceAppOrFallback(fakeContext, TodoSource.Chaoxing, 'https://mooc1-2.chaoxing.com/work'), 'browser');
  assert.strictEqual(openedLinks[1], 'https://mooc1-2.chaoxing.com/work');

  shouldThrowStartAbility = false;
  assert.strictEqual(await openSourceAppOrFallback(fakeContext, TodoSource.Ykt, 'https://changjiang.yuketang.cn/v2/web'), 'app');
  assert.strictEqual(startedWants[0].bundleName, 'com.xuetangx.ykt.hos');
  assert.strictEqual(startedWants[0].abilityName, 'EntryAbility');

  shouldThrowStartAbility = true;
  assert.strictEqual(await openSourceAppOrFallback(fakeContext, TodoSource.Ykt, 'https://changjiang.yuketang.cn/v2/web'), 'browser');
  assert.strictEqual(openedLinks[2], 'https://changjiang.yuketang.cn/v2/web');

  assert.strictEqual(await openSourceAppOrFallback(fakeContext, TodoSource.Pigai, 'https://www.pigai.org/'), 'browser');
  assert.strictEqual(openedLinks[3], 'https://www.pigai.org/');

  // 3. AppStore three-platform pages & sub-tabs
  const store = new AppStore();
  store.settings = AppSettings.from({ hideLocallyDone: true });
  store.localState = LocalState.from({ done: ['hw-ykt-done'] });
  store.remoteTodos = [
    makeTodo({ id: 'hw-ykt-1', kind: TodoKind.Homework, title: '雨课堂作业1', dueAt: 2000 }),
    makeTodo({ id: 'hw-ykt-done', kind: TodoKind.Homework, title: '雨课堂已完成', dueAt: 1000 }),
    makeTodo({ id: 'ann-ykt-1', kind: TodoKind.Announcement, title: '雨课堂公告', publishedAt: 5000 }),
    makeTodo({ id: 'hw-cx-work-1', kind: TodoKind.Homework, title: '学习通作业1', dueAt: 3000 }),
    makeTodo({ id: 'hw-cx-exam-1', kind: TodoKind.Homework, title: '学习通期末考', dueAt: 4000 }),
    makeTodo({ id: 'ann-cx-1', kind: TodoKind.Announcement, title: '学习通公告', publishedAt: 6000 }),
    makeTodo({ id: 'hw-pg-1', kind: TodoKind.Homework, title: '批改网待写作文', dueAt: 3500 }),
    makeTodo({ id: 'hw-pg-2', kind: TodoKind.Homework, title: '批改网已完成作文', dueAt: 1500, status: TodoStatus.Completed })
  ];
  store.todos = store.remoteTodos.slice();

  assert.strictEqual(store.navCount('platform_ykt'), 1);
  assert.strictEqual(store.navCount('platform_chaoxing'), 2);
  assert.strictEqual(store.navCount('platform_pigai'), 1);

  store.selectNavigation('platform_ykt');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['hw-ykt-1']);
  store.setPlatformTab('platform_ykt', 'announcement');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['ann-ykt-1']);
  store.setPlatformTab('platform_ykt', 'ppt');
  assert.strictEqual(store.selectedNav, 'ppt');

  store.selectNavigation('platform_chaoxing');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['hw-cx-work-1']);
  store.setPlatformTab('platform_chaoxing', 'exam');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['hw-cx-exam-1']);
  store.setPlatformTab('platform_chaoxing', 'announcement');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['ann-cx-1']);
  store.setPlatformTab('platform_chaoxing', 'course');
  assert.deepStrictEqual(store.visibleTodos(), []);

  store.selectNavigation('platform_pigai');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['hw-pg-1']);
  store.setPlatformTab('platform_pigai', 'completed');
  assert.deepStrictEqual(store.visibleTodos().map((i) => i.id), ['hw-pg-2']);

  console.log('公告 5 类语义分类、外部原生 App 跳转路由与三平台专页筛选测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
