require('../tools/test-runtime.cjs');
const assert = require('assert');
const fs = require('fs');
const path = require('path');

const {
  formatWeekdaySelection,
  formatWeekSelection,
  parseWeekdaySelection,
  parseWeekSelection,
  PeriodSlot,
  WeekParity
} = require('../entry/src/main/ets/model/Schedule.ets');
const { ScheduleTextParser } = require('../entry/src/main/ets/service/ScheduleTextParser.ets');
const {
  GITEA_RELEASE_API,
  GITEA_RELEASE_PAGE,
  GITHUB_RELEASE_API,
  GITHUB_RELEASE_PAGE,
  parseReleaseListForHap
} = require('../entry/src/main/ets/service/UpdateMetadata.ets');

function slot(period, start, end) {
  const s = new PeriodSlot();
  s.period = period;
  s.startTime = start;
  s.endTime = end;
  return s;
}

const periods = [
  slot(1, '08:00', '08:45'),
  slot(2, '08:55', '09:40'),
  slot(3, '10:00', '10:45'),
  slot(4, '10:55', '11:40')
];

// 1. ScheduleTextParser: BOM + WakeUp 7-col CSV + custom header order + merged periods + multi-segment weeks + weekdays
const wakeupCsv = '\uFEFF课程名称,星期,开始节数,结束节数,老师,地点,周数\n' +
  '高等数学,Monday,1,2,张老师,一教101,"1-8、10-16单"\n' +
  '大学英语,礼拜三,3,4,李老师,二教202,"1-16周(双)"\n' +
  '体育,Fri,1,2,王老师,操场,"1,3,5,7"';

const wakeupItems = ScheduleTextParser.parse(wakeupCsv, periods);
assert.strictEqual(wakeupItems.length, 4);
assert.strictEqual(wakeupItems[0].name, '高等数学');
assert.strictEqual(wakeupItems[0].weekday, 1);
assert.strictEqual(wakeupItems[0].startPeriod, 1);
assert.strictEqual(wakeupItems[0].endPeriod, 2);
assert.strictEqual(wakeupItems[0].startWeek, 1);
assert.strictEqual(wakeupItems[0].endWeek, 8);
assert.strictEqual(wakeupItems[0].weekParity, WeekParity.Odd);
assert.strictEqual(wakeupItems[0].startTime, '08:00');
assert.strictEqual(wakeupItems[0].endTime, '09:40');

assert.strictEqual(wakeupItems[1].name, '高等数学');
assert.strictEqual(wakeupItems[1].startWeek, 10);
assert.strictEqual(wakeupItems[1].endWeek, 16);
assert.strictEqual(wakeupItems[1].weekParity, WeekParity.Odd);

assert.strictEqual(wakeupItems[2].name, '大学英语');
assert.strictEqual(wakeupItems[2].weekday, 3);
assert.strictEqual(wakeupItems[2].weekParity, WeekParity.Even);

assert.strictEqual(wakeupItems[3].name, '体育');
assert.strictEqual(wakeupItems[3].weekday, 5);
assert.strictEqual(wakeupItems[3].startWeek, 1);
assert.strictEqual(wakeupItems[3].endWeek, 7);
assert.strictEqual(wakeupItems[3].weekParity, WeekParity.Odd);

// Custom column order with merged period range (1-2) and note/credit
const customOrderCsv = '星期,节次,课程名称,周数,地点,老师,学分,备注\n' +
  '二,3-4,操作系统,1-16,实验楼402,赵老师,3.5,"上机带电脑"';
const customItems = ScheduleTextParser.parse(customOrderCsv, periods);
assert.strictEqual(customItems.length, 1);
assert.strictEqual(customItems[0].weekday, 2);
assert.strictEqual(customItems[0].startPeriod, 3);
assert.strictEqual(customItems[0].endPeriod, 4);
assert.strictEqual(customItems[0].credit, 3.5);
assert.strictEqual(customItems[0].note, '上机带电脑');

// exportCsv round-trip import
const exported = ScheduleTextParser.exportCsv(wakeupItems);
assert.ok(exported.startsWith('课程名称,星期,开始节数,结束节数,老师,地点,周数,开始时间,结束时间'));
const reimported = ScheduleTextParser.parse(exported, periods);
assert.strictEqual(reimported.length, wakeupItems.length);
assert.strictEqual(reimported[0].name, '高等数学');
assert.strictEqual(reimported[0].weekParity, WeekParity.Odd);
assert.strictEqual(reimported[2].weekParity, WeekParity.Even);

