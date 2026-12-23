import { http } from '@kit.NetworkKit';
import { DEFAULT_YKT_BASE_URL, normalizeYktBaseUrl } from '../model/AppSettings';
import { NetworkClient, isAuthExpiredError } from './NetworkClient';
import { detectDominantUniversityId, selectTermCourses, YktArchivedClassroom, YktCourse } from './SyncService';

type JsonValue = string | number | boolean | null | Object | undefined;
type JsonObject = Record<string, JsonValue>;

export class YktPptCourseItem {
  classroomId: number = 0;
  courseId: number = 0;
  universityId: number = 0;
  name: string = '';
  className: string = '';
  term: number = 0;
  isArchived: boolean = false;
}

export function buildPptCourseItem(
  classroomId: number,
  rawCourseName: string | undefined,
  rawClassName: string | undefined,
  courseId: number,
  universityId: number,
  term: number,
  isArchived: boolean
): YktPptCourseItem {
  const courseName = (rawCourseName ?? '').trim();
  const className = (rawClassName ?? '').trim();
  const item = new YktPptCourseItem();
  item.classroomId = classroomId;
  item.courseId = courseId;
  item.universityId = universityId;
  item.name = courseName.length > 0
    ? courseName
    : (className.length > 0 ? className : (isArchived ? `归档课程 ${classroomId}` : `课程 ${classroomId}`));
  item.className = courseName.length > 0 && className.length > 0 && className.toLowerCase() !== courseName.toLowerCase()
    ? className
    : '';
  item.term = term;
  item.isArchived = isArchived;
  return item;
}

export class YktPptLessonItem {
  activityId: number = 0;
  lessonId: string = '';
  classroomId: number = 0;
  universityId: number = 0;
  courseName: string = '';
  title: string = '';
  createdAt: number | null = null;
  isCoursewareCard: boolean = false;

  kindLabel(): string {
    return this.isCoursewareCard ? '课件' : '历史课堂';
  }

  dateText(): string {
    if (this.createdAt === null || this.createdAt <= 0) {
      return '未知时间';
    }
    const d = new Date(this.createdAt);
    const yyyy = d.getFullYear();
    const mm = `${d.getMonth() + 1}`.padStart(2, '0');
    const dd = `${d.getDate()}`.padStart(2, '0');
    const hh = `${d.getHours()}`.padStart(2, '0');
    const min = `${d.getMinutes()}`.padStart(2, '0');
    return `${yyyy}-${mm}-${dd} ${hh}:${min}`;
  }

  shortDateText(): string {
    if (this.createdAt === null || this.createdAt <= 0) {
      return '';
    }
    const d = new Date(this.createdAt);
    const mm = `${d.getMonth() + 1}`.padStart(2, '0');
    const dd = `${d.getDate()}`.padStart(2, '0');
    const hh = `${d.getHours()}`.padStart(2, '0');
    const min = `${d.getMinutes()}`.padStart(2, '0');
    return `${mm}-${dd} ${hh}:${min}`;
  }
}

export class YktSlideItem {
  pageNumber: number = 1;
  rawIndex: number = 0;
  imageUrl: string = '';
  thumbnailUrl: string = '';
  width: number = 0;
  height: number = 0;
  hasProblem: boolean = false;
}

export class YktPresentation {
  presentationId: string = '';
  title: string = '';
  slides: YktSlideItem[] = [];
  isPartialFallback: boolean = false;
  expectedTotalSlides: number | null = null;
  sourceNote: string = '';
}

export class YktPresentationSummary {
  id: string = '';
  title: string = '';
}

export interface YktPptActivityInput {
  id?: string | number | boolean | null;
  type?: number;
  title?: string;
  courseware_id?: string | number | boolean | null;
  create_time?: string | number | boolean | null;
}

interface RawSlideSortRow {
  seq: number;
  rawIndex: number;
  imageUrl: string;
  thumbnailUrl: string;
  width: number;
  height: number;
  hasProblem: boolean;
}

interface RawReviewSlideRow {
  index: number;
  firstTime: number;
  cover: string;
  width: number;
  height: number;
}

