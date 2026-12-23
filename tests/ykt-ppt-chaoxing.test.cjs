require('../tools/test-runtime.cjs');
const assert = require('assert');
const Module = require('module');

const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST' },
        HttpDataType: { STRING: 'STRING', ARRAY_BUFFER: 'ARRAY_BUFFER' },
        createHttp: () => ({
          request: async () => ({ responseCode: 200, result: '{}' }),
          destroy: () => {}
        })
      }
    };
  }
  return originalLoad.call(this, name, ...args);
};

const {
  TodoItem,
  TodoKind,
  TodoSource,
  TodoStatus
} = require('../entry/src/main/ets/model/TodoItem.ets');

const {
  buildPptCourseItem,
  extractLessonsFromActivities,
  parseLessonSummaryPresentations,
  parsePresentationSlides,
  parseReviewFallbackSlides
} = require('../entry/src/main/ets/service/YktPptService.ets');

const {
  buildPdfBytes,
  buildPptxBytes,
  detectImageExtension,
  tryReadJpegHeader,
  tryReadPngHeader
} = require('../entry/src/main/ets/service/SlideExportBuilder.ets');

const {
  CHAOXING_HOMEWORK_LIST_URL,
  extractWorkListUrlFromCoursePage,
  mapChaoxingStatus,
  parseChaoxingCourseWorks,
  parseChaoxingNoticeList,
  parseChaoxingTasks,
  pickBetterChaoxingStatus
} = require('../entry/src/main/ets/service/SourceParsers.ets');

const {
  mergeChaoxingAll
} = require('../entry/src/main/ets/service/SyncService.ets');

function makeMinimalJpeg(width, height, components = 3) {
  // SOI + SOF0 segment + EOI
  return new Uint8Array([
    0xff, 0xd8,
    0xff, 0xc0, 0x00, 0x0b, 0x08,
    (height >> 8) & 0xff, height & 0xff,
    (width >> 8) & 0xff, width & 0xff,
    components,
    0x01, 0x11, 0x00,
    0xff, 0xd9
  ]);
}

function makeMinimalPng(width, height) {
  const out = new Uint8Array(24);
  out.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0);
  out.set([0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52], 8);
  out[16] = (width >>> 24) & 0xff;
  out[17] = (width >>> 16) & 0xff;
  out[18] = (width >>> 8) & 0xff;
  out[19] = width & 0xff;
  out[20] = (height >>> 24) & 0xff;
  out[21] = (height >>> 16) & 0xff;
  out[22] = (height >>> 8) & 0xff;
  out[23] = height & 0xff;
  return out;
}

// 1. YktPptService pure parsers
const lessons = extractLessonsFromActivities([
  { id: 100, type: 5, title: '随堂测验', courseware_id: '500', create_time: 1700000000 },
  { id: 101, type: 14, title: '第1讲 导论', courseware_id: '9001', create_time: 1700001000 },
  { id: 102, type: 14, title: '第1讲 导论重复', courseware_id: '9001', create_time: 1700002000 },
  { id: 103, type: 2, title: '补充讲义卡片', courseware_id: '9001', create_time: 1700003000 }
], 888, 3214, '信号与系统');
assert.strictEqual(lessons.length, 2, 'type=14 and type=2 share lessonId separately via lesson:/card:');
assert.strictEqual(lessons[0].isCoursewareCard, true);
assert.strictEqual(lessons[0].lessonId, '9001');
assert.strictEqual(lessons[1].isCoursewareCard, false);
assert.strictEqual(lessons[1].title, '第1讲 导论');

const presList = parseLessonSummaryPresentations({
  presentations: [
    { id: 111, title: '上册' },
    { id: '111', title: '重复忽略' },
    { presentationId: '222', name: '下册' }
  ]
});
assert.strictEqual(presList.length, 2);
assert.strictEqual(presList[0].id, '111');
assert.strictEqual(presList[1].title, '下册');

