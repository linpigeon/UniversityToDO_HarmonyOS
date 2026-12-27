require('../tools/test-runtime.cjs');
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const Module = require('module');

let httpMock = async () => ({ responseCode: 200, result: '{}' });
const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST' },
        HttpDataType: { STRING: 'STRING', ARRAY_BUFFER: 'ARRAY_BUFFER' },
        createHttp: () => ({
          request: async (url, options) => httpMock(url, options),
          destroy: () => {}
        })
      }
    };
  }
  return originalLoad.call(this, name, ...args);
};

const { TodoKind, TodoStatus } = require('../entry/src/main/ets/model/TodoItem.ets');
const { CourseSummary } = require('../entry/src/main/ets/model/Course.ets');
const {
  chaoxingActiveListPageUrl,
  chaoxingActiveListUrl,
  chaoxingGroupTaskDetailUrl,
  chaoxingGroupTaskMyInfoUrl,
  chaoxingTopicDiscussInfoUrl,
  parseChaoxingCourseActivities,
  parseChaoxingGroupTaskSubmissionStatus,
  parseChaoxingTopicDiscussUrl
} = require('../entry/src/main/ets/service/SourceParsers.ets');
const {
  CHAOXING_FALLBACK_COURSE_LIMIT,
  CHAOXING_MAX_CONCURRENT_FETCHES,
  chaoxingCourseKey,
  classifyChaoxingCourses,
  matchesTimetableCourse,
  mergeChaoxingAll,
  normalizeChaoxingCourseName,
  shouldFetchChaoxingCourseReason,
  SyncService
} = require('../entry/src/main/ets/service/SyncService.ets');