function flexInt(val: JsonValue): number | null {
  if (val === undefined || val === null) return null;
  if (typeof val === 'number') return Number.isFinite(val) ? Math.trunc(val) : null;
  if (typeof val === 'string') {
    const t = val.trim();
    if (t.length === 0) return null;
    const n = Number(t);
    return Number.isFinite(n) ? Math.trunc(n) : null;
  }
  return null;
}

function flexString(val: JsonValue): string {
  if (typeof val === 'string') return val.trim();
  if (typeof val === 'number' || typeof val === 'boolean') return `${val}`;
  return '';
}

function readPropCI(obj: JsonObject | null | undefined, name: string): JsonValue {
  if (obj === undefined || obj === null) return undefined;
  if (obj[name] !== undefined) return obj[name];
  const target = name.toLowerCase();
  const keys = Object.keys(obj);
  for (let i = 0; i < keys.length; i++) {
    if (keys[i].toLowerCase() === target) {
      return obj[keys[i]];
    }
  }
  return undefined;
}

function parseUnixTimestamp(raw: JsonValue): number | null {
  const num = flexInt(raw);
  if (num !== null && num > 0) {
    return num >= 1000000000000 ? num : num * 1000;
  }
  if (typeof raw === 'string' && raw.trim().length > 0) {
    const text = raw.trim();
    const parsed = Date.parse(text.includes('T') ? text : `${text.replace(' ', 'T')}+08:00`);
    return Number.isFinite(parsed) && parsed > 0 ? parsed : null;
  }
  return null;
}

export function normalizeSlideImageUrl(raw: string): string {
  const s = raw.trim();
  if (s.length === 0) return '';
  if (s.startsWith('//')) return `https:${s}`;
  if (s.toLowerCase().startsWith('http://')) return `https://${s.substring(7)}`;
  return s.toLowerCase().startsWith('https://') ? s : '';
}

export function extractLessonsFromActivities(
  activities: YktPptActivityInput[],
  classroomId: number,
  universityId: number,
  courseName: string
): YktPptLessonItem[] {
  if (!Array.isArray(activities) || activities.length === 0) {
    return [];
  }
  const result: YktPptLessonItem[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < activities.length; i++) {
    const act = activities[i];
    if (act.type !== 14 && act.type !== 2) {
      continue;
    }
    const lessonId = flexString(act.courseware_id);
    if (lessonId.length === 0) {
      continue;
    }
    const isCard = act.type === 2;
    const dedupKey = `${isCard ? 'card' : 'lesson'}:${lessonId}`;
    if (seen.has(dedupKey)) {
      continue;
    }
    seen.add(dedupKey);
    const lesson = new YktPptLessonItem();
    lesson.activityId = flexInt(act.id) ?? 0;
    lesson.lessonId = lessonId;
    lesson.classroomId = classroomId;
    lesson.universityId = universityId;
    lesson.courseName = courseName;
    const rawTitle = typeof act.title === 'string' ? act.title.trim() : '';
    lesson.title = rawTitle.length > 0 ? rawTitle : (isCard ? `课件 #${lessonId}` : `课堂 #${lessonId}`);
    lesson.createdAt = parseUnixTimestamp(act.create_time);
    lesson.isCoursewareCard = isCard;
    result.push(lesson);
  }
  result.sort((a: YktPptLessonItem, b: YktPptLessonItem): number => {
    const ta = a.createdAt ?? 0;
    const tb = b.createdAt ?? 0;
    if (ta !== tb) {
      return tb - ta;
    }
    return b.activityId - a.activityId;
  });
  return result;
}

export function parseLessonSummaryPresentations(data: Object | null | undefined): YktPresentationSummary[] {
  if (data === undefined || data === null || typeof data !== 'object') {
    return [];
  }
  const arr = readPropCI(data as JsonObject, 'presentations');
  if (!Array.isArray(arr)) {
    return [];
  }
  const list: YktPresentationSummary[] = [];
  const seen = new Set<string>();
  const items = arr as JsonValue[];
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item === undefined || item === null || typeof item !== 'object') {
      continue;
    }
    const obj = item as JsonObject;
    const id = flexString(readPropCI(obj, 'id')) ||
      flexString(readPropCI(obj, 'presentationId')) ||
      flexString(readPropCI(obj, 'presentation_id'));
    if (id.length === 0 || seen.has(id)) {
      continue;
    }
    seen.add(id);
    const summary = new YktPresentationSummary();
    summary.id = id;
    summary.title = flexString(readPropCI(obj, 'title')) || flexString(readPropCI(obj, 'name'));
    list.push(summary);
  }
  return list;
}