const slides = parsePresentationSlides({
  slides: [
    { index: 2, cover: 'http://cdn.yuketang.cn/slide2.jpg', thumbnail: '//cdn.yuketang.cn/t2.jpg', width: 1280, height: 720 },
    { index: 1, coverAlt: 'https://cdn.yuketang.cn/slide1.jpg', width: 1280, height: 720, problem: { id: 1 } }
  ]
});
assert.strictEqual(slides.length, 2);
assert.strictEqual(slides[0].pageNumber, 1);
assert.strictEqual(slides[0].imageUrl, 'https://cdn.yuketang.cn/slide1.jpg');
assert.strictEqual(slides[0].hasProblem, true);
assert.strictEqual(slides[1].imageUrl, 'https://cdn.yuketang.cn/slide2.jpg');
assert.strictEqual(slides[1].thumbnailUrl, 'https://cdn.yuketang.cn/t2.jpg');

const reviewFallback = parseReviewFallbackSlides({
  timelineList: [
    { type: 'problem', index: 0, cover: 'https://cdn.yuketang.cn/skip.jpg' },
    { type: 'slide', index: 3, visible: false, cover: 'https://cdn.yuketang.cn/hidden.jpg' },
    { type: 'slide', index: 2, firstTime: 200, cover: 'http://cdn.yuketang.cn/later.jpg' },
    { type: 'slide', index: 2, firstTime: 100, cover: 'http://cdn.yuketang.cn/earlier.jpg' },
    { type: 'slide', index: 1, firstTime: 50, cover: 'https://cdn.yuketang.cn/p1.jpg' }
  ]
}, {
  presentation: [{ totalCount: 10 }]
});
assert.strictEqual(reviewFallback.isPartialFallback, true);
assert.strictEqual(reviewFallback.expectedTotalSlides, 10);
assert.ok(reviewFallback.sourceNote.includes('仅含课堂放映过的页面'));
assert.strictEqual(reviewFallback.slides.length, 2);
assert.strictEqual(reviewFallback.slides[1].imageUrl, 'https://cdn.yuketang.cn/earlier.jpg');

// 2. SlideExportBuilder (JPEG/PNG detection, PDF 1.4, OOXML PPTX ZIP)
const jpgBytes = makeMinimalJpeg(1280, 720, 3);
const pngBytes = makeMinimalPng(1920, 1080);
const webpBytes = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]);
assert.strictEqual(detectImageExtension(jpgBytes), '.jpg');
assert.strictEqual(detectImageExtension(pngBytes), '.png');
assert.strictEqual(detectImageExtension(webpBytes), '.webp');

const jpgHdr = tryReadJpegHeader(jpgBytes);
assert.ok(jpgHdr !== null && jpgHdr.width === 1280 && jpgHdr.height === 720 && jpgHdr.components === 3);
const pngHdr = tryReadPngHeader(pngBytes);
assert.ok(pngHdr !== null && pngHdr.width === 1920 && pngHdr.height === 1080);

const pdfBytes = buildPdfBytes([jpgBytes, jpgBytes]);
const pdfText = Buffer.from(pdfBytes).toString('latin1');
assert.ok(pdfText.startsWith('%PDF-1.4\n'));
assert.ok(pdfText.includes('/Filter /DCTDecode'));
assert.ok(pdfText.includes('/MediaBox [0 0 720 405]'));
assert.ok(pdfText.includes('xref\n0 9\n'));
assert.ok(pdfText.trimEnd().endsWith('%%EOF'));

const pptxBytes = buildPptxBytes([jpgBytes, pngBytes], '信号与系统 第3讲');
const pptxBuf = Buffer.from(pptxBytes);
assert.strictEqual(pptxBuf.readUInt32LE(0), 0x04034b50, 'PPTX starts with PKZIP local file header');
const pptxAscii = pptxBuf.toString('utf8');
for (const expectedPart of [
  '[Content_Types].xml',
  '_rels/.rels',
  'docProps/core.xml',
  'docProps/app.xml',
  'ppt/presentation.xml',
  'ppt/_rels/presentation.xml.rels',
  'ppt/slides/slide1.xml',
  'ppt/slides/slide2.xml',
  'ppt/media/image1.jpg',
  'ppt/media/image2.png',
  '信号与系统 第3讲'
]) {
  assert.ok(pptxAscii.includes(expectedPart), `PPTX missing ${expectedPart}`);
}

