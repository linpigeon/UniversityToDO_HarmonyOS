require('../tools/test-runtime.cjs');
const assert = require('assert');
const crypto = require('crypto');
const fs = require('fs');
const Module = require('module');
const os = require('os');
const path = require('path');
const zlib = require('zlib');

const httpRequests = [];
let mockHttpHandler = async () => ({ responseCode: 200, result: '{}' });

const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.AbilityKit') {
    return {};
  }
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST' },
        HttpDataType: { STRING: 'STRING' },
        createHttp: () => ({
          request: async (url, options) => {
            httpRequests.push({ url, options });
            return mockHttpHandler(url, options);
          },
          destroy: () => {}
        })
      }
    };
  }
  if (name === '@kit.CoreFileKit') {
    return {
      fileIo: {
        OpenMode: {
          READ_ONLY: 0,
          WRITE_ONLY: 1,
          READ_WRITE: 2,
          CREATE: 64,
          TRUNC: 512
        },
        accessSync: (p) => fs.existsSync(p),
        statSync: (p) => fs.statSync(p),
        openSync: (p, flags) => {
          let mode = 'r';
          if ((flags & 64) !== 0 && (flags & 512) !== 0) {
            mode = 'w';
          } else if ((flags & 1) !== 0) {
            mode = 'w';
          }
          return { fd: fs.openSync(p, mode) };
        },
        writeSync: (fd, buf) => {
          const view = buf instanceof ArrayBuffer ? Buffer.from(buf) : Buffer.from(buf.buffer || buf);
          return fs.writeSync(fd, view);
        },
        readSync: (fd, buf) => {
          const target = Buffer.from(buf);
          const n = fs.readSync(fd, target, 0, target.length, null);
          return n;
        },
        closeSync: (obj) => fs.closeSync(obj.fd),
        renameSync: (from, to) => fs.renameSync(from, to),
        unlinkSync: (p) => fs.unlinkSync(p)
      }
    };
  }
  return originalLoad.call(this, name, ...args);
};

const {
  AdaptFeedbackRequest,
  gzipEncodeUtf8,
  redactHtmlAndUrl,
  sanitizeFeedbackUrl,
  submitAdaptFeedback
} = require('../entry/src/main/ets/service/AdaptFeedbackService.ets');

const {
  AcademicRulesPack,
  AcademicRulesService,
  checkAndApplyUpdate,
  findAcademicScriptForUrl,
  getCurrentPack,
  getExtraSchoolEntries,
  loadFromDiskOrBaseline,
  mergeHeaderKeywords,
  resetToBuiltIn,
  sha256HexUtf8
} = require('../entry/src/main/ets/service/AcademicRulesService.ets');

const {
  loadBundledSchoolIndex,
  searchSchools
} = require('../entry/src/main/ets/service/SchoolIndexService.ets');

const {
  ExamCacheFile,
  ExamInfo
} = require('../entry/src/main/ets/model/Academic.ets');

const {
  AcademicService
} = require('../entry/src/main/ets/service/AcademicService.ets');

const {
  extractZhengfangContextPrefix,
  isLikelyZhengfangUrl,
  parseExamsAuto,
  parseGradesAuto
} = require('../entry/src/main/ets/service/UniversalAcademicParser.ets');

function loadRealContext() {
  const pbBuf = fs.readFileSync(path.join(__dirname, '..', 'entry', 'src', 'main', 'resources', 'rawfile', 'shiguang_school_index.pb'));
  const extraBuf = fs.readFileSync(path.join(__dirname, '..', 'entry', 'src', 'main', 'resources', 'rawfile', 'extra_schools_directory.json'));
  return {
    resourceManager: {
      getRawFileContentSync: (name) => {
        if (name === 'shiguang_school_index.pb') {
          return new Uint8Array(pbBuf);
        }
        if (name === 'extra_schools_directory.json') {
          return new Uint8Array(extraBuf);
        }
        throw new Error(`Unexpected rawfile: ${name}`);
      }
    }
  };
}