export function parsePresentationSlides(data: Object | null | undefined): YktSlideItem[] {
  if (data === undefined || data === null || typeof data !== 'object') {
    return [];
  }
  const arr = readPropCI(data as JsonObject, 'slides');
  if (!Array.isArray(arr)) {
    return [];
  }
  const raw: RawSlideSortRow[] = [];
  const distinctIndices = new Set<number>();
  const items = arr as JsonValue[];
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item === undefined || item === null || typeof item !== 'object') {
      continue;
    }
    const obj = item as JsonObject;
    const cover = normalizeSlideImageUrl(
      flexString(readPropCI(obj, 'cover')) ||
      flexString(readPropCI(obj, 'coverAlt')) ||
      flexString(readPropCI(obj, 'cover_alt')) ||
      flexString(readPropCI(obj, 'url')) ||
      flexString(readPropCI(obj, 'img'))
    );
    if (cover.length === 0) {
      continue;
    }
    const thumb = normalizeSlideImageUrl(
      flexString(readPropCI(obj, 'thumbnail')) ||
      flexString(readPropCI(obj, 'thumb')) ||
      flexString(readPropCI(obj, 'coverAlt'))
    ) || cover;
    const rawIdx = flexInt(readPropCI(obj, 'index')) ?? flexInt(readPropCI(obj, 'page')) ?? raw.length;
    const width = flexInt(readPropCI(obj, 'width')) ?? 0;
    const height = flexInt(readPropCI(obj, 'height')) ?? 0;
    const prob = readPropCI(obj, 'problem');
    const hasProblem = prob !== undefined && prob !== null && typeof prob === 'object';
    distinctIndices.add(rawIdx);
    raw.push({
      seq: raw.length,
      rawIndex: rawIdx,
      imageUrl: cover,
      thumbnailUrl: thumb,
      width,
      height,
      hasProblem
    });
  }
  if (raw.length > 1 && distinctIndices.size === raw.length) {
    raw.sort((a: RawSlideSortRow, b: RawSlideSortRow): number => a.rawIndex - b.rawIndex);
  }
  const slides: YktSlideItem[] = [];
  for (let i = 0; i < raw.length; i++) {
    const r = raw[i];
    const slide = new YktSlideItem();
    slide.pageNumber = i + 1;
    slide.rawIndex = r.rawIndex;
    slide.imageUrl = r.imageUrl;
    slide.thumbnailUrl = r.thumbnailUrl;
    slide.width = r.width;
    slide.height = r.height;
    slide.hasProblem = r.hasProblem;
    slides.push(slide);
  }
  return slides;
}