// 3. Chaoxing full pipeline enhancement
const mRetry = mapChaoxingStatus('重做');
assert.strictEqual(mRetry.status, TodoStatus.InProgress);
assert.strictEqual(mRetry.platformStatusText, '打回重做');

const mPeer = mapChaoxingStatus('待批阅', null, true);
assert.strictEqual(mPeer.status, TodoStatus.Completed);
assert.strictEqual(mPeer.platformStatusText, '待批阅（含互评）');

const mScored = mapChaoxingStatus('已批阅', 95.5, false);
assert.strictEqual(mScored.status, TodoStatus.Completed);
assert.strictEqual(mScored.platformStatusText, '已批阅 · 95.5 分');

const mTodo = mapChaoxingStatus('待做');
assert.strictEqual(mTodo.status, TodoStatus.NotStarted);
assert.strictEqual(mTodo.platformStatusText, '未提交');

assert.strictEqual(pickBetterChaoxingStatus('待批阅', '打回重做'), '打回重做');
assert.strictEqual(pickBetterChaoxingStatus('已提交', '已提交'), '已提交');

const coursePageHtml = '<a href="/mooc2-ans/work/getAllWork?courseId=101&classId=202&cpi=303&enc=abc123&amp;ut=s">作业</a>';
const workListUrl = extractWorkListUrlFromCoursePage(coursePageHtml);
assert.strictEqual(workListUrl, 'https://mooc1-2.chaoxing.com/mooc2-ans/work/getAllWork?courseId=101&classId=202&cpi=303&enc=abc123&ut=s');

const courseWorksHtml = `
<div class="ulDiv"><ul>
  <li data="7001">
    <a title="实验报告一">实验报告一</a>
    <span>开始时间：</span>2026-04-01 08:00
    <span>截止时间：</span>2026-04-28 23:59
    <span>作业状态：</span><strong>已批阅</strong>
    <div class="titOper"><span>96 分</span></div>
  </li>
  <li data="7002">
    <a title="补充作业二">补充作业二</a>
    <span>开始时间：</span>2026-04-10 09:00
    <span>截止时间：</span>2026-05-05 22:00
    <span>作业状态：</span><strong>待批阅</strong>
    <span class="huping">互评</span>
  </li>
</ul></div>`;
const parsedWorks = parseChaoxingCourseWorks(courseWorksHtml, 101, '高等数学', workListUrl);
assert.strictEqual(parsedWorks.length, 2);
assert.strictEqual(parsedWorks[0].workId, 7001);
assert.strictEqual(parsedWorks[0].score, 96);
assert.strictEqual(parsedWorks[1].hasHuping, true);

const noticeJson = JSON.stringify({
  notices: {
    lastGetId: 'nid-99',
    lastPage: 1,
    list: [
      {
        idCode: 'n-work-1',
        title: '您有一个学习任务,请及时查看',
        content: '课程名称：《高等数学》\n任务名称：实验报告一\n开始时间：2026-04-01 08:00\n结束时间：2026-04-28 23:59',
        createrName: '张老师',
        sendTime: '2026-04-01 08:05',
        isread: 0,
        attachment: JSON.stringify([{ att_web: { examOrWork: 'work', examOrWorkId: 7001, courseId: 101 } }])
      },
      {
        idCode: 'n-exam-1',
        title: '考试通知',
        content: '课程名称：线性代数\n考试时间：12-28 09:00 至 01-05 18:00',
        createrName: '李老师',
        sendTime: '2026-12-20 10:00',
        isread: 0,
        attachment: JSON.stringify([{ att_web: { examOrWork: 'exam', examOrWorkId: 8001, courseId: 202 } }])
      },
      {
        idCode: 'n-ann-1',
        title: '您有一个学习任务,请及时查看',
        content: '课程名称：大学物理\n任务名称：第5周线下实验预习要求\n请各位同学提前下载实验指导书。',
        createrName: '王老师',
        sendTime: '2026-04-12 14:00',
        isread: 1
      }
    ]
  }
});
const noticePage = parseChaoxingNoticeList(noticeJson);
assert.strictEqual(noticePage.lastGetId, 'nid-99');
assert.strictEqual(noticePage.lastPage, 1);
assert.strictEqual(noticePage.items.length, 3);
assert.strictEqual(noticePage.items[0].isWorkOrExam, true);
assert.strictEqual(noticePage.items[0].title, '实验报告一');
assert.strictEqual(noticePage.items[1].workOrExamKind, 'exam');
assert.ok(noticePage.items[1].taskEndAt > noticePage.items[1].taskStartAt, 'cross-year exam endAt bumps year');
assert.strictEqual(noticePage.items[2].isWorkOrExam, false);
assert.strictEqual(noticePage.items[2].title, '第5周线下实验预习要求');

