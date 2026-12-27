import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';

function decodeEntityName(entity: string): string | null {
  if (entity === 'amp') return '&';
  if (entity === 'lt') return '<';
  if (entity === 'gt') return '>';
  if (entity === 'quot') return '"';
  if (entity === 'apos') return "'";
  if (entity === 'nbsp') return ' ';
  if (entity.startsWith('#x')) return String.fromCharCode(parseInt(entity.substring(2), 16));
  if (entity.startsWith('#')) return String.fromCharCode(Number(entity.substring(1)));
  return null;
}

export function decodeHtml(value: string): string {
  const decoded = value.replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos|nbsp);/g,
    (whole: string, entity: string): string => decodeEntityName(entity) ?? whole);
  return decoded.replace(/&(amp|lt|gt|quot|apos|nbsp)$/,
    (whole: string, entity: string): string => decodeEntityName(entity) ?? whole);
}

export function cleanHtml(value: string): string {
  return decodeHtml(value.replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim();
}

function queryParameter(url: string, name: string): string {
  const match = url.match(new RegExp(`[?&]${name}=([^&]*)`));
  return match ? decodeURIComponent(match[1]) : '';
}

function segment(text: string, startMarker: string, endMarkers: string[]): string {
  const start = text.indexOf(startMarker);
  if (start < 0) {
    return '';
  }
  const from = start + startMarker.length;
  let end = text.length;
  for (const marker of endMarkers) {
    const candidate = text.indexOf(marker, from);
    if (candidate >= 0 && candidate < end) {
      end = candidate;
    }
  }
  return cleanHtml(text.substring(from, end).replace(/^[：:]/, '').replace(/[;；]\s*$/, ''));
}

function relativeMilliseconds(value: string): number | null {
  const days = value.match(/(\d+)天/);
  const hours = value.match(/(\d+)小时/);
  const minutes = value.match(/(\d+)分钟/);
  const total = (days ? Number(days[1]) : 0) * 86400000 +
    (hours ? Number(hours[1]) : 0) * 3600000 + (minutes ? Number(minutes[1]) : 0) * 60000;
  return total > 0 ? total : null;
}

export const CHAOXING_HOMEWORK_LIST_URL: string = 'https://mooc1-2.chaoxing.com/mooc2-ans/mycourse/stu-work';

export class ChaoxingStatusMapping {
  status: TodoStatus = TodoStatus.Unknown;
  platformStatusText: string = '';
}

export class ChaoxingCourseWorkItem {
  workId: number = 0;
  courseId: number = 0;
  courseName: string = '';
  title: string = '';
  status: string = '';
  startAt: number | null = null;
  dueAt: number | null = null;
  score: number | null = null;
  hasHuping: boolean = false;
  sourceUrl: string = CHAOXING_HOMEWORK_LIST_URL;
}

export class ChaoxingNoticeItem {
  idCode: string = '';
  title: string = '';
  content: string = '';
  sender: string = '';
  courseName: string = '';
  sendTime: number | null = null;
  isRead: boolean = false;
  isWorkOrExam: boolean = false;
  workOrExamKind: string = '';
  taskRefId: number = 0;
  courseId: number = 0;
  clazzId: number = 0;
  taskStartAt: number | null = null;
  taskEndAt: number | null = null;
  sourceUrl: string = 'https://notice.chaoxing.com/pc/notice/myNotice';
}

export class ChaoxingNoticePage {
  items: ChaoxingNoticeItem[] = [];
  lastGetId: string = '';
  lastPage: number = 1;
}

export class ChaoxingActivityItem {
  activeId: number = 0;
  courseId: number = 0;
  clazzId: number = 0;
  courseName: string = '';
  kind: string = '';
  title: string = '';
  status: TodoStatus = TodoStatus.NotStarted;
  platformStatusText: string = '';
  startAt: number | null = null;
  endAt: number | null = null;
  remainingMs: number | null = null;
  sourceUrl: string = '';
}

export class ChaoxingGroupSubmitStatus {
  submitted: boolean = false;
  isMarked: boolean = false;
}

export function chaoxingActiveListUrl(courseId: number, clazzId: number, fid: string,
  timestampMs: number = Date.now()): string {
  const safeFid = fid.trim().length > 0 ? fid.trim() : '0';
  const ts = Number.isFinite(timestampMs) ? Math.floor(timestampMs) : Date.now();
  return `https://mobilelearn.chaoxing.com/v2/apis/active/student/activelist?fid=${encodeURIComponent(safeFid)}&courseId=${courseId}&classId=${clazzId}&showNotStartedActive=0&_=${ts}`;
}

export function chaoxingGroupTaskDetailUrl(activeId: number, courseId: number, clazzId: number, fid: string): string {
  const safeFid = fid.trim().length > 0 ? fid.trim() : '0';
  return `https://mobilelearn.chaoxing.com/page/renwuNew/stu/taskDetailStuForAnswer_new?activeId=${activeId}&courseId=${courseId}&classId=${clazzId}&fid=${encodeURIComponent(safeFid)}&timetable=0`;
}

export function chaoxingGroupTaskMyInfoUrl(activeId: number, puid: string): string {
  return `https://mobilelearn.chaoxing.com/v2/apis/taskStu/getMyGroupInfo?activeId=${activeId}&puid=${encodeURIComponent(puid.trim())}`;
}

export function chaoxingTopicDiscussInfoUrl(activeId: number): string {
  return `https://mobilelearn.chaoxing.com/v2/apis/discuss/getTopicDiscussInfo?activeId=${activeId}`;
}

export function chaoxingActiveListPageUrl(courseId: number, clazzId: number, personId: number): string {
  return `https://mobilelearn.chaoxing.com/page/active/stuActiveList?courseid=${courseId}&clazzid=${clazzId}&cpi=${personId}&ut=s`;
}

function formatScoreNumber(score: number): string {
  const rounded = Math.round(score * 100) / 100;
  return `${rounded}`;
}

export function mapChaoxingStatus(
  rawStatus: string,
  score: number | null = null,
  hasHuping: boolean = false
): ChaoxingStatusMapping {
  const s = (rawStatus ?? '').trim();
  const mapping = new ChaoxingStatusMapping();
  if (s.includes('打回') || s.includes('重做') || s.includes('草稿') ||
    s.includes('进行中') || s.includes('作答中') || s.includes('保存')) {
    mapping.status = TodoStatus.InProgress;
  } else if (s.includes('未提交') || s.includes('未交') || s.includes('待做') ||
    s.includes('未做') || s.includes('未开始') || s.includes('过期')) {
    mapping.status = TodoStatus.NotStarted;
  } else if (s.includes('待批阅') || s.includes('批阅中') || s.includes('已提交') ||
    s.includes('已交') || s.includes('待互评') || s.includes('互评') ||
    s.includes('已批阅') || s.includes('已完成') || s.includes('已结束')) {
    mapping.status = TodoStatus.Completed;
  } else {
    mapping.status = TodoStatus.Unknown;
  }

  if (s.length === 0) {
    mapping.platformStatusText = score !== null ? `已完成 · ${formatScoreNumber(score)} 分` : '';
    return mapping;
  }
  let label = s;
  if (s === '待做' || s === '未交') {
    label = '未提交';
  } else if (s === '重做') {
    label = '打回重做';
  }
  if (score !== null) {
    mapping.platformStatusText = `${label} · ${formatScoreNumber(score)} 分`;
  } else if (hasHuping && label === '待批阅') {
    mapping.platformStatusText = '待批阅（含互评）';
  } else {
    mapping.platformStatusText = label;
  }
  return mapping;
}

export function pickBetterChaoxingStatus(stuWorkRaw: string, courseWorkRaw: string): string {
  const primary = (stuWorkRaw ?? '').trim();
  const secondary = (courseWorkRaw ?? '').trim();
  if (primary.length === 0) {
    return secondary;
  }
  if (secondary.length === 0) {
    return primary;
  }
  if (secondary.includes('重做') || secondary.includes('打回') ||
    secondary.includes('互评') || secondary.includes('已批阅')) {
    return secondary;
  }
  return primary;
}

export function extractWorkListUrlFromCoursePage(html: string): string {
  let match = /(?:href|data)\s*=\s*["']([^"'\s<>]*work\/getAllWork\?[^"'\s<>]+)["']/i.exec(html);
  if (match === null) {
    match = /(\/[^"'\s<>]*work\/getAllWork\?[^"'\s<>]+)/i.exec(html);
  }
  if (match === null) {
    return '';
  }
  const raw = decodeHtml(match[1]).trim();
  if (raw.length === 0) {
    return '';
  }
  return /^https?:\/\//i.test(raw) ? raw : `https://mooc1-2.chaoxing.com${raw}`;
}

export function parseChaoxingCourseWorks(
  html: string,
  courseId: number,
  courseName: string,
  workListUrl: string = CHAOXING_HOMEWORK_LIST_URL
): ChaoxingCourseWorkItem[] {
  const items: ChaoxingCourseWorkItem[] = [];
  let ulIdx = html.search(/<div[^>]*class=["'][^"']*ulDiv/i);
  if (ulIdx < 0) {
    ulIdx = html.search(/class=["'][^"']*ulDiv/i);
  }
  if (ulIdx < 0) {
    return items;
  }
  const ulStart = html.indexOf('<ul', ulIdx);
  if (ulStart < 0) {
    return items;
  }
  const ulEnd = html.indexOf('</ul>', ulStart);
  const ulBlock = ulEnd > ulStart ? html.substring(ulStart, ulEnd) : html.substring(ulStart);
  const fallbackUrl = workListUrl.trim().length > 0 ? workListUrl.trim() : CHAOXING_HOMEWORK_LIST_URL;

  const liRegex = /<li\b[^>]*>([\s\S]*?)<\/li>/gi;
  let liMatch = liRegex.exec(ulBlock);
  while (liMatch !== null) {
    const li = liMatch[0];
    const titleMatch = /<a\b[^>]*\btitle=["']([^"']+)["']/i.exec(li);
    const title = titleMatch !== null ? decodeHtml(titleMatch[1]).trim() : '';
    let workId = 0;
    const idAttr = /\bdata=["'](\d+)["']/i.exec(li);
    if (idAttr !== null) {
      workId = Number(idAttr[1]) || 0;
    }
    if (workId <= 0) {
      const idQuery = /[?&]workId=(\d+)/i.exec(li);
      if (idQuery !== null) {
        workId = Number(idQuery[1]) || 0;
      }
    }
    if (title.length > 0 && workId > 0) {
      const startMatch = /开始时间[：:]\s*(?:<[^>]+>\s*)*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(li);
      const dueMatch = /截止时间[：:]\s*(?:<[^>]+>\s*)*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(li);
      const statusMatch = /作业状态[：:]\s*(?:<[^>]+>\s*)*[\s\S]{0,120}?<strong[^>]*>([\s\S]*?)<\/strong>/i.exec(li);
      const status = statusMatch !== null ? cleanHtml(statusMatch[1]) : '';
      let score: number | null = null;
      const operIdx = li.toLowerCase().indexOf('titoper');
      if (operIdx >= 0) {
        const operBlock = li.substring(operIdx);
        const scoreMatch = /<span[^>]*>\s*(\d+(?:\.\d+)?)\s*分?\s*<\/span>/i.exec(operBlock);
        if (scoreMatch !== null) {
          const parsedScore = Number(scoreMatch[1]);
          if (Number.isFinite(parsedScore)) {
            score = parsedScore;
          }
        }
      }
      const work = new ChaoxingCourseWorkItem();
      work.workId = workId;
      work.courseId = courseId;
      work.courseName = courseName;
      work.title = title;
      work.status = status;
      work.startAt = startMatch !== null ? parseBeijingDate(startMatch[1]) : null;
      work.dueAt = dueMatch !== null ? parseBeijingDate(dueMatch[1]) : null;
      work.score = score;
      work.hasHuping = /class=["'][^"']*huping/i.test(li);
      work.sourceUrl = fallbackUrl;
      items.push(work);
    }
    liMatch = liRegex.exec(ulBlock);
  }
  return items;
}

function readJsonScalarText(obj: Record<string, Object | null>, key: string): string {
  const val = obj[key];
  if (typeof val === 'string') return val;
  if (typeof val === 'number' || typeof val === 'boolean') return `${val}`;
  return '';
}

function readJsonLong(obj: Record<string, Object | null>, key: string): number {
  const val = obj[key];
  if (typeof val === 'number') return Number.isFinite(val) ? Math.trunc(val) : 0;
  if (typeof val === 'string') {
    const n = Number(val.trim());
    return Number.isFinite(n) ? Math.trunc(n) : 0;
  }
  return 0;
}

function parseNoticeTimeWindow(content: string, refTime: number | null): (number | null)[] {
  if (content.trim().length === 0) {
    return [null, null];
  }
  const startMatch = /开始时间[：:]\s*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(content);
  const endMatch = /结束时间[：:]\s*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(content);
  if (startMatch !== null || endMatch !== null) {
    return [
      startMatch !== null ? parseBeijingDate(startMatch[1]) : null,
      endMatch !== null ? parseBeijingDate(endMatch[1]) : null
    ];
  }
  const examFull = /考试时间[：:]\s*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\s*至\s*(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(content);
  if (examFull !== null) {
    return [parseBeijingDate(examFull[1]), parseBeijingDate(examFull[2])];
  }
  const examShort = /考试时间[：:]\s*(\d{2}-\d{2}\s+\d{2}:\d{2})\s*至\s*(\d{2}-\d{2}\s+\d{2}:\d{2})/.exec(content);
  if (examShort !== null && refTime !== null) {
    const refDate = new Date(refTime + 8 * 3600000);
    const year = refDate.getUTCFullYear();
    const start = parseBeijingDate(`${year}-${examShort[1]}`);
    let end = parseBeijingDate(`${year}-${examShort[2]}`);
    if (start !== null && end !== null && end < start) {
      end = parseBeijingDate(`${year + 1}-${examShort[2]}`);
    }
    return [start, end];
  }
  return [null, null];
}

export function parseChaoxingNoticeList(jsonText: string): ChaoxingNoticePage {
  const page = new ChaoxingNoticePage();
  let root: Record<string, Object | null> | null = null;
  try {
    const parsed = JSON.parse(jsonText) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      root = parsed as Record<string, Object | null>;
    }
  } catch (_) {
    return page;
  }
  if (root === null) {
    return page;
  }
  const noticesObj = root['notices'];
  if (noticesObj === undefined || noticesObj === null || typeof noticesObj !== 'object' || Array.isArray(noticesObj)) {
    return page;
  }
  const notices = noticesObj as Record<string, Object | null>;
  page.lastGetId = readJsonScalarText(notices, 'lastGetId').trim();
  page.lastPage = readJsonLong(notices, 'lastPage');
  const rawList = notices['list'];
  if (!Array.isArray(rawList)) {
    return page;
  }

  const rawArray = rawList as Object[];
  for (let i = 0; i < rawArray.length; i++) {
    const rawEntry = rawArray[i];
    if (rawEntry === undefined || rawEntry === null || typeof rawEntry !== 'object') {
      continue;
    }
    const entry = rawEntry as Record<string, Object | null>;
    const idCode = readJsonScalarText(entry, 'idCode').trim() || readJsonScalarText(entry, 'uuid').trim();
    if (idCode.length === 0) {
      continue;
    }
    const rawTitle = decodeHtml(readJsonScalarText(entry, 'title')).trim();
    const content = decodeHtml(readJsonScalarText(entry, 'content'))
      .replace(/\r\n/g, '\n')
      .replace(/\r/g, '\n')
      .trim();
    const sender = decodeHtml(readJsonScalarText(entry, 'createrName')).trim();
    const sendTime = parseBeijingDate(readJsonScalarText(entry, 'sendTime'));
    const isRead = readJsonLong(entry, 'isread') === 1 || readJsonLong(entry, 'readStatus') === 1;

    let isWorkOrExam = false;
    let workOrExamKind = '';
    let taskRefId = 0;
    let courseId = 0;
    let clazzId = 0;
    let attUrl = '';

    const attRaw = readJsonScalarText(entry, 'attachment').trim();
    if (attRaw.length > 0) {
      try {
        const attArr = JSON.parse(attRaw) as Object;
        if (Array.isArray(attArr)) {
          const attArray = attArr as Object[];
          for (let j = 0; j < attArray.length; j++) {
            const attItem = attArray[j];
            if (attItem === undefined || attItem === null || typeof attItem !== 'object') continue;
            const attRec = attItem as Record<string, Object | null>;
            const webObj = attRec['att_web'];
            if (webObj !== undefined && webObj !== null && typeof webObj === 'object') {
              const web = webObj as Record<string, Object | null>;
              const kind = readJsonScalarText(web, 'examOrWork').trim().toLowerCase();
              if (kind.length > 0) {
                isWorkOrExam = true;
                workOrExamKind = kind;
              }
              const refId = readJsonLong(web, 'examOrWorkId');
              if (refId > 0) taskRefId = refId;
              const cid = readJsonLong(web, 'courseId');
              if (cid > 0) courseId = cid;
              const clz = readJsonLong(web, 'clazzId') || readJsonLong(web, 'classId');
              if (clz > 0) clazzId = clz;
              const u = readJsonScalarText(web, 'url').trim();
              if (u.length > 0 && attUrl.length === 0) attUrl = u;
            }
          }
        }
      } catch (_) {
      }
    }

    if (!isWorkOrExam && (
      rawTitle.startsWith('作业:') ||
      rawTitle.startsWith('作业：') ||
      rawTitle === '作业结束提醒' ||
      rawTitle === '考试通知'
    )) {
      isWorkOrExam = true;
      if (workOrExamKind.length === 0) {
        workOrExamKind = rawTitle.includes('考试') ? 'exam' : 'work';
      }
    }

    const courseMatch = /课程名称[：:]\s*([^\r\n,，]+)/.exec(content);
    const titleCourseMatch = /《([^》]+)》/.exec(rawTitle);
    const courseName = courseMatch !== null
      ? courseMatch[1].trim().replace(/^[《]+|[》]+$/g, '')
      : (titleCourseMatch !== null ? titleCourseMatch[1].trim() : '');

    let effectiveTitle = rawTitle;
    if (rawTitle.includes('您有一个学习任务') || rawTitle === '课程通知') {
      const taskMatch = /任务名称[：:]\s*([^\r\n]+)/.exec(content);
      if (taskMatch !== null && taskMatch[1].trim().length > 0) {
        effectiveTitle = taskMatch[1].trim();
      } else if (rawTitle === '课程通知' && courseName.length > 0) {
        effectiveTitle = `课程通知 · ${courseName}`;
      }
    }
    if (effectiveTitle.length === 0) {
      effectiveTitle = '学习通通知';
    }

    const timeWin = parseNoticeTimeWindow(content, sendTime);
    const notice = new ChaoxingNoticeItem();
    notice.idCode = idCode;
    notice.title = effectiveTitle;
    notice.content = content;
    notice.sender = sender;
    notice.courseName = courseName;
    notice.sendTime = sendTime;
    notice.isRead = isRead;
    notice.isWorkOrExam = isWorkOrExam;
    notice.workOrExamKind = workOrExamKind;
    notice.taskRefId = taskRefId;
    notice.courseId = courseId;
    notice.clazzId = clazzId;
    notice.taskStartAt = timeWin[0];
    notice.taskEndAt = timeWin[1];
    notice.sourceUrl = attUrl.length > 0 ? attUrl : 'https://notice.chaoxing.com/pc/notice/myNotice';
    page.items.push(notice);
  }
  return page;
}

function parseChaoxingActivityTimestamp(val: Object | null | undefined): number | null {
  if (val === undefined || val === null) {
    return null;
  }
  if (typeof val === 'number') {
    return Number.isFinite(val) && val > 0 ? Math.trunc(val) : null;
  }
  if (typeof val === 'string') {
    const text = val.trim();
    if (text.length === 0 || text === '0') {
      return null;
    }
    if (/^\d+$/.test(text)) {
      const numeric = Number(text);
      return Number.isFinite(numeric) && numeric > 0 ? Math.trunc(numeric) : null;
    }
    const beijing = parseBeijingDate(text);
    if (beijing !== null) {
      return beijing;
    }
    const parsed = Date.parse(text.includes('T') ? text : `${text.replace(' ', 'T')}+08:00`);
    return Number.isFinite(parsed) && parsed > 0 ? Math.trunc(parsed) : null;
  }
  return null;
}

function parseJsonObjectSafe(json: string): Record<string, Object | null> | null {
  try {
    const parsed = JSON.parse(json) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as Record<string, Object | null>;
    }
  } catch (_) {
  }
  return null;
}

function readJsonRecordField(obj: Record<string, Object | null>, key: string): Record<string, Object | null> | null {
  const val = obj[key];
  if (val !== undefined && val !== null && typeof val === 'object' && !Array.isArray(val)) {
    return val as Record<string, Object | null>;
  }
  return null;
}

export function parseChaoxingCourseActivities(
  json: string,
  courseId: number,
  clazzId: number,
  courseName: string,
  fid: string,
  personId: number
): ChaoxingActivityItem[] {
  const root = parseJsonObjectSafe(json);
  if (root === null) {
    return [];
  }
  const data = readJsonRecordField(root, 'data');
  if (data === null) {
    return [];
  }
  const rawList = data['activeList'];
  if (!Array.isArray(rawList)) {
    return [];
  }

  const result: ChaoxingActivityItem[] = [];
  const seenIds = new Set<number>();
  const rawArray = rawList as Object[];
  for (let i = 0; i < rawArray.length; i++) {
    const rawEntry = rawArray[i];
    if (rawEntry === undefined || rawEntry === null || typeof rawEntry !== 'object' || Array.isArray(rawEntry)) {
      continue;
    }
    const entry = rawEntry as Record<string, Object | null>;
    const activeId = readJsonLong(entry, 'id');
    if (activeId <= 0 || seenIds.has(activeId)) {
      continue;
    }
    const resolvedType = readJsonLong(entry, 'activeType') || readJsonLong(entry, 'type');
    if (resolvedType !== 35 && resolvedType !== 5) {
      continue;
    }
    seenIds.add(activeId);

    const kind = resolvedType === 35 ? 'group_task' : 'topic_discuss';
    const rawTitle = cleanHtml(readJsonScalarText(entry, 'nameOne'));
    const title = rawTitle.length > 0 ? rawTitle : (kind === 'group_task' ? '分组任务' : '主题讨论');
    const startAt = parseChaoxingActivityTimestamp(entry['startTime']);
    const endAt = parseChaoxingActivityTimestamp(entry['endTime']);
    const nameFour = cleanHtml(readJsonScalarText(entry, 'nameFour'));
    const remainingMs = nameFour.length > 0 ? relativeMilliseconds(nameFour) : null;
    const statusCode = readJsonLong(entry, 'status');

    const item = new ChaoxingActivityItem();
    item.activeId = activeId;
    item.courseId = courseId;
    item.clazzId = clazzId;
    item.courseName = courseName;
    item.kind = kind;
    item.title = title;
    item.startAt = startAt;
    item.endAt = endAt;
    item.remainingMs = remainingMs;
    if (statusCode === 2) {
      item.status = TodoStatus.Completed;
      item.platformStatusText = kind === 'group_task' ? '分组任务 · 已结束' : '主题讨论 · 已结束';
    } else {
      item.status = TodoStatus.NotStarted;
      item.platformStatusText = kind === 'group_task' ? '分组任务 · 未提交' : '主题讨论 · 进行中';
    }
    item.sourceUrl = kind === 'group_task'
      ? chaoxingGroupTaskDetailUrl(activeId, courseId, clazzId, fid)
      : chaoxingActiveListPageUrl(courseId, clazzId, personId);
    result.push(item);
  }
  return result;
}

export function parseChaoxingGroupTaskSubmissionStatus(json: string): ChaoxingGroupSubmitStatus {
  const result = new ChaoxingGroupSubmitStatus();
  const root = parseJsonObjectSafe(json);
  if (root === null) {
    return result;
  }
  const data = readJsonRecordField(root, 'data');
  if (data === null) {
    return result;
  }
  const taskGroupInfo = readJsonRecordField(data, 'taskGroupInfo');
  if (taskGroupInfo !== null) {
    const submitStatus = readJsonLong(taskGroupInfo, 'submitStatus');
    const stusubnum = readJsonLong(taskGroupInfo, 'stusubnum');
    const submitTime = readJsonScalarText(taskGroupInfo, 'submitTime').trim();
    if (submitStatus > 0 || stusubnum > 0 || (submitTime.length > 0 && submitTime !== '0')) {
      result.submitted = true;
    }
    const ifMark = readJsonLong(taskGroupInfo, 'ifMark');
    const ifMarkGroup = readJsonLong(taskGroupInfo, 'ifMarkGroup');
    if (ifMark > 0 || ifMarkGroup > 0) {
      result.isMarked = true;
    }
  }
  const pptUserAttend = readJsonRecordField(data, 'pptUserAttend');
  if (pptUserAttend !== null) {
    const attendStatus = readJsonLong(pptUserAttend, 'status');
    const submittime = readJsonScalarText(pptUserAttend, 'submittime').trim();
    if (attendStatus > 0 || (submittime.length > 0 && submittime !== '0')) {
      result.submitted = true;
    }
  }
  return result;
}

export function parseChaoxingTopicDiscussUrl(json: string, personId: number): string {
  const root = parseJsonObjectSafe(json);
  if (root === null) {
    return '';
  }
  const data = readJsonRecordField(root, 'data');
  if (data === null) {
    return '';
  }
  let url = readJsonScalarText(data, 'topicV3Url').trim();
  if (url.length === 0) {
    return '';
  }
  if (personId > 0) {
    url = url.replace(/([?&]cpi=)(?=&|$)/, `$1${personId}`);
  }
  return url;
}

export function parseChaoxingTasks(html: string, isExam: boolean, anchor: number): TodoItem[] {
  if (html.indexOf('<title>登录</title>') >= 0 || html.indexOf('passport2.chaoxing.com/login') >= 0) {
    throw new Error('学习通登录态已失效，请重新登录');
  }
  const result: TodoItem[] = [];
  let recognizedRows = 0;
  const rows = /<li[^>]*data="([^"]+)"[^>]*>([\s\S]*?)<\/li>/g;
  let row = rows.exec(html);
  while (row !== null) {
    const url = decodeHtml(row[1]);
    const labelMatch = row[0].match(/aria-label=["']([\s\S]*?)["']/);
    if (labelMatch && ((isExam && url.indexOf('/task-exam?') >= 0) ||
      (!isExam && url.indexOf('/mtaskmsgspecial') >= 0))) {
      recognizedRows++;
      const label = decodeHtml(labelMatch[1]);
      const title = isExam
        ? segment(label, '考试名称', ['考试状态', '剩余时间'])
        : segment(label, '作业名称', ['作业状态', '所属课程', '剩余时间']);
      const status = isExam
        ? segment(label, '考试状态', ['剩余时间'])
        : segment(label, '作业状态', ['所属课程', '剩余时间']);
      const course = isExam ? title : segment(label, '所属课程', ['剩余时间']).replace(/^[《]/, '').replace(/[》]$/, '');
      const remainingText = segment(label, '剩余时间', []);
      const taskId = queryParameter(url, 'taskrefId');
      if (title.length > 0 && taskId.length > 0) {
        const item = new TodoItem();
        item.id = `hw-cx-${isExam ? 'exam' : 'work'}-${taskId}`;
        item.kind = TodoKind.Homework;
        item.title = title;
        item.courseName = course;
        item.subject = course;
        item.classroomId = Number(queryParameter(url, 'courseId')) || 0;
        item.deadlineAnchor = anchor;
        item.remainingAtSync = relativeMilliseconds(remainingText);
        const mappedStatus = mapChaoxingStatus(status);
        item.status = mappedStatus.status;
        item.platformStatusText = mappedStatus.platformStatusText;
        const isWebWork = url.toLowerCase().includes('/work/getallwork') || url.toLowerCase().includes('/work/stu-work');
        if (isExam) {
          item.sourceUrl = url.startsWith('http') ? url : `https://mooc1-api.chaoxing.com${url}`;
        } else {
          item.sourceUrl = isWebWork
            ? (url.startsWith('http') ? url : `https://mooc1-2.chaoxing.com${url}`)
            : CHAOXING_HOMEWORK_LIST_URL;
        }
        result.push(item);
      }
    }
    row = rows.exec(html);
  }
  const emptyPage = /(暂无|没有|全部完成)[^。！？]{0,30}(作业|考试|任务|数据|事项)|全部(作业|考试|任务)已完成/.test(cleanHtml(html));
  if (recognizedRows !== result.length || (recognizedRows === 0 && !emptyPage)) {
    throw new Error(`${isExam ? '考试' : '作业'}页面格式无法识别`);
  }
  return result;
}

function parseBeijingDate(value: string): number | null {
  const match = value.match(/(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})/);
  if (!match) {
    return null;
  }
  return Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]), Number(match[4]) - 8, Number(match[5]));
}

export function parsePigaiTasks(html: string): TodoItem[] {
  if (html.indexOf('请先登录') >= 0) {
    throw new Error('批改网登录态已失效，请重新登录');
  }
  const result: TodoItem[] = [];
  let recognizedRows = 0;
  const rows = /<ul[^>]*class=["']reItemS["'][^>]*>([\s\S]*?)<\/ul>/g;
  let row = rows.exec(html);
  while (row !== null) {
    recognizedRows++;
    const block = row[1];
    const ridMatch = block.match(/[?&]c=v2&a=write&rid=(\d+)/);
    const titleMatch = block.match(/<a[^>]*href=["'][^"']*rid=\d+[^"']*["'][^>]*>([\s\S]*?)<\/a>/);
    if (ridMatch && titleMatch) {
      const columns: string[] = [];
      const columnPattern = /<li[^>]*>([\s\S]*?)<\/li>/g;
      let column = columnPattern.exec(block);
      while (column !== null) {
        columns.push(cleanHtml(column[1]));
        column = columnPattern.exec(block);
      }
      const rid = ridMatch[1];
      const item = new TodoItem();
      item.id = `hw-pg-${rid}`;
      item.kind = TodoKind.Homework;
      item.title = cleanHtml(titleMatch[1]);
      item.courseName = columns.length > 3 && columns[3].length > 0 ? columns[3] : '批改网';
      item.subject = columns.length > 4 && columns[4].length > 0
        ? columns[4].replace(/[,，]$/, '') : '批改网';
      item.classroomId = Number(rid);
      item.dueAt = columns.length > 5 ? parseBeijingDate(columns[5]) : null;
      item.status = TodoStatus.NotStarted;
      item.sourceUrl = `https://www.pigai.org/index.php?c=v2&a=write&rid=${rid}`;
      if (item.title.length > 0) {
        result.push(item);
      }
    }
    row = rows.exec(html);
  }
  const text = cleanHtml(html);
  const emptyPage = /(暂无|没有|全部完成|已完成全部)/.test(text) && /(作文|作业|写作|任务)/.test(text);
  if (recognizedRows !== result.length || (recognizedRows === 0 && !emptyPage)) {
    throw new Error('批改网页面格式无法识别');
  }
  return result;
}

function knowledgeJobCount(block: string): number {
  const inputs = block.match(/<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
  let count = 0;
  for (const input of inputs) {
    const value = input.match(/\bvalue=["'](\d+)["']/);
    if (value) {
      count += Number(value[1]);
    }
  }
  return count;
}

export function parsePendingTaskPointCount(html: string): number {
  if (html.indexOf('passport2.chaoxing.com') >= 0 || html.indexOf('用户登录') >= 0 ||
    html.indexOf('安全验证') >= 0) {
    throw new Error('登录态已失效，请重新登录');
  }
  if (html.indexOf('待完成任务点') < 0) {
    return 0;
  }
  let total = 0;
  const units = html.split(/<div[^>]*class=["'][^"']*units[^"']*["'][^>]*>/).slice(1);
  for (const unit of units) {
    const levelThree = unit.match(/<div[^>]*class=["'][^"']*levelthree[\s\S]{0,1800}?<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
    let count = 0;
    for (const block of levelThree) {
      count += knowledgeJobCount(block);
    }
    if (count === 0) {
      const levelTwo = unit.match(/<div[^>]*class=["'][^"']*leveltwo[\s\S]{0,1800}?<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
      for (const block of levelTwo) {
        count += knowledgeJobCount(block);
      }
    }
    total += count;
  }
  return total;
}