export function parseReviewFallbackSlides(
  reviewData: Object | null | undefined,
  detailData?: Object | null
): YktPresentation {
  const presentation = new YktPresentation();
  presentation.isPartialFallback = true;
  presentation.sourceNote = '仅含课堂放映过的页面';

  if (reviewData === undefined || reviewData === null || typeof reviewData !== 'object') {
    return presentation;
  }
  const reviewObj = reviewData as JsonObject;
  let timeline = readPropCI(reviewObj, 'timelineList');
  if (!Array.isArray(timeline)) {
    timeline = readPropCI(reviewObj, 'timeline_list');
  }
  if (!Array.isArray(timeline)) {
    return presentation;
  }

  const byIndex = new Map<number, RawReviewSlideRow>();
  let fallbackOrder = 0;
  const timelineItems = timeline as JsonValue[];
  for (let i = 0; i < timelineItems.length; i++) {
    const entry = timelineItems[i];
    if (entry === undefined || entry === null || typeof entry !== 'object') {
      continue;
    }
    const obj = entry as JsonObject;
    const type = flexString(readPropCI(obj, 'type')).toLowerCase();
    if (type !== 'slide') {
      continue;
    }
    const visibleVal = readPropCI(obj, 'visible');
    if (visibleVal === false) {
      continue;
    }
    const cover = normalizeSlideImageUrl(
      flexString(readPropCI(obj, 'cover')) || flexString(readPropCI(obj, 'coverAlt'))
    );
    if (cover.length === 0) {
      continue;
    }
    const idx = flexInt(readPropCI(obj, 'index')) ?? fallbackOrder++;
    const firstTime = flexInt(readPropCI(obj, 'firstTime')) ??
      flexInt(readPropCI(obj, 'first_time')) ?? Number.MAX_SAFE_INTEGER;
    const width = flexInt(readPropCI(obj, 'width')) ?? 0;
    const height = flexInt(readPropCI(obj, 'height')) ?? 0;
    const existing = byIndex.get(idx);
    if (existing === undefined || firstTime < existing.firstTime) {
      byIndex.set(idx, { index: idx, firstTime, cover, width, height });
    }
  }

  const rows = Array.from(byIndex.values()).sort((a: RawReviewSlideRow, b: RawReviewSlideRow): number => a.index - b.index);
  const slides: YktSlideItem[] = [];
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const slide = new YktSlideItem();
    slide.pageNumber = i + 1;
    slide.rawIndex = row.index;
    slide.imageUrl = row.cover;
    slide.thumbnailUrl = row.cover;
    slide.width = row.width;
    slide.height = row.height;
    slides.push(slide);
  }
  presentation.slides = slides;

  let expectedTotal: number | null = null;
  if (detailData !== undefined && detailData !== null && typeof detailData === 'object') {
    const presArr = readPropCI(detailData as JsonObject, 'presentation');
    if (Array.isArray(presArr)) {
      let sum = 0;
      const presItems = presArr as JsonValue[];
      for (let i = 0; i < presItems.length; i++) {
        const entry = presItems[i];
        if (entry === undefined || entry === null || typeof entry !== 'object') {
          continue;
        }
        const count = flexInt(readPropCI(entry as JsonObject, 'totalCount')) ??
          flexInt(readPropCI(entry as JsonObject, 'total_count')) ?? 0;
        if (count > 0) {
          sum += count;
        }
      }
      if (sum > 0) {
        expectedTotal = sum;
      }
    }
  }
  presentation.expectedTotalSlides = expectedTotal;
  presentation.sourceNote = expectedTotal !== null && slides.length < expectedTotal
    ? `已提取 ${slides.length} / ${expectedTotal} 页（仅含课堂放映过的页面）`
    : '仅含课堂放映过的页面';
  return presentation;
}

function buildLessonHeaders(classroomId: number, universityId: number, referer: string): Record<string, string> {
  const headers: Record<string, string> = {
    'xtbz': 'ykt',
    'xt-agent': 'web',
    'x-client': 'web',
    'classroom-id': `${classroomId}`,
    'Referer': referer
  };
  if (universityId > 0) {
    headers['university-id'] = `${universityId}`;
  }
  return headers;
}

function unwrapApiData(jsonText: string): Object | null {
  const parsed = JSON.parse(jsonText) as JsonObject;
  const data = readPropCI(parsed, 'data');
  return data !== undefined && data !== null && typeof data === 'object' ? (data as Object) : null;
}