const stuWorkHtml = `
<ul>
  <li data="https://mooc1-api.chaoxing.com/mooc-ans/android/mtaskmsgspecial?taskrefId=7001&courseId=101"
      aria-label="作业名称实验报告一作业状态待批阅所属课程《高等数学》剩余时间3天2小时"></li>
</ul>`;
const examHtml = `
<ul>
  <li data="/exam-ans/exam/phone/task-exam?taskrefId=8001&courseId=0"
      aria-label='考试名称：期末考试; 考试状态：未开始; 剩余时间：5天'></li>
</ul>`;
const baseHws = parseChaoxingTasks(stuWorkHtml, false, Date.now());
assert.strictEqual(baseHws[0].sourceUrl, CHAOXING_HOMEWORK_LIST_URL, 'should not use android-only mtaskmsgspecial link');
const baseExams = parseChaoxingTasks(examHtml, true, Date.now());

const mergedAll = mergeChaoxingAll(baseHws, baseExams, parsedWorks, noticePage.items, { 101: workListUrl });
const hw7001 = mergedAll.find((i) => i.id === 'hw-cx-work-7001');
assert.ok(hw7001);
assert.strictEqual(hw7001.status, TodoStatus.Completed);
assert.strictEqual(hw7001.statusText(), '已批阅 · 96 分');
assert.strictEqual(hw7001.deadlineAnchor, null, 'exact due clears relative anchor');
assert.strictEqual(hw7001.sourceUrl, workListUrl);

const hw7002 = mergedAll.find((i) => i.id === 'hw-cx-work-7002');
assert.ok(hw7002, 'work/getAllWork adds missing homework');
assert.strictEqual(hw7002.statusText(), '待批阅（含互评）');

const ex8001 = mergedAll.find((i) => i.id === 'hw-cx-exam-8001');
assert.ok(ex8001);
assert.strictEqual(ex8001.courseName, '线性代数');
assert.strictEqual(ex8001.deadlineAnchor, null);

const ann = mergedAll.find((i) => i.id === 'ann-cx-n-ann-1');
assert.ok(ann);
assert.strictEqual(ann.kind, TodoKind.Announcement);
assert.strictEqual(ann.source(), TodoSource.Chaoxing);
assert.strictEqual(ann.title, '第5周线下实验预习要求');

const roundTripped = TodoItem.from(JSON.parse(JSON.stringify(hw7001)));
assert.strictEqual(roundTripped.statusText(), '已批阅 · 96 分');

// 4. YktPptService course/class name separation
const cNormal = buildPptCourseItem(1001, '信号与系统', '2026年 秋 通信2503', 88, 3214, 202601, false);
assert.strictEqual(cNormal.name, '信号与系统');
assert.strictEqual(cNormal.className, '2026年 秋 通信2503');

const cFallback = buildPptCourseItem(1002, '', '2026年 秋 通信2503', 89, 3214, 202601, false);
assert.strictEqual(cFallback.name, '2026年 秋 通信2503');
assert.strictEqual(cFallback.className, '');

const cSame = buildPptCourseItem(1003, '数字逻辑', '数字逻辑', 90, 3214, 202601, true);
assert.strictEqual(cSame.name, '数字逻辑');
assert.strictEqual(cSame.className, '');
assert.strictEqual(cSame.isArchived, true);

console.log('雨课堂历史课件 PPT 解析/PDF/PPTX 导出与学习通全链路增强测试通过');