// 2. Schedule.ets week & weekday visual selection helpers
assert.strictEqual(parseWeekSelection('').length, 20);
assert.strictEqual(formatWeekSelection(parseWeekSelection('')), '');
assert.deepStrictEqual(parseWeekSelection('1-4,8-9'), [1, 2, 3, 4, 8, 9]);
assert.strictEqual(formatWeekSelection([1, 2, 3, 4, 8, 9, 10, 12]), '1-4,8-10,12');
assert.deepStrictEqual(parseWeekSelection('1-8单'), [1, 3, 5, 7]);
assert.deepStrictEqual(parseWeekSelection('1-8双'), [2, 4, 6, 8]);

assert.deepStrictEqual(parseWeekdaySelection(''), [1, 2, 3, 4, 5, 6, 7]);
assert.strictEqual(formatWeekdaySelection([1, 2, 3, 4, 5, 6, 7]), '');
assert.deepStrictEqual(parseWeekdaySelection('1,3,5'), [1, 3, 5]);
assert.strictEqual(formatWeekdaySelection([5, 1, 3, 2, 4]), '1,2,3,4,5');

// 3. UpdateMetadata.parseReleaseListForHap
assert.ok(GITEA_RELEASE_API.startsWith('https://git.pigeon-lin.top/'));
assert.ok(GITHUB_RELEASE_API.startsWith('https://api.github.com/'));
assert.ok(GITEA_RELEASE_PAGE.startsWith('https://git.pigeon-lin.top/'));
assert.ok(GITHUB_RELEASE_PAGE.startsWith('https://github.com/'));

const giteaListJson = JSON.stringify([
  {
    tag_name: 'v1.9.0-beta',
    prerelease: true,
    assets: [{ name: 'beta.hap', browser_download_url: 'https://git.pigeon-lin.top/lin/UniversityToDO_HarmonyOS/releases/download/v1.9.0-beta/beta.hap' }]
  },
  {
    tag_name: 'v1.8.2',
    draft: true,
    assets: [{ name: 'draft.hap', browser_download_url: 'https://git.pigeon-lin.top/lin/UniversityToDO_HarmonyOS/releases/download/v1.8.2/draft.hap' }]
  },
  {
    tag_name: 'v1.8.1',
    assets: [{ name: 'app-1.8.1.hap', browser_download_url: 'https://git.pigeon-lin.top/lin/UniversityToDO_HarmonyOS/releases/download/v1.8.1/app-1.8.1.hap' }]
  },
  {
    tag_name: 'v1.8.3',
    assets: [{ name: 'app-1.8.3.hap', browser_download_url: 'https://git.pigeon-lin.top/lin/UniversityToDO_HarmonyOS/releases/download/v1.8.3/app-1.8.3.hap' }]
  }
]);
const giteaPicked = parseReleaseListForHap(giteaListJson, '1.8.0', 'gitea');
assert.ok(giteaPicked);
assert.strictEqual(giteaPicked.version, '1.8.3');

const githubListJson = JSON.stringify([
  {
    tag_name: 'v1.8.4',
    assets: [
      { name: 'notes.txt', browser_download_url: 'https://github.com/linpigeon/UniversityToDO_HarmonyOS/releases/download/v1.8.4/notes.txt' },
      { name: 'entry.hap', browser_download_url: 'https://objects.githubusercontent.com/github-production-release-asset/entry.hap' }
    ]
  }
]);
const githubPicked = parseReleaseListForHap(githubListJson, '1.8.0', 'github');
assert.ok(githubPicked);
assert.strictEqual(githubPicked.version, '1.8.4');

assert.throws(() => parseReleaseListForHap(JSON.stringify([
  { tag_name: 'v2.0.0', assets: [{ name: 'evil.hap', browser_download_url: 'https://evil.example.com/evil.hap' }] }
]), '1.8.0', 'github'), /不受信任/);

assert.strictEqual(parseReleaseListForHap(giteaListJson, '1.8.3', 'gitea'), null);

// 4. Obfuscation whitelist check
const obfRules = fs.readFileSync(path.resolve(__dirname, '../entry/obfuscation-rules.txt'), 'utf8');
for (const prop of ['activeWeeks', 'activeWeekdays', 'locationKeywords', 'periodSchedules']) {
  assert.ok(new RegExp(`^${prop}$`, 'm').test(obfRules), `obfuscation-rules.txt missing ${prop}`);
}

console.log('智能表头 CSV 课表导入导出、作息条件编解码与多源更新解析测试通过');