export async function fetchPptCourses(
  cookie: string,
  configuredTerm: number,
  fallbackUvId: number,
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL
): Promise<YktPptCourseItem[]> {
  const base = normalizeYktBaseUrl(yktBaseUrl);
  const headers: Record<string, string> = { 'xtbz': 'ykt' };
  const courseText = await NetworkClient.get(`${base}/v2/api/web/courses/list?identity=2`, cookie, `${base}/`, headers);
  const courseData = unwrapApiData(courseText) as JsonObject | null;
  const rawList = courseData !== null ? readPropCI(courseData, 'list') : undefined;
  const activeCourses: YktCourse[] = Array.isArray(rawList)
    ? (rawList as YktCourse[]).filter((c: YktCourse) => flexInt(c.classroom_id) !== null)
    : [];

  let archivedCourses: YktArchivedClassroom[] = [];
  try {
    const archiveText = await NetworkClient.get(`${base}/v2/api/web/classroom_archive`, cookie, `${base}/`, headers);
    const archiveData = unwrapApiData(archiveText) as JsonObject | null;
    const classrooms = archiveData !== null ? readPropCI(archiveData, 'classrooms') : undefined;
    if (Array.isArray(classrooms)) {
      archivedCourses = classrooms as YktArchivedClassroom[];
    }
  } catch (err) {
    if (isAuthExpiredError(err)) {
      throw err as Error;
    }
  }

  const allYktCourses: YktCourse[] = activeCourses.slice();
  const seenClassroom = new Set<number>();
  for (let i = 0; i < activeCourses.length; i++) {
    const cid = flexInt(activeCourses[i].classroom_id) ?? 0;
    if (cid > 0) seenClassroom.add(cid);
  }
  const mergedItems: YktPptCourseItem[] = [];
  const dominantUv = detectDominantUniversityId(allYktCourses, fallbackUvId);
  const selectedActive = selectTermCourses(activeCourses, configuredTerm);
  const activeList = selectedActive.length > 0 ? selectedActive : activeCourses;

  for (let i = 0; i < activeList.length; i++) {
    const c = activeList[i];
    const cid = flexInt(c.classroom_id) ?? 0;
    if (cid <= 0) continue;
    const uv = flexInt(c.course?.university_id) ?? flexInt(c.university_id) ?? flexInt(c.uv_id) ?? dominantUv;
    mergedItems.push(buildPptCourseItem(
      cid,
      c.course?.name,
      c.name,
      flexInt(c.course?.id) ?? 0,
      uv,
      flexInt(c.term) ?? 0,
      false
    ));
  }

  for (let i = 0; i < archivedCourses.length; i++) {
    const ac = archivedCourses[i];
    const cid = flexInt(ac.id) ?? 0;
    if (cid <= 0 || seenClassroom.has(cid)) continue;
    seenClassroom.add(cid);
    const uv = flexInt(ac.course?.university_id) ?? flexInt(ac.university_id) ?? flexInt(ac.uv_id) ?? dominantUv;
    mergedItems.push(buildPptCourseItem(
      cid,
      ac.course?.name,
      ac.name,
      flexInt(ac.course?.id) ?? 0,
      uv,
      flexInt(ac.term) ?? 0,
      true
    ));
  }

  return mergedItems;
}

export async function fetchCoursePptLessons(
  cookie: string,
  course: YktPptCourseItem,
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL
): Promise<YktPptLessonItem[]> {
  const base = normalizeYktBaseUrl(yktBaseUrl);
  const uvId = course.universityId > 0 ? course.universityId : 0;
  const referer = `${base}/v2/web/studentLog/${course.classroomId}`;
  const headers: Record<string, string> = { 'xtbz': 'ykt' };
  if (uvId > 0) {
    headers['university-id'] = `${uvId}`;
  }
  const allActivities: YktPptActivityInput[] = [];
  for (let page = 0; page < 3; page++) {
    const url = `${base}/v2/api/web/logs/learn/${course.classroomId}?actype=-1&page=${page}&offset=50&sort=-1&uv_id=${uvId}`;
    const body = await NetworkClient.get(url, cookie, referer, headers);
    const data = unwrapApiData(body) as JsonObject | null;
    const acts = data !== null ? readPropCI(data, 'activities') : undefined;
    if (!Array.isArray(acts) || acts.length === 0) {
      break;
    }
    for (let i = 0; i < acts.length; i++) {
      allActivities.push(acts[i] as YktPptActivityInput);
    }
    if (acts.length < 50) {
      break;
    }
  }
  return extractLessonsFromActivities(allActivities, course.classroomId, uvId, course.name);
}