(async () => {
  // 1. normalizeChaoxingCourseName & matchesTimetableCourse
  assert.strictEqual(normalizeChaoxingCourseName('2025-2026-1 高等数学 II（理工类）'), '高等数学');
  assert.strictEqual(normalizeChaoxingCourseName('2026秋 大学英语(A) [重修]'), '大学英语');
  assert.strictEqual(normalizeChaoxingCourseName('26春 算法设计与分析【实验】-III'), '算法设计与分析');
  assert.strictEqual(normalizeChaoxingCourseName('线性代数 Ⅳ'), '线性代数');
  assert.strictEqual(normalizeChaoxingCourseName('程序设计基础-4'), '程序设计基础');
  assert.strictEqual(normalizeChaoxingCourseName('大学物理二'), '大学物理');
  assert.strictEqual(normalizeChaoxingCourseName('AI'), 'ai');
  assert.strictEqual(normalizeChaoxingCourseName('C1'), 'c1');
  assert.strictEqual(normalizeChaoxingCourseName('数一'), '数一');

  const ttSet = new Set([
    normalizeChaoxingCourseName('高等数学(上)'),
    normalizeChaoxingCourseName('大学英语 A'),
    normalizeChaoxingCourseName('编译原理')
  ]);
  assert.strictEqual(matchesTimetableCourse('2025-2026-1 高等数学 II', ttSet), true);
  assert.strictEqual(matchesTimetableCourse('大学英语（B班）', ttSet), true);
  assert.strictEqual(matchesTimetableCourse('编译原理实验', ttSet), true);
  assert.strictEqual(matchesTimetableCourse('体育与健康', ttSet), false);

  // 2. classifyChaoxingCourses 7-level priority & state==1 retired skipping
  assert.strictEqual(CHAOXING_MAX_CONCURRENT_FETCHES, 3);
  assert.strictEqual(CHAOXING_FALLBACK_COURSE_LIMIT, 15);

  const sampleCourses = [
    { courseId: 1, clazzId: 101, courseName: '屏蔽课程', isRetired: false },
    { courseId: 2, clazzId: 102, courseName: '置顶老课', isRetired: true },
    { courseId: 3, clazzId: 103, courseName: '有任务的老课', isRetired: true },
    { courseId: 4, clazzId: 104, courseName: '已结课无任务', isRetired: true },
    { courseId: 5, clazzId: 105, courseName: '2026秋 高等数学 I', isRetired: false },
    { courseId: 6, clazzId: 106, courseName: '历史未匹配课程', isRetired: false }
  ];
  const reasonsWithAnchor = classifyChaoxingCourses(
    sampleCourses,
    new Set([3]),
    ['高等数学'],
    new Set([chaoxingCourseKey(2, 102)]),
    new Set([chaoxingCourseKey(1, 101)]),
    false
  );
  assert.strictEqual(reasonsWithAnchor['1-101'], 'excluded');
  assert.strictEqual(reasonsWithAnchor['2-102'], 'pinned');
  assert.strictEqual(reasonsWithAnchor['3-103'], 'active_task');
  assert.strictEqual(reasonsWithAnchor['4-104'], 'retired');
  assert.strictEqual(reasonsWithAnchor['5-105'], 'current_timetable');
  assert.strictEqual(reasonsWithAnchor['6-106'], 'inactive_history');

  assert.strictEqual(shouldFetchChaoxingCourseReason('pinned'), true);
  assert.strictEqual(shouldFetchChaoxingCourseReason('active_task'), true);
  assert.strictEqual(shouldFetchChaoxingCourseReason('current_timetable'), true);
  assert.strictEqual(shouldFetchChaoxingCourseReason('fallback_recent'), true);
  assert.strictEqual(shouldFetchChaoxingCourseReason('excluded'), false);
  assert.strictEqual(shouldFetchChaoxingCourseReason('retired'), false);
  assert.strictEqual(shouldFetchChaoxingCourseReason('inactive_history'), false);

  // includeAllActive promotes non-retired inactive courses to fallback_recent
  const allActiveReasons = classifyChaoxingCourses(
    sampleCourses,
    new Set(),
    [],
    new Set(),
    new Set([chaoxingCourseKey(1, 101)]),
    true
  );
  assert.strictEqual(allActiveReasons['1-101'], 'excluded');
  assert.strictEqual(allActiveReasons['4-104'], 'retired');
  assert.strictEqual(allActiveReasons['5-105'], 'fallback_recent');
  assert.strictEqual(allActiveReasons['6-106'], 'fallback_recent');

  // No anchor fallback promotes first 15 active inactive_history courses
  const twentyCourses = [];
  for (let i = 1; i <= 20; i++) {
    twentyCourses.push({ courseId: 100 + i, clazzId: 200 + i, courseName: `课程${i}`, isRetired: i === 2 });
  }
  const fallbackReasons = classifyChaoxingCourses(twentyCourses, new Set(), [], new Set(), new Set(), false);
  let fallbackCount = 0;
  for (const k of Object.keys(fallbackReasons)) {
    if (fallbackReasons[k] === 'fallback_recent') fallbackCount++;
  }
  assert.strictEqual(fallbackCount, 15);
  assert.strictEqual(fallbackReasons['102-202'], 'retired');
  assert.strictEqual(fallbackReasons['117-217'], 'inactive_history');

  // 3. URL builders
  assert.strictEqual(
    chaoxingActiveListUrl(101, 202, '3214', 1760000000000),
    'https://mobilelearn.chaoxing.com/v2/apis/active/student/activelist?fid=3214&courseId=101&classId=202&showNotStartedActive=0&_=1760000000000'
  );
  assert.strictEqual(
    chaoxingGroupTaskDetailUrl(9001, 101, 202, '3214'),
    'https://mobilelearn.chaoxing.com/page/renwuNew/stu/taskDetailStuForAnswer_new?activeId=9001&courseId=101&classId=202&fid=3214&timetable=0'
  );
  assert.strictEqual(
    chaoxingGroupTaskMyInfoUrl(9001, '888'),
    'https://mobilelearn.chaoxing.com/v2/apis/taskStu/getMyGroupInfo?activeId=9001&puid=888'
  );
  assert.strictEqual(
    chaoxingTopicDiscussInfoUrl(9002),
    'https://mobilelearn.chaoxing.com/v2/apis/discuss/getTopicDiscussInfo?activeId=9002'
  );
  assert.strictEqual(
    chaoxingActiveListPageUrl(101, 202, 303),
    'https://mobilelearn.chaoxing.com/page/active/stuActiveList?courseid=101&clazzid=202&cpi=303&ut=s'
  );

  // 4. parseChaoxingCourseActivities
  const activeJson = JSON.stringify({
    data: {
      activeList: [
        { id: 1001, activeType: 2, nameOne: '课堂签到', status: 1 },
        {
          id: 9001,
          activeType: 35,
          nameOne: '<b>小组架构设计报告</b>',
          nameFour: '剩余2天3小时',
          startTime: 1760000000000,
          endTime: 1760200000000,
          status: 1
        },
        {
          id: 9001,
          activeType: 35,
          nameOne: '重复项应去重',
          status: 1
        },
        {
          id: 9002,
          activeType: 5,
          nameOne: '第3周主题讨论',
          nameFour: '剩余5小时10分钟',
          startTime: 1760001000000,
          endTime: 0,
          status: 1
        },
        {
          id: 9003,
          activeType: 5,
          nameOne: '',
          status: 2
        }
      ]
    }
  });
  const acts = parseChaoxingCourseActivities(activeJson, 101, 202, '软件工程', '3214', 303);
  assert.strictEqual(acts.length, 3);
  assert.strictEqual(acts[0].kind, 'group_task');
  assert.strictEqual(acts[0].title, '小组架构设计报告');
  assert.strictEqual(acts[0].status, TodoStatus.NotStarted);
  assert.strictEqual(acts[0].platformStatusText, '分组任务 · 未提交');
  assert.strictEqual(acts[0].startAt, 1760000000000);
  assert.strictEqual(acts[0].endAt, 1760200000000);
  assert.strictEqual(acts[0].remainingMs, (2 * 24 + 3) * 3600000);
  assert.strictEqual(acts[0].sourceUrl, chaoxingGroupTaskDetailUrl(9001, 101, 202, '3214'));

  assert.strictEqual(acts[1].kind, 'topic_discuss');
  assert.strictEqual(acts[1].status, TodoStatus.NotStarted);
  assert.strictEqual(acts[1].platformStatusText, '主题讨论 · 进行中');
  assert.strictEqual(acts[1].endAt, null);
  assert.strictEqual(acts[1].remainingMs, (5 * 60 + 10) * 60000);
  assert.strictEqual(acts[1].sourceUrl, chaoxingActiveListPageUrl(101, 202, 303));

  assert.strictEqual(acts[2].title, '主题讨论');
  assert.strictEqual(acts[2].status, TodoStatus.Completed);
  assert.strictEqual(acts[2].platformStatusText, '主题讨论 · 已结束');

  // 5. parseChaoxingGroupTaskSubmissionStatus (4 states)
  const stGroupSub = parseChaoxingGroupTaskSubmissionStatus(JSON.stringify({
    data: { taskGroupInfo: { submitStatus: 1, ifMark: 0 } }
  }));
  assert.strictEqual(stGroupSub.submitted, true);
  assert.strictEqual(stGroupSub.isMarked, false);

  const stMarked = parseChaoxingGroupTaskSubmissionStatus(JSON.stringify({
    data: { taskGroupInfo: { stusubnum: 0, submitTime: '2026-10-01 12:00:00', ifMarkGroup: 1 } }
  }));
  assert.strictEqual(stMarked.submitted, true);
  assert.strictEqual(stMarked.isMarked, true);

  const stPersonal = parseChaoxingGroupTaskSubmissionStatus(JSON.stringify({
    data: { pptUserAttend: { status: 1, submittime: '' } }
  }));
  assert.strictEqual(stPersonal.submitted, true);
  assert.strictEqual(stPersonal.isMarked, false);

  const stUnsubmitted = parseChaoxingGroupTaskSubmissionStatus(JSON.stringify({
    data: { taskGroupInfo: { submitStatus: 0, stusubnum: 0, submitTime: '', ifMark: 0 }, pptUserAttend: { status: 0 } }
  }));
  assert.strictEqual(stUnsubmitted.submitted, false);
  assert.strictEqual(stUnsubmitted.isMarked, false);

  // 6. parseChaoxingTopicDiscussUrl
  assert.strictEqual(
    parseChaoxingTopicDiscussUrl(JSON.stringify({
      data: { topicV3Url: 'https://mobilelearn.chaoxing.com/page/discuss/topic?courseId=101&cpi=&ut=s' }
    }), 303),
    'https://mobilelearn.chaoxing.com/page/discuss/topic?courseId=101&cpi=303&ut=s'
  );
  assert.strictEqual(
    parseChaoxingTopicDiscussUrl(JSON.stringify({
      data: { topicV3Url: 'https://mobilelearn.chaoxing.com/page/discuss/topic?courseId=101&cpi=' }
    }), 303),
    'https://mobilelearn.chaoxing.com/page/discuss/topic?courseId=101&cpi=303'
  );

  // 7. mergeChaoxingAll merges activities into TodoItems
  const anchor = 1760000000000;
  const merged = mergeChaoxingAll([], [], [], [], {}, acts, anchor);
  assert.strictEqual(merged.length, 3);
  const gTodo = merged.find((t) => t.id === 'hw-cx-group-9001');
  assert.ok(gTodo);
  assert.strictEqual(gTodo.kind, TodoKind.Homework);
  assert.strictEqual(gTodo.courseName, '软件工程');
  assert.strictEqual(gTodo.dueAt, 1760200000000);
  assert.strictEqual(gTodo.deadlineAnchor, null);
  assert.strictEqual(gTodo.platformStatusText, '分组任务 · 未提交');

  const dTodo = merged.find((t) => t.id === 'hw-cx-discuss-9002');
  assert.ok(dTodo);
  assert.strictEqual(dTodo.dueAt, null);
  assert.strictEqual(dTodo.deadlineAnchor, anchor);
  assert.strictEqual(dTodo.remainingAtSync, (5 * 60 + 10) * 60000);
  assert.strictEqual(dTodo.platformStatusText, '主题讨论 · 进行中');

  // 8. End-to-end syncChaoxing: smart filtering, state==1 retired skip, activity enrichment & auth circuit breaker
  const fetchedCourseUrls = [];
  httpMock = async (url) => {
    if (url.includes('/work/stu-work')) {
      return { responseCode: 200, result: '<div>全部作业已完成</div>' };
    }
    if (url.includes('/exam-ans/exam/phone/examcode')) {
      return { responseCode: 200, result: '<div>暂无考试</div>' };
    }
    if (url.includes('/mycourse/backclazzdata')) {
      return {
        responseCode: 200,
        result: JSON.stringify({
          channelList: [
            { content: { id: 201, cpi: 301, name: '1班', state: 0, course: { data: [{ id: 101, name: '2026秋 高等数学' }] } } },
            { content: { id: 202, cpi: 302, name: '1班', state: 1, course: { data: [{ id: 102, name: '已结课课程' }] } } },
            { content: { id: 203, cpi: 303, name: '1班', state: 0, course: { data: [{ id: 103, name: '无关历史课程' }] } } }
          ]
        })
      };
    }
    if (url.includes('/pc/notice/getNoticeList')) {
      return { responseCode: 200, result: JSON.stringify({ notices: { list: [], lastPage: 1 } }) };
    }
    if (url.includes('/visit/stucoursemiddle')) {
      fetchedCourseUrls.push(url);
      return {
        responseCode: 200,
        result: '<div>待完成任务点</div><div class="units"><div class="levelthree"><input class="knowledgeJobCount" value="2"></div></div>'
      };
    }
    if (url.includes('/v2/apis/active/student/activelist')) {
      return {
        responseCode: 200,
        result: JSON.stringify({
          data: {
            activeList: [
              { id: 5001, activeType: 35, nameOne: '小组实验', status: 1 },
              { id: 5002, activeType: 5, nameOne: '课后讨论', status: 1 }
            ]
          }
        })
      };
    }
    if (url.includes('/v2/apis/taskStu/getMyGroupInfo')) {
      return {
        responseCode: 200,
        result: JSON.stringify({ data: { taskGroupInfo: { submitStatus: 1, ifMark: 1 } } })
      };
    }
    if (url.includes('/v2/apis/discuss/getTopicDiscussInfo')) {
      return {
        responseCode: 200,
        result: JSON.stringify({ data: { topicV3Url: 'https://mobilelearn.chaoxing.com/topic?cpi=&id=5002' } })
      };
    }
    return { responseCode: 200, result: '{}' };
  };

  const prevRetired = new CourseSummary();
  prevRetired.courseId = 102;
  prevRetired.clazzId = 202;
  prevRetired.personId = 302;
  prevRetired.name = '已结课课程';
  prevRetired.pendingCount = 5;

  const syncRes = await new SyncService().syncChaoxing('_uid=888; fid=3214', [prevRetired], ['高等数学']);
  assert.strictEqual(fetchedCourseUrls.length, 1);
  assert.ok(fetchedCourseUrls[0].includes('courseid=101'));
  const retiredCourse = syncRes.courses.find((c) => c.courseId === 102);
  assert.ok(retiredCourse);
  assert.strictEqual(retiredCourse.pendingCount, 0);
  const groupItem = syncRes.items.find((t) => t.id === 'hw-cx-group-5001');
  assert.ok(groupItem);
  assert.strictEqual(groupItem.status, TodoStatus.Completed);
  assert.strictEqual(groupItem.platformStatusText, '分组任务 · 已批阅');
  const discussItem = syncRes.items.find((t) => t.id === 'hw-cx-discuss-5002');
  assert.ok(discussItem);
  assert.strictEqual(discussItem.sourceUrl, 'https://mobilelearn.chaoxing.com/topic?cpi=301&id=5002');

  // Auth-expired circuit breaker stops remaining course fetches immediately
  let middleCalls = 0;
  httpMock = async (url) => {
    if (url.includes('/work/stu-work')) return { responseCode: 200, result: '<div>全部作业已完成</div>' };
    if (url.includes('/exam-ans/exam/phone/examcode')) return { responseCode: 200, result: '<div>暂无考试</div>' };
    if (url.includes('/pc/notice/getNoticeList')) return { responseCode: 200, result: JSON.stringify({ notices: { list: [], lastPage: 1 } }) };
    if (url.includes('/mycourse/backclazzdata')) {
      const list = [];
      for (let i = 1; i <= 10; i++) {
        list.push({ content: { id: 200 + i, cpi: 300 + i, name: '1班', state: 0, course: { data: [{ id: 100 + i, name: `课${i}` }] } } });
      }
      return { responseCode: 200, result: JSON.stringify({ channelList: list }) };
    }
    if (url.includes('/visit/stucoursemiddle')) {
      middleCalls++;
      return { responseCode: 200, result: '<form action="https://passport2.chaoxing.com/login"></form>' };
    }
    return { responseCode: 200, result: '{}' };
  };
  await assert.rejects(
    new SyncService().syncChaoxing('_uid=888; fid=3214', []),
    /登录态已失效/
  );
  assert.ok(middleCalls <= CHAOXING_MAX_CONCURRENT_FETCHES, `expected circuit breaker <= 3 calls, got ${middleCalls}`);

  // 9. Obfuscation whitelist check
  const obfRules = fs.readFileSync(path.resolve(__dirname, '../entry/obfuscation-rules.txt'), 'utf8');
  for (const prop of [
    'activeList', 'activeType', 'nameOne', 'nameFour', 'taskGroupInfo', 'pptUserAttend',
    'submitStatus', 'stusubnum', 'submitTime', 'submittime', 'ifMark', 'ifMarkGroup', 'topicV3Url', 'state'
  ]) {
    assert.ok(new RegExp(`^${prop}$`, 'm').test(obfRules), `obfuscation-rules.txt missing ${prop}`);
  }

  console.log('学习通同步引擎 v2（7级筛选、15门兜底、3路熔断与互动待办解析）测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