(async () => {
  // 1. AdaptFeedbackService: URL sanitization, HTML PII redaction & RFC 1952 Gzip
  assert.strictEqual(
    sanitizeFeedbackUrl('https://alice:secret@jw.example.edu.cn:8443/jwglxt/kscx?ticket=ST-999#tab'),
    'https://jw.example.edu.cn:8443/jwglxt/kscx'
  );

  const sampleHtml = [
    '<html><head><script>window.analyticsSecret="xyz";</script></head><body>',
    '<input type="hidden" name="__VIEWSTATE" value="VERY_SECRET_VIEWSTATE_123456" />',
    '<input type="hidden" name="_csrf" value="csrf_secret_abc" />',
    '<script>var businessHours = [{"jc":1}];</script>',
    '<div>学号：2023110099 姓名：王小明 身份证号：440402200401011234 手机：13800138000 邮箱：xiaoming@example.edu.cn</div>',
    '<div>Cookie: JSESSIONID=ABCDE12345; CASTGC=TGT-123456</div>',
    '<div>{"xh":"2023110099","xm":"王小明","token":"secret_tok","kcmc":"高等数学"}</div>',
    '<table><tr><th>课程名称</th><th>成绩</th></tr><tr><td>数据结构</td><td>96</td></tr></table>',
    '<!--__UTODO_FRAME__-->',
    '<!-- FRAME: https://jw.example.edu.cn/sub -->',
    '<p>第二帧内容</p></body></html>'
  ].join('\n');

  const redacted = redactHtmlAndUrl(
    sampleHtml,
    'https://jw.example.edu.cn/cjcx?xh=2023110099#top',
    true
  );
  assert.strictEqual(redacted.sanitizedUrl, 'https://jw.example.edu.cn/cjcx');
  assert.strictEqual(redacted.frameCount, 3);
  assert.ok(!redacted.sanitizedHtml.includes('analyticsSecret'));
  assert.ok(redacted.sanitizedHtml.includes('businessHours'), 'should preserve business script');
  assert.ok(!redacted.sanitizedHtml.includes('VERY_SECRET_VIEWSTATE_123456'));
  assert.ok(!redacted.sanitizedHtml.includes('csrf_secret_abc'));
  assert.ok(!redacted.sanitizedHtml.includes('ABCDE12345'));
  assert.ok(!redacted.sanitizedHtml.includes('2023110099'));
  assert.ok(!redacted.sanitizedHtml.includes('王小明'));
  assert.ok(!redacted.sanitizedHtml.includes('440402200401011234'));
  assert.ok(!redacted.sanitizedHtml.includes('13800138000'));
  assert.ok(!redacted.sanitizedHtml.includes('xiaoming@example.edu.cn'));
  assert.ok(redacted.sanitizedHtml.includes('<td>85</td>'), 'numeric score should be masked to 85');
  assert.ok(redacted.sanitizedHtml.includes('高等数学'));

  const gzInput = '测试 Gzip 中文与 HTML <!doctype html><div>课表反馈样本</div>';
  const gzBytes = gzipEncodeUtf8(gzInput);
  const gunzipped = zlib.gunzipSync(Buffer.from(gzBytes)).toString('utf8');
  assert.strictEqual(gunzipped, gzInput);

  httpRequests.length = 0;
  mockHttpHandler = async () => ({
    responseCode: 200,
    result: JSON.stringify({ ok: true, id: 42, ticketNo: 'FB-2026-042', message: 'received' })
  });
  const fbReq = new AdaptFeedbackRequest();
  fbReq.schoolName = '测试大学';
  fbReq.category = 'exams';
  fbReq.pageUrl = redacted.sanitizedUrl;
  fbReq.html = redacted.sanitizedHtml;
  const fbResp = await submitAdaptFeedback(fbReq, 'https://feeback.pigeon-lin.top');
  assert.strictEqual(fbResp.ok, true);
  assert.strictEqual(fbResp.ticketNo, 'FB-2026-042');
  assert.strictEqual(httpRequests[0].url, 'https://feeback.pigeon-lin.top/v1/adapt-feedback');
  assert.strictEqual(httpRequests[0].options.header['Content-Encoding'], 'gzip');
  const uploadedPayload = JSON.parse(zlib.gunzipSync(Buffer.from(httpRequests[0].options.extraData)).toString('utf8'));
  assert.strictEqual(uploadedPayload.schoolName, '测试大学');

  // 2. AcademicRulesService: SHA-256, in-memory apply, hotfix schools & update rollback
  for (const sample of ['', 'abc', '{"rulesVersion":"2026.05.1","note":"测试中文"}']) {
    const expected = crypto.createHash('sha256').update(sample, 'utf8').digest('hex');
    assert.strictEqual(sha256HexUtf8(sample), expected);
  }

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'utodo-rules-'));
  resetToBuiltIn(tmpDir);

  const packPayload = {
    schemaVersion: 1,
    rulesVersion: '2026.04.9-hotfix',
    updatedAt: '2026-04-20',
    extraSchools: [
      {
        id: 'hotfix_test_univ',
        name: '星辰测试学院',
        initial: 'X',
        resourceFolder: 'xingchen',
        adapters: [
          {
            adapterId: 'xc_01',
            adapterName: '星辰测试学院教务',
            category: 2,
            importUrl: 'https://jw.xingchen.edu.cn/login',
            inlineScript: '/* hotfix */'
          }
        ]
      }
    ],
    examHeaderAliases: {
      location: ['试室名称']
    },
    gradeHeaderAliases: {
      grade: ['综合评定']
    },
    schoolAcademicScripts: [
      {
        id: 'rule_xc',
        name: '星辰教务',
        hostPattern: '*.xingchen.edu.cn',
        examPagePath: '/kw/exam.html',
        gradePagePath: '/cj/grade.html',
        examScript: 'window.__utAcademicResult={done:true,ok:true,items:[]};',
        gradeScript: 'window.__utAcademicResult={done:true,ok:true,grades:[],allGrades:[]};'
      }
    ]
  };
  const packJson = JSON.stringify(packPayload);
  const badManifest = {
    rulesVersion: '2026.04.9-hotfix',
    sha256: '0000000000000000000000000000000000000000000000000000000000000000',
    downloadUrl: '/v1/academic-rules/latest'
  };
  mockHttpHandler = async (url) => {
    if (url.endsWith('/manifest')) {
      return { responseCode: 200, result: JSON.stringify(badManifest) };
    }
    return { responseCode: 200, result: packJson };
  };
  const rejected = await checkAndApplyUpdate(tmpDir, 'https://feeback.pigeon-lin.top', false);
  assert.strictEqual(rejected.ok, false);
  assert.ok(rejected.message.includes('SHA-256'));

  const goodManifest = {
    rulesVersion: '2026.04.9-hotfix',
    updatedAt: '2026-04-20',
    sha256: crypto.createHash('sha256').update(packJson, 'utf8').digest('hex'),
    downloadUrl: '/v1/academic-rules/latest',
    changelog: '新增星辰学院适配'
  };
  mockHttpHandler = async (url) => {
    if (url.endsWith('/manifest')) {
      return { responseCode: 200, result: JSON.stringify(goodManifest) };
    }
    return { responseCode: 200, result: packJson };
  };
  const updated = await checkAndApplyUpdate(tmpDir, 'https://feeback.pigeon-lin.top', false);
  assert.strictEqual(updated.ok, true);
  assert.strictEqual(updated.updated, true);
  assert.strictEqual(updated.rulesVersion, '2026.04.9-hotfix');
  assert.ok(fs.existsSync(path.join(tmpDir, 'academic-rules-pack.json')));

  const mergedLoc = mergeHeaderKeywords('exam', 'location', ['考场', '地点']);
  assert.strictEqual(mergedLoc[0], '试室名称');
  assert.strictEqual(getExtraSchoolEntries().length, 1);
  const matchedRule = findAcademicScriptForUrl('https://jw.xingchen.edu.cn/index.jsp');
  assert.ok(matchedRule !== null);
  assert.strictEqual(matchedRule.examPagePath, '/kw/exam.html');

  // Verify SchoolIndexService dynamically merges hotfix extra schools
  const fullIndex = loadBundledSchoolIndex(loadRealContext());
  const hotfixHits = searchSchools(fullIndex, '星辰测试学院', '');
  assert.ok(hotfixHits.some((s) => s.name === '星辰测试学院'));

  // Reload from disk verifies persistence
  AcademicRulesService.applyPackInMemory(new AcademicRulesPack());
  const reloaded = loadFromDiskOrBaseline(tmpDir);
  assert.strictEqual(reloaded.rulesVersion, '2026.04.9-hotfix');

  // 3. UniversalAcademicParser + AcademicService subpath + manual exam preservation
  assert.strictEqual(extractZhengfangContextPrefix('https://jw.test.edu.cn/jwglxt/xtgl/login_slogin.html'), '/jwglxt');
  assert.strictEqual(extractZhengfangContextPrefix('https://jw.zcst.edu.cn/xtgl/login_slogin.html'), '');
  assert.ok(AcademicService.examUrl('https://jw.test.edu.cn/jwglxt/xtgl/login_slogin.html').endsWith('/jwglxt/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105&layout=default'));
  assert.ok(AcademicService.gradeUrl('https://jw.test.edu.cn/jwglxt/xtgl/login_slogin.html').endsWith('/jwglxt/cjcx/cjcx_cxDgXscj.html?gnmkdm=N305005&layout=default'));
  assert.strictEqual(isLikelyZhengfangUrl('https://jw.test.edu.cn/jwglxt/xtgl/login_slogin.html'), true);
  assert.strictEqual(isLikelyZhengfangUrl('https://jw.ntss.edu.cn/new/student/index'), false);

  // Jinzhi JSON exams
  const jinzhiExams = parseExamsAuto(
    'https://ehall.example.edu.cn/jwapp/sys/kscx/exam.do',
    JSON.stringify({
      datas: {
        cxwdksap: {
          rows: [
            { KCMC: '大学物理', KSSJ: '2026-06-22 14:30-16:30', JASMC: '教学楼A302', ZWH: '18', XNM: '2025', XQMMC: '2' }
          ]
        }
      }
    }),
    2025,
    2
  );
  assert.strictEqual(jinzhiExams.items.length, 1);
  assert.strictEqual(jinzhiExams.items[0].courseName, '大学物理');
  assert.strictEqual(jinzhiExams.items[0].location, '教学楼A302');
  assert.strictEqual(jinzhiExams.items[0].seatNumber, '18');
  assert.ok(jinzhiExams.items[0].startAt > 0 && jinzhiExams.items[0].endAt > jinzhiExams.items[0].startAt);

  // Generic HTML table exams using hotfix header alias ('试室名称') inside iframe
  const htmlExams = parseExamsAuto(
    'https://jw.xingchen.edu.cn/kw/exam.html',
    '<html><body><div>非考试表格</div><!--__UTODO_FRAME__--><table><tr><th>课程</th><th>考试时间</th><th>试室名称</th><th>座号</th></tr>' +
    '<tr><td>编译原理</td><td>2026年06月25日 09:00-11:00</td><td>实验楼501</td><td>09</td></tr></table></body></html>',
    2025,
    2
  );
  assert.strictEqual(htmlExams.items.length, 1);
  assert.strictEqual(htmlExams.items[0].courseName, '编译原理');
  assert.strictEqual(htmlExams.items[0].location, '实验楼501');

  // Generic HTML grades using hotfix header alias ('综合评定')
  const htmlGrades = parseGradesAuto(
    'https://jw.xingchen.edu.cn/cj/grade.html',
    '<table><tr><th>科目</th><th>学分</th><th>综合评定</th><th>课程绩点</th><th>学年学期</th></tr>' +
    '<tr><td>编译原理</td><td>3.5</td><td>90</td><td>4.0</td><td>2025-2026-2</td></tr>' +
    '<tr><td>计算机网络</td><td>2.5</td><td>80</td><td>3.0</td><td>2025-2026-2</td></tr></table>',
    2025,
    2
  );
  assert.strictEqual(htmlGrades.items.length, 2);
  assert.strictEqual(htmlGrades.items[0].academicYear, 2025);
  assert.strictEqual(htmlGrades.items[0].semester, 2);
  assert.strictEqual(htmlGrades.stats.earnedCredits, 6);
  assert.strictEqual(htmlGrades.stats.averageScore, 85);

  // Reset rules removes disk file and hotfix aliases
  resetToBuiltIn(tmpDir);
  assert.ok(!fs.existsSync(path.join(tmpDir, 'academic-rules-pack.json')));
  assert.strictEqual(getCurrentPack().extraSchools.length, 0);
  assert.ok(!mergeHeaderKeywords('exam', 'location', ['考场']).includes('试室名称'));
  fs.rmSync(tmpDir, { recursive: true, force: true });

  // ExamCacheFile round-trip preserves id and isManual
  const manualExam = new ExamInfo();
  manualExam.id = 'manual-1';
  manualExam.academicYear = 2025;
  manualExam.semester = 2;
  manualExam.courseName = '英语六级模考';
  manualExam.isManual = true;
  const cacheObj = new ExamCacheFile();
  cacheObj.items = [manualExam];
  const restoredCache = ExamCacheFile.from(JSON.parse(JSON.stringify(cacheObj)));
  assert.strictEqual(restoredCache.items[0].id, 'manual-1');
  assert.strictEqual(restoredCache.items[0].isManual, true);

  console.log('适配反馈脱敏/Gzip、规则包热更新/SHA-256、通用考试成绩解析与手动考试保留测试通过');
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