export async function fetchLessonPresentations(
  cookie: string,
  lesson: YktPptLessonItem,
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL
): Promise<YktPresentation[]> {
  const base = normalizeYktBaseUrl(yktBaseUrl);
  const uvId = lesson.universityId > 0 ? lesson.universityId : 0;

  if (lesson.isCoursewareCard) {
    const cardReferer = `${base}/v2/web/studentLog/${lesson.classroomId}`;
    const cardHeaders = buildLessonHeaders(lesson.classroomId, uvId, cardReferer);
    const cardUrl = `${base}/v2/api/web/cards/detlist/${encodeURIComponent(lesson.lessonId)}?classroom_id=${lesson.classroomId}&uv_id=${uvId}`;
    const cardText = await NetworkClient.get(cardUrl, cookie, cardReferer, cardHeaders);
    const cardData = unwrapApiData(cardText);
    const slides = parsePresentationSlides(cardData);
    if (slides.length === 0) {
      return [];
    }
    const pres = new YktPresentation();
    pres.presentationId = lesson.lessonId;
    pres.title = lesson.title;
    pres.slides = slides;
    pres.sourceNote = '来自雨课堂课件卡片（完整页）';
    return [pres];
  }

  const v3Referer = `${base}/lesson/fullscreen/v3/${encodeURIComponent(lesson.lessonId)}?source=5`;
  const v3Headers = buildLessonHeaders(lesson.classroomId, uvId, v3Referer);
  let summaries: YktPresentationSummary[] = [];
  try {
    const summaryUrl = `${base}/api/v3/lesson-summary/student?lesson_id=${encodeURIComponent(lesson.lessonId)}`;
    const summaryText = await NetworkClient.get(summaryUrl, cookie, v3Referer, v3Headers);
    summaries = parseLessonSummaryPresentations(unwrapApiData(summaryText));
  } catch (err) {
    if (isAuthExpiredError(err)) {
      throw err as Error;
    }
    summaries = [];
  }

  if (summaries.length > 0) {
    const results: YktPresentation[] = [];
    for (let i = 0; i < summaries.length; i++) {
      const s = summaries[i];
      const pUrl = `${base}/api/v3/lesson-summary/student/presentation?presentation_id=${encodeURIComponent(s.id)}&lesson_id=${encodeURIComponent(lesson.lessonId)}`;
      try {
        const pText = await NetworkClient.get(pUrl, cookie, v3Referer, v3Headers);
        const slides = parsePresentationSlides(unwrapApiData(pText));
        if (slides.length === 0) {
          continue;
        }
        const pres = new YktPresentation();
        pres.presentationId = s.id;
        pres.title = s.title.length > 0 ? s.title : lesson.title;
        pres.slides = slides;
        pres.sourceNote = '已获取完整课件（含未在课堂放映页）';
        results.push(pres);
      } catch (err) {
        if (isAuthExpiredError(err)) {
          throw err as Error;
        }
      }
    }
    if (results.length > 0) {
      return results;
    }
  }

  const frontTime = Date.now();
  const reviewReferer = `${base}/m/v2/lesson/student/${encodeURIComponent(lesson.lessonId)}/overview`;
  const reviewHeaders = buildLessonHeaders(lesson.classroomId, uvId, reviewReferer);
  const reviewUrl = `${base}/api/v3/classroom-report/student/review?lesson_id=${encodeURIComponent(lesson.lessonId)}&front_time=${frontTime}`;
  const reviewText = await NetworkClient.get(reviewUrl, cookie, reviewReferer, reviewHeaders);
  const reviewData = unwrapApiData(reviewText);

  let detailData: Object | null = null;
  try {
    const detailUrl = `${base}/api/v3/classroom-report/student/detail?lesson_id=${encodeURIComponent(lesson.lessonId)}&front_time=${frontTime}`;
    const detailText = await NetworkClient.get(detailUrl, cookie, reviewReferer, reviewHeaders);
    detailData = unwrapApiData(detailText);
  } catch (err) {
    if (isAuthExpiredError(err)) {
      throw err as Error;
    }
  }

  const fallbackPres = parseReviewFallbackSlides(reviewData, detailData);
  fallbackPres.presentationId = lesson.lessonId;
  fallbackPres.title = lesson.title;
  return fallbackPres.slides.length > 0 ? [fallbackPres] : [];
}

export async function downloadSlideImageBytes(
  url: string,
  cookie: string,
  yktBaseUrl: string = DEFAULT_YKT_BASE_URL
): Promise<Uint8Array> {
  const safeUrl = normalizeSlideImageUrl(url);
  if (safeUrl.length === 0) {
    throw new Error('无效的幻灯片图片地址');
  }
  const base = normalizeYktBaseUrl(yktBaseUrl);
  const client = http.createHttp();
  try {
    const response = await client.request(safeUrl, {
      method: http.RequestMethod.GET,
      header: {
        'Cookie': cookie,
        'Referer': `${base}/`,
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
      },
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      usingCache: false,
      connectTimeout: 20000,
      readTimeout: 30000
    });
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(`图片下载失败（HTTP ${response.responseCode}）`);
    }
    if (response.result instanceof ArrayBuffer) {
      return new Uint8Array(response.result);
    }
    throw new Error('图片响应格式异常');
  } finally {
    client.destroy();
  }
}
