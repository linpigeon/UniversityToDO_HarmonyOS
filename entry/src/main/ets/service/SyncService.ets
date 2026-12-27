import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { CourseSummary } from '../model/Course';
import { DEFAULT_YKT_BASE_URL, normalizeYktBaseUrl } from '../model/AppSettings';
import { NetworkClient, cookieValue, isAuthExpiredError } from './NetworkClient';
import {
  CHAOXING_HOMEWORK_LIST_URL,
  chaoxingActiveListUrl,
  ChaoxingActivityItem,
  ChaoxingCourseWorkItem,
  chaoxingGroupTaskMyInfoUrl,
  ChaoxingNoticeItem,
  chaoxingTopicDiscussInfoUrl,
  cleanHtml,
  extractWorkListUrlFromCoursePage,
  mapChaoxingStatus,
  parseChaoxingCourseActivities,
  parseChaoxingCourseWorks,
  parseChaoxingGroupTaskSubmissionStatus,
  parseChaoxingNoticeList,
  parseChaoxingTasks,
  parseChaoxingTopicDiscussUrl,
  parsePendingTaskPointCount,
  parsePigaiTasks,
  pickBetterChaoxingStatus
} from './SourceParsers';

type FlexibleValue = string | number | boolean | null;

export interface YktCourseMeta {
  id?: FlexibleValue;
  name?: string;
  university_id?: FlexibleValue;
}

export interface YktCourse {
  classroom_id?: FlexibleValue;
  name?: string;
  term?: FlexibleValue;
  university_id?: FlexibleValue;
  uv_id?: FlexibleValue;
  school_id?: FlexibleValue;
  course?: YktCourseMeta;
}

interface YktActivityContent {
  score_d?: FlexibleValue;
  leaf_id?: FlexibleValue;
  leaf_type_id?: FlexibleValue;
  sku_id?: FlexibleValue;
}

interface YktActivity {
  id?: FlexibleValue;
  type?: number;
  title?: string;
  courseware_id?: FlexibleValue;
  create_time?: FlexibleValue;
  content?: YktActivityContent;
}

interface YktLeaf {
  id?: FlexibleValue;
  leafinfo_id?: FlexibleValue;
  name?: string;
  score_deadline?: FlexibleValue;
}

interface YktChapter {
  section_leaf_list?: YktLeaf[];
}

export interface YktArchivedClassroom {
  id?: FlexibleValue;
  name?: string;
  term?: FlexibleValue;
  university_id?: FlexibleValue;
  uv_id?: FlexibleValue;
  school_id?: FlexibleValue;
  course?: YktCourseMeta;
}

interface YktProgress {
  total?: FlexibleValue;
  done?: FlexibleValue;
  score?: FlexibleValue;
}

type YktProgressValue = number | YktProgress;

export class YktSyncResult {
  items: TodoItem[] = [];
  warnings: string[] = [];
  canReplace: boolean = true;
  courseSignatures: Record<string, string> = {};
  courseFullSyncedAt: Record<string, number> = {};
  detectedUniversityId: number = 0;
  effectiveTerm: number = 0;
}

interface ChaoxingCourseData {
  id?: FlexibleValue;
  name?: string;
}

interface ChaoxingCourseCollection {
  data?: ChaoxingCourseData[];
}

interface ChaoxingCourseContent {
  id?: FlexibleValue;
  cpi?: FlexibleValue;
  name?: string;
  state?: FlexibleValue;
  isretire?: FlexibleValue;
  course?: ChaoxingCourseCollection;
}

interface ChaoxingChannel {
  content?: ChaoxingCourseContent;
}

interface ChaoxingCourseResponse {
  channelList?: ChaoxingChannel[];
}

interface YktCourseListData {
  list?: YktCourse[];
}

interface YktCourseListResponse {
  data?: YktCourseListData;
}

interface YktArchiveData {
  classrooms?: YktArchivedClassroom[];
}

interface YktArchiveResponse {
  data?: YktArchiveData;
}

interface YktLogData {
  activities?: YktActivity[];
}

interface YktLogResponse {
  data?: YktLogData;
}

interface YktChapterData {
  course_chapter?: YktChapter[];
}

interface YktChapterResponse {
  data?: YktChapterData;
}

interface YktProgressData {
  leaf_schedules?: Record<string, YktProgressValue>;
}

interface YktProgressResponse {
  data?: YktProgressData;
}

class YktProgressRequest {
  classroom_id: number = 0;
  cid: number = 0;
  term: string = 'latest';
  uv_id: number = 0;
}

export class ChaoxingSyncResult {
  items: TodoItem[] = [];
  courses: CourseSummary[] = [];
  warnings: string[] = [];
}

function flexibleNumber(value: FlexibleValue | undefined): number | null {
  if (value === undefined || value === null) return null;
  if (typeof value === 'number') return isFinite(value) ? value : null;
  if (typeof value === 'boolean') return value ? 1 : 0;
  const text = value.trim();
  if (text.length === 0) return null;
  const numeric = Number(text);
  if (isFinite(numeric)) return numeric;
  const parsed = Date.parse(text.includes('T') ? text : `${text.replace(' ', 'T')}+08:00`);
  return isNaN(parsed) ? null : parsed;
}

function positiveNumber(value: FlexibleValue | undefined): number | null {
  const numeric = flexibleNumber(value);
  return numeric !== null && numeric > 0 ? Math.floor(numeric) : null;
}

function extractCourseUniversityId(course: YktCourse): number | null {
  return positiveNumber(course.university_id) ??
    positiveNumber(course.uv_id) ??
    positiveNumber(course.course?.university_id);
}

export function detectDominantUniversityId(courses: YktCourse[], fallbackId: number): number {
  const counts: Map<number, number> = new Map<number, number>();
  let bestId = 0;
  let bestCount = 0;
  for (const course of courses) {
    const id = extractCourseUniversityId(course);
    if (id === null || id <= 0) {
      continue;
    }
    const nextCount = (counts.get(id) ?? 0) + 1;
    counts.set(id, nextCount);
    if (nextCount > bestCount) {
      bestCount = nextCount;
      bestId = id;
    }
  }
  if (bestId > 0) {
    return bestId;
  }
  return fallbackId > 0 ? fallbackId : 0;
}

export function selectTermCourses(allCourses: YktCourse[], configuredTerm: number): YktCourse[] {
  if (allCourses.length === 0) {
    return [];
  }
  if (configuredTerm > 0) {
    const matched = allCourses.filter((course: YktCourse) => flexibleNumber(course.term) === configuredTerm);
    if (matched.length > 0) {
      return matched;
    }
  }
  let maxTerm: number | null = null;
  for (const course of allCourses) {
    const termValue = flexibleNumber(course.term);
    if (termValue !== null && termValue > 0 && (maxTerm === null || termValue > maxTerm)) {
      maxTerm = termValue;
    }
  }
  if (maxTerm !== null) {
    return allCourses.filter((course: YktCourse) => flexibleNumber(course.term) === maxTerm);
  }
  return allCourses.slice();
}

function omitStringKey(record: Record<string, string>, excludedKey: string): Record<string, string> {
  const next: Record<string, string> = {};
  for (const key of Object.keys(record)) {
    if (key !== excludedKey) {
      next[key] = record[key];
    }
  }
  return next;
}

function omitNumberKey(record: Record<string, number>, excludedKey: string): Record<string, number> {
  const next: Record<string, number> = {};
  for (const key of Object.keys(record)) {
    if (key !== excludedKey) {
      next[key] = record[key];
    }
  }
  return next;
}

function cleanTimestamp(value: FlexibleValue | undefined): number | null {
  const timestamp = flexibleNumber(value);
  return timestamp !== null && timestamp >= 1420070400000 && timestamp < 4102416000000 ? timestamp : null;
}

function delay(milliseconds: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, milliseconds);
  });
}

export class SyncService {
  yktAuthVerifyDelayMs: number = 1200;

  async syncYkt(cookie: string, term: number, universityId: number, previous: TodoItem[],
    previousSignatures: Record<string, string>, fullSyncedAt: Record<string, number>,
    yktBaseUrl: string = DEFAULT_YKT_BASE_URL): Promise<YktSyncResult> {
    const base = normalizeYktBaseUrl(yktBaseUrl);
    try {
      return await this.runYktSyncOnce(cookie, term, universityId, previous, previousSignatures, fullSyncedAt, base);
    } catch (error) {
      if (!isAuthExpiredError(error)) {
        throw error as Error;
      }
      const firstAuthError = error as Error;
      if (this.yktAuthVerifyDelayMs > 0) {
        await delay(this.yktAuthVerifyDelayMs);
      }
      const headers: Record<string, string> = { 'xtbz': 'ykt' };
      try {
        await NetworkClient.get(`${base}/v2/api/web/courses/list?identity=2`, cookie, `${base}/`, headers);
      } catch (verifyError) {
        if (isAuthExpiredError(verifyError)) {
          throw verifyError as Error;
        }
        throw firstAuthError;
      }
      return await this.runYktSyncOnce(cookie, term, universityId, previous, previousSignatures, fullSyncedAt, base);
    }
  }

  private async runYktSyncOnce(cookie: string, term: number, universityId: number, previous: TodoItem[],
    previousSignatures: Record<string, string>, fullSyncedAt: Record<string, number>,
    yktBaseUrl: string = DEFAULT_YKT_BASE_URL): Promise<YktSyncResult> {
    const result = new YktSyncResult();
    for (const key of Object.keys(previousSignatures)) {
      result.courseSignatures[key] = previousSignatures[key];
    }
    for (const key of Object.keys(fullSyncedAt)) {
      result.courseFullSyncedAt[key] = fullSyncedAt[key];
    }
    const base = normalizeYktBaseUrl(yktBaseUrl);
    const headers: Record<string, string> = { 'xtbz': 'ykt' };
    const courseText = await NetworkClient.get(`${base}/v2/api/web/courses/list?identity=2`, cookie, `${base}/`, headers);
    const courseResponse = JSON.parse(courseText) as YktCourseListResponse;
    const courseList = courseResponse.data?.list;
    if (!Array.isArray(courseList)) {
      throw new Error('课程列表返回格式异常');
    }
    const allCourses: YktCourse[] = courseList.filter((course: YktCourse) =>
      flexibleNumber(course.classroom_id) !== null);
    try {
      const archiveText = await NetworkClient.get(`${base}/v2/api/web/classroom_archive`, cookie, `${base}/`, headers);
      const archived = (JSON.parse(archiveText) as YktArchiveResponse).data?.classrooms ?? [];
      for (const classroom of archived) {
        const classroomId = flexibleNumber(classroom.id);
        if (classroomId === null ||
          allCourses.some((course: YktCourse) => flexibleNumber(course.classroom_id) === classroomId)) {
          continue;
        }
        const course: YktCourse = {
          classroom_id: classroomId,
          name: classroom.name,
          term: classroom.term,
          university_id: classroom.university_id,
          uv_id: classroom.uv_id,
          school_id: classroom.school_id,
          course: classroom.course
        };
        allCourses.push(course);
      }
    } catch (error) {
      if (isAuthExpiredError(error)) {
        throw error as Error;
      }
      result.warnings.push(`归档课程读取失败（${this.errorReason(error)}）`);
    }
    const courses = selectTermCourses(allCourses, term);
    const fallbackUniversityId = detectDominantUniversityId(allCourses, universityId);
    const detectedUniversityId = detectDominantUniversityId(courses, fallbackUniversityId);
    result.detectedUniversityId = detectedUniversityId;
    let resolvedTerm = 0;
    for (const course of courses) {
      const courseTerm = flexibleNumber(course.term);
      if (courseTerm !== null && courseTerm > 0 && courseTerm > resolvedTerm) {
        resolvedTerm = courseTerm;
      }
    }
    result.effectiveTerm = resolvedTerm > 0 ? resolvedTerm : (term > 0 ? term : 0);
    if (courses.length === 0) {
      result.canReplace = false;
      result.items = previous;
      result.warnings.push('当前学期接口返回 0 门课程，已保留雨课堂缓存');
      return result;
    }
    for (const course of courses) {
      const classroomId = flexibleNumber(course.classroom_id) ?? 0;
      const courseName = (course.course?.name ?? '').trim() || (course.name ?? '').trim() || '雨课堂课程';
      const effectiveUvId = extractCourseUniversityId(course) ?? detectedUniversityId;
      const cached = previous.filter((item: TodoItem) => item.classroomId === classroomId);
      let activities: YktActivity[] = [];
      try {
        const logText = await NetworkClient.get(
          `${base}/v2/api/web/logs/learn/${classroomId}?actype=-1&page=0&offset=500&sort=-1&term=latest&uv_id=${effectiveUvId}`,
          cookie, `${base}/`, headers);
        const activityList = (JSON.parse(logText) as YktLogResponse).data?.activities;
        if (!Array.isArray(activityList)) {
          throw new Error('学习日志返回格式异常');
        }
        activities = activityList;
      } catch (error) {
        if (isAuthExpiredError(error)) {
          throw error as Error;
        }
        result.warnings.push(`${courseName}：学习日志读取失败，已保留该课缓存（${this.errorReason(error)}）`);
        result.items.push(...cached);
        await delay(200);
        continue;
      }

      const signature = this.activitySignature(activities);
      const signatureKey = `${classroomId}`;
      const hasChapterTask = activities.some((activity: YktActivity) =>
        activity.type === 5 || activity.type === 19 || activity.type === 20);
      const fullRequired = result.courseSignatures[signatureKey] !== signature || cached.length === 0 ||
        Date.now() - (result.courseFullSyncedAt[signatureKey] ?? 0) >= 86400000;
      let chapters: YktChapter[] = [];
      let chaptersOk = !hasChapterTask || !fullRequired;
      let progress: Record<string, YktProgressValue> = {};
      let progressLoaded = false;
      if (hasChapterTask) {
        if (fullRequired) {
          await delay(200);
          try {
            const chapterText = await NetworkClient.get(
              `${base}/mooc-api/v1/lms/learn/course/chapter?cid=${classroomId}&term=latest&uv_id=${effectiveUvId}&classroom_id=${classroomId}`,
              cookie, `${base}/`, headers);
            const chapterList = (JSON.parse(chapterText) as YktChapterResponse).data?.course_chapter;
            if (!Array.isArray(chapterList)) {
              throw new Error('章节信息返回格式异常');
            }
            chapters = chapterList;
            chaptersOk = true;
            result.courseFullSyncedAt[signatureKey] = Date.now();
          } catch (error) {
            if (isAuthExpiredError(error)) {
              throw error as Error;
            }
            chaptersOk = false;
            result.warnings.push(`${courseName}：章节信息读取失败（${this.errorReason(error)}）`);
          }
        }
        await delay(200);
        try {
          const request = new YktProgressRequest();
          request.classroom_id = classroomId;
          request.cid = classroomId;
          request.uv_id = effectiveUvId;
          const csrf = cookieValue(cookie, 'csrftoken');
          const progressHeaders: Record<string, string> = { 'xtbz': 'ykt', 'X-CSRFToken': csrf };
          const progressText = await NetworkClient.postJson(
            `${base}/mooc-api/v1/lms/learn/course/pub_new_pro?cid=${classroomId}&term=latest&uv_id=${effectiveUvId}&classroom_id=${classroomId}`,
            cookie, `${base}/`, JSON.stringify(request), progressHeaders);
          const schedules = (JSON.parse(progressText) as YktProgressResponse).data?.leaf_schedules;
          if (!schedules || Array.isArray(schedules)) {
            throw new Error('作业进度返回格式异常');
          }
          progress = schedules;
          progressLoaded = true;
        } catch (error) {
          if (isAuthExpiredError(error)) {
            throw error as Error;
          }
          result.warnings.push(`${courseName}：作业进度读取失败（${this.errorReason(error)}）`);
        }
      }
      for (const activity of activities) {
        const mapped = this.mapYktActivity(
          activity, course, classroomId, effectiveUvId, chapters, progress, cached, base);
        if (mapped) {
          const cachedItem = cached.find((item: TodoItem) => item.id === mapped.id || item.title === mapped.title);
          if (cachedItem) {
            mapped.dueAt = mapped.dueAt ?? cachedItem.dueAt;
            mapped.publishedAt = mapped.publishedAt ?? cachedItem.publishedAt;
            if (!progressLoaded && mapped.kind === TodoKind.Homework) {
              mapped.status = cachedItem.status;
              mapped.done = cachedItem.done;
              mapped.total = cachedItem.total;
              mapped.score = cachedItem.score;
            }
          }
          result.items.push(mapped);
        }
      }
      if (chaptersOk) {
        result.courseSignatures[signatureKey] = signature;
      } else {
        result.courseSignatures = omitStringKey(result.courseSignatures, signatureKey);
        result.courseFullSyncedAt = omitNumberKey(result.courseFullSyncedAt, signatureKey);
      }
      await delay(200);
    }
    return result;
  }

  private errorReason(error: Object): string {
    return error instanceof Error ? error.message : `${error}`;
  }

  private activitySignature(activities: YktActivity[]): string {
    const content = activities
      .filter((activity: YktActivity) => activity.type === 5 || activity.type === 19 || activity.type === 20)
      .map((activity: YktActivity): string =>
        `${flexibleNumber(activity.id) ?? ''}|${activity.type ?? ''}|${cleanHtml(activity.title ?? '')}|` +
        `${flexibleNumber(activity.create_time) ?? ''}|${flexibleNumber(activity.content?.leaf_id) ?? ''}|` +
        `${flexibleNumber(activity.content?.leaf_type_id) ?? ''}|${flexibleNumber(activity.content?.sku_id) ?? ''}|` +
        `${flexibleNumber(activity.content?.score_d) ?? ''}`)
      .join('\n');
    let hash = 2166136261;
    for (let index = 0; index < content.length; index++) {
      hash = Math.imul(hash ^ content.charCodeAt(index), 16777619) >>> 0;
    }
    return hash.toString(16).padStart(8, '0');
  }

  private mapYktActivity(activity: YktActivity, course: YktCourse, classroomId: number,
    effectiveUvId: number, chapters: YktChapter[], progress: Record<string, YktProgressValue>,
    cached: TodoItem[], base: string): TodoItem | null {
    if (activity.type !== 5 && activity.type !== 9 && activity.type !== 19 && activity.type !== 20) {
      return null;
    }
    const id = flexibleNumber(activity.id) ?? 0;
    const coursewareId = flexibleNumber(activity.courseware_id) ?? 0;
    const title = cleanHtml(activity.title ?? '');
    if (id <= 0 || title.length === 0) {
      return null;
    }
    const cachedItem: TodoItem | undefined = activity.type === 9
      ? undefined : cached.find((item: TodoItem) => item.title === title);
    const cachedLeafId: number = cachedItem
      ? Number(cachedItem.id.substring(cachedItem.id.lastIndexOf('-') + 1)) : 0;
    const chapterLeaf: YktLeaf | null = activity.type === 9 ? null : this.findChapterLeaf(chapters, title);
    const contentLeafId = flexibleNumber(activity.content?.leaf_id) ?? 0;
    const contentLeafTypeId = flexibleNumber(activity.content?.leaf_type_id) ?? 0;
    const originalLeafId = activity.type === 5
      ? coursewareId
      : (activity.type === 20
        ? (contentLeafId > 0 ? contentLeafId : (contentLeafTypeId > 0 ? contentLeafTypeId : coursewareId))
        : contentLeafId);
    const resolvedLeafId = flexibleNumber(chapterLeaf?.id) ??
      (cachedLeafId > 0 ? cachedLeafId : (originalLeafId > 0 ? originalLeafId : id));
    const item = new TodoItem();
    item.kind = activity.type === 9 ? TodoKind.Announcement : TodoKind.Homework;
    item.id = activity.type === 9 ? `ann-${classroomId}-${id}` : `hw-${classroomId}-${resolvedLeafId}`;
    item.title = title;
    item.courseName = course.name ?? '';
    item.subject = course.course?.name ?? course.name ?? '';
    item.classroomId = classroomId;
    item.publishedAt = cleanTimestamp(activity.create_time);
    item.status = TodoStatus.Unknown;
    const studentLogUrl = `${base}/v2/web/studentLog/${classroomId}?university_id=${effectiveUvId}&platform_id=3&classroom_id=${classroomId}`;
    if (activity.type === 9) {
      item.noticeId = coursewareId;
      item.sourceUrl = coursewareId > 0
        ? `${base}/v2/web/noticeView/${classroomId}/${coursewareId}?identity=0&type=9`
        : studentLogUrl;
    } else if (activity.type === 5) {
      item.sourceUrl = coursewareId > 0
        ? `${base}/v2/web/exam/${classroomId}/${coursewareId}`
        : studentLogUrl;
      item.dueAt = cleanTimestamp(chapterLeaf?.score_deadline);
    } else if (activity.type === 20) {
      const leafId = flexibleNumber(chapterLeaf?.id) ?? (contentLeafId > 0 ? contentLeafId : 0);
      if (contentLeafTypeId > 0 && leafId > 0) {
        item.sourceUrl = `${base}/v2/web/exam/${classroomId}/${contentLeafTypeId}?leaf_id=${leafId}`;
      } else if (contentLeafTypeId > 0) {
        item.sourceUrl = `${base}/v2/web/exam/${classroomId}/${contentLeafTypeId}`;
      } else {
        item.sourceUrl = studentLogUrl;
      }
      item.dueAt = cleanTimestamp(activity.content?.score_d) ?? cleanTimestamp(chapterLeaf?.score_deadline);
    } else {
      const leafId = flexibleNumber(chapterLeaf?.id) ?? (contentLeafId > 0 ? contentLeafId : 0);
      const skuId = flexibleNumber(activity.content?.sku_id) ?? 0;
      item.sourceUrl = leafId > 0 && skuId > 0
        ? `${base}/v2/web/cloud/student/exercise/${classroomId}/${leafId}/${skuId}`
        : studentLogUrl;
      item.dueAt = cleanTimestamp(activity.content?.score_d) ?? cleanTimestamp(chapterLeaf?.score_deadline);
    }
    if (item.kind === TodoKind.Homework) {
      const value = progress[`${resolvedLeafId}`];
      if (value !== undefined && value !== null && typeof value !== 'number') {
        item.done = flexibleNumber(value.done);
        item.total = flexibleNumber(value.total);
        item.score = flexibleNumber(value.score);
        const doneVal = item.done;
        const totalVal = item.total;
        if (doneVal !== null) {
          if (doneVal === 0) {
            item.status = TodoStatus.NotStarted;
          } else if (totalVal !== null && totalVal > 0) {
            item.status = doneVal >= totalVal ? TodoStatus.Completed : TodoStatus.InProgress;
          } else if (doneVal > 0) {
            item.status = TodoStatus.Completed;
          }
        }
      }
    }
    return item;
  }

  private findChapterLeaf(chapters: YktChapter[], title: string): YktLeaf | null {
    for (const chapter of chapters) {
      for (const leaf of chapter.section_leaf_list ?? []) {
        const rawName = leaf.name?.trim() ?? '';
        if (rawName.length === 0) {
          continue;
        }
        if (rawName === title || cleanHtml(rawName) === title) {
          return leaf;
        }
      }
    }
    return null;
  }

  async syncChaoxing(
    cookie: string,
    previous: CourseSummary[],
    timetableCourseNames: string[] = [],
    trackedCourseKeys: string[] = [],
    excludedCourseKeys: string[] = [],
    includeAllActive: boolean = false
  ): Promise<ChaoxingSyncResult> {
    const result = new ChaoxingSyncResult();
    const base = 'https://mooc1-api.chaoxing.com';
    const anchor = Date.now();
    const fid = cookieValue(cookie, 'fid') || '0';
    const uid = cookieValue(cookie, '_uid').trim();

    const noticesPromise = (async (): Promise<ChaoxingNoticeItem[]> => {
      try {
        return await fetchChaoxingNotices(cookie, 2);
      } catch (error) {
        if (isAuthExpiredError(error)) {
          throw error as Error;
        }
        const msg = error instanceof Error ? error.message : String(error);
        result.warnings.push(`学习通通知中心读取失败（不影响作业同步）：${msg}`);
        return [];
      }
    })();

    const settled = await Promise.all([
      NetworkClient.get(`${base}/work/stu-work`, cookie, `${base}/`),
      NetworkClient.get(`${base}/exam-ans/exam/phone/examcode`, cookie, `${base}/`),
      NetworkClient.get(`${base}/mycourse/backclazzdata?view=json&rss=1`, cookie, `${base}/`),
      noticesPromise
    ]);

    const workHtml = settled[0];
    const examHtml = settled[1];
    const courseText = settled[2];
    const notices = settled[3];

    const homeworks = parseChaoxingTasks(workHtml, false, anchor);
    const exams = parseChaoxingTasks(examHtml, true, anchor);
    const channels = (JSON.parse(courseText) as ChaoxingCourseResponse).channelList;
    if (!Array.isArray(channels)) {
      throw new Error('学习通课程列表返回格式异常');
    }

    const parsedCourses: ParsedChaoxingChannel[] = [];
    for (const channel of channels) {
      const content = channel.content;
      const clazzId = flexibleNumber(content?.id) ?? 0;
      const personId = flexibleNumber(content?.cpi) ?? 0;
      const courseData = content?.course?.data?.[0];
      const courseId = flexibleNumber(courseData?.id) ?? 0;
      if (!content || !courseData || clazzId <= 0 || personId <= 0 || courseId <= 0) {
        continue;
      }
      const course = new CourseSummary();
      course.clazzId = clazzId;
      course.personId = personId;
      course.courseId = courseId;
      course.className = content.name ?? '';
      course.name = (courseData.name ?? '').trim().length > 0 ? (courseData.name ?? '').trim() : (content.name ?? '');
      parsedCourses.push({
        course,
        isRetired: flexibleNumber(content.state) === 1 || flexibleNumber(content.isretire) === 1,
        workListUrl: ''
      });
    }

    const activeTaskCourseIds = new Set<number>();
    for (const h of homeworks) {
      if (h.classroomId > 0) {
        activeTaskCourseIds.add(h.classroomId);
      }
    }
    for (const ex of exams) {
      if (ex.classroomId > 0 && (ex.status !== TodoStatus.Completed || ex.remainingAtSync !== null)) {
        activeTaskCourseIds.add(ex.classroomId);
      }
    }
    for (const n of notices) {
      if (n.courseId > 0) {
        activeTaskCourseIds.add(n.courseId);
      }
    }

    const classifyInputs: ChaoxingCourseClassifyInput[] = parsedCourses.map(
      (entry: ParsedChaoxingChannel): ChaoxingCourseClassifyInput =>
        new ChaoxingCourseClassifyEntry(entry.course.courseId, entry.course.clazzId, entry.course.name, entry.isRetired)
    );
    const reasons = classifyChaoxingCourses(
      classifyInputs,
      activeTaskCourseIds,
      timetableCourseNames,
      new Set<string>(trackedCourseKeys),
      new Set<string>(excludedCourseKeys),
      includeAllActive
    );

    const previousMap = new Map<string, CourseSummary>();
    for (const prev of previous) {
      previousMap.set(chaoxingCourseKey(prev.courseId, prev.clazzId), prev);
    }

    const courseOut: (CourseSummary | null)[] = new Array<CourseSummary | null>(parsedCourses.length).fill(null);
    const fetchIndices: number[] = [];
    for (let i = 0; i < parsedCourses.length; i++) {
      const entry = parsedCourses[i];
      const key = chaoxingCourseKey(entry.course.courseId, entry.course.clazzId);
      const reason = reasons[key] ?? 'inactive_history';
      if (shouldFetchChaoxingCourseReason(reason)) {
        fetchIndices.push(i);
      } else {
        const cached = previousMap.get(key);
        courseOut[i] = cached !== undefined
          ? cloneCourseSummary(cached, entry.isRetired)
          : cloneCourseSummary(entry.course, true);
      }
    }

    const collectedActivities: ChaoxingActivityItem[] = [];
    await runWithConcurrency(fetchIndices.length, CHAOXING_MAX_CONCURRENT_FETCHES, async (pos: number): Promise<void> => {
      const idx = fetchIndices[pos];
      const entry = parsedCourses[idx];
      const course = entry.course;
      const key = chaoxingCourseKey(course.courseId, course.clazzId);
      try {
        const page = await NetworkClient.get(
          `https://mooc1-2.chaoxing.com/visit/stucoursemiddle?courseid=${course.courseId}&clazzid=${course.clazzId}&vc=1&cpi=${course.personId}`,
          cookie, 'https://mooc1-2.chaoxing.com/');
        course.pendingCount = entry.isRetired ? 0 : parsePendingTaskPointCount(page);
        entry.workListUrl = extractWorkListUrlFromCoursePage(page);
        courseOut[idx] = course;
      } catch (error) {
        if (isAuthExpiredError(error)) {
          throw error as Error;
        }
        const cached = previousMap.get(key);
        if (cached !== undefined) {
          courseOut[idx] = cloneCourseSummary(cached, entry.isRetired);
        }
        result.warnings.push(`${course.name}：任务点暂时无法读取`);
        return;
      }

      try {
        const activeJson = await NetworkClient.get(
          chaoxingActiveListUrl(course.courseId, course.clazzId, fid),
          cookie,
          'https://mobilelearn.chaoxing.com/'
        );
        const activities = parseChaoxingCourseActivities(
          activeJson, course.courseId, course.clazzId, course.name, fid, course.personId
        );
        for (const act of activities) {
          if (act.kind === 'group_task' && act.status !== TodoStatus.Completed && uid.length > 0) {
            try {
              const groupJson = await NetworkClient.get(
                chaoxingGroupTaskMyInfoUrl(act.activeId, uid),
                cookie,
                'https://mobilelearn.chaoxing.com/'
              );
              const subStatus = parseChaoxingGroupTaskSubmissionStatus(groupJson);
              if (subStatus.submitted) {
                act.status = TodoStatus.Completed;
                act.platformStatusText = subStatus.isMarked ? '分组任务 · 已批阅' : '分组任务 · 已提交';
              }
            } catch (err) {
              if (isAuthExpiredError(err)) {
                throw err as Error;
              }
            }
          } else if (act.kind === 'topic_discuss') {
            try {
              const discussJson = await NetworkClient.get(
                chaoxingTopicDiscussInfoUrl(act.activeId),
                cookie,
                'https://mobilelearn.chaoxing.com/'
              );
              const topicUrl = parseChaoxingTopicDiscussUrl(discussJson, course.personId);
              if (topicUrl.length > 0) {
                act.sourceUrl = topicUrl;
              }
            } catch (err) {
              if (isAuthExpiredError(err)) {
                throw err as Error;
              }
            }
          }
          collectedActivities.push(act);
        }
      } catch (error) {
        if (isAuthExpiredError(error)) {
          throw error as Error;
        }
      }
    });

    for (const c of courseOut) {
      if (c !== null) {
        result.courses.push(c);
      }
    }

    const courseWorkUrls: Record<number, string> = {};
    const orderedForMap = parsedCourses.slice().sort((a, b) => (a.isRetired ? 1 : 0) - (b.isRetired ? 1 : 0));
    for (const entry of orderedForMap) {
      if (entry.course.courseId > 0 && entry.workListUrl.length > 0 &&
        courseWorkUrls[entry.course.courseId] === undefined) {
        courseWorkUrls[entry.course.courseId] = entry.workListUrl;
      }
    }

    const workTargets = parsedCourses
      .filter((entry) => entry.workListUrl.length > 0 && (!entry.isRetired || activeTaskCourseIds.has(entry.course.courseId)))
      .slice(0, 10);

    const courseWorks: ChaoxingCourseWorkItem[] = [];
    await runWithConcurrency(workTargets.length, CHAOXING_MAX_CONCURRENT_FETCHES, async (idx: number): Promise<void> => {
      const target = workTargets[idx];
      try {
        const html = await NetworkClient.get(target.workListUrl, cookie, 'https://mooc1-2.chaoxing.com/');
        const parsedWorks = parseChaoxingCourseWorks(
          html, target.course.courseId, target.course.name, target.workListUrl);
        for (const w of parsedWorks) {
          courseWorks.push(w);
        }
      } catch (error) {
        if (isAuthExpiredError(error)) {
          throw error as Error;
        }
      }
    });

    result.items = mergeChaoxingAll(homeworks, exams, courseWorks, notices, courseWorkUrls, collectedActivities, anchor);
    return result;
  }

  async syncPigai(cookie: string): Promise<TodoItem[]> {
    const html = await NetworkClient.get('https://www.pigai.org/index.php?c=write&a=waitComplete&bf=4',
      cookie, 'https://www.pigai.org/');
    return parsePigaiTasks(html);
  }
}

export const CHAOXING_MAX_CONCURRENT_FETCHES: number = 3;
export const CHAOXING_FALLBACK_COURSE_LIMIT: number = 15;

export interface ChaoxingCourseClassifyInput {
  courseId: number;
  clazzId: number;
  courseName: string;
  isRetired: boolean;
}

class ChaoxingCourseClassifyEntry implements ChaoxingCourseClassifyInput {
  courseId: number;
  clazzId: number;
  courseName: string;
  isRetired: boolean;

  constructor(courseId: number, clazzId: number, courseName: string, isRetired: boolean) {
    this.courseId = courseId;
    this.clazzId = clazzId;
    this.courseName = courseName;
    this.isRetired = isRetired;
  }
}

export function chaoxingCourseKey(courseId: number, clazzId: number): string {
  return `${courseId}-${clazzId}`;
}

export function normalizeChaoxingCourseName(raw: string): string {
  let s = (raw ?? '').trim();
  if (s.length === 0) {
    return '';
  }
  const termPrefixPattern = /^(?:\d{4}\s*[-–—]\s*\d{4}(?:\s*[-–—]\s*[123])?(?:\s*学年第?[一二三123]?学期)?|\d{2,4}\s*[春夏秋冬](?:季)?(?:学期)?)\s*[-_:：·.\s]*/i;
  s = s.replace(termPrefixPattern, '');
  s = s.replace(/\([^)]*\)|（[^）]*）|\[[^\]]*\]|【[^】]*】/g, ' ');
  s = s.replace(termPrefixPattern, '');
  s = s.replace(/[\s\-_.:：;；,，。、!！?？~～'"“”‘’/\\|·•@#%^&*+=<>《》〈〉「」『』]+/g, '');
  s = s.toLowerCase();
  const suffixMatch = /(?:iii|iv|ii|[a-d]|[1-4]|i|[Ⅰ-Ⅳⅰ-ⅳ]|[一二三四])$/.exec(s);
  if (suffixMatch !== null) {
    const prefixLen = s.length - suffixMatch[0].length;
    if (prefixLen >= 2) {
      s = s.substring(0, prefixLen);
    }
  }
  return s;
}

export function matchesTimetableCourse(courseName: string, normalizedTimetableNames: Set<string>): boolean {
  const norm = normalizeChaoxingCourseName(courseName);
  if (norm.length === 0) {
    return false;
  }
  if (normalizedTimetableNames.has(norm)) {
    return true;
  }
  if (norm.length >= 3) {
    let matched = false;
    normalizedTimetableNames.forEach((ttName: string) => {
      if (!matched && ttName.length >= 3 && (norm.includes(ttName) || ttName.includes(norm))) {
        matched = true;
      }
    });
    return matched;
  }
  return false;
}

export function shouldFetchChaoxingCourseReason(reason: string): boolean {
  return reason === 'pinned' || reason === 'active_task' ||
    reason === 'current_timetable' || reason === 'fallback_recent';
}

export function classifyChaoxingCourses(
  courses: ChaoxingCourseClassifyInput[],
  activeTaskCourseIds: Set<number>,
  timetableCourseNames: string[] = [],
  trackedCourseKeys: Set<string> = new Set<string>(),
  excludedCourseKeys: Set<string> = new Set<string>(),
  includeAllActive: boolean = false
): Record<string, string> {
  const normalizedTimetableNames = new Set<string>();
  for (const name of timetableCourseNames) {
    const norm = normalizeChaoxingCourseName(name);
    if (norm.length > 0) {
      normalizedTimetableNames.add(norm);
    }
  }
  const hasExplicitAnchor =
    trackedCourseKeys.size > 0 || activeTaskCourseIds.size > 0 || normalizedTimetableNames.size > 0;

  const reasons: Record<string, string> = {};
  const orderedKeys: string[] = [];
  for (const c of courses) {
    const key = chaoxingCourseKey(c.courseId, c.clazzId);
    let reason: string;
    if (excludedCourseKeys.has(key)) {
      reason = 'excluded';
    } else if (trackedCourseKeys.has(key)) {
      reason = 'pinned';
    } else if (activeTaskCourseIds.has(c.courseId)) {
      reason = 'active_task';
    } else if (c.isRetired) {
      reason = 'retired';
    } else if (includeAllActive) {
      reason = 'fallback_recent';
    } else if (matchesTimetableCourse(c.courseName, normalizedTimetableNames)) {
      reason = 'current_timetable';
    } else {
      reason = 'inactive_history';
    }
    reasons[key] = reason;
    orderedKeys.push(key);
  }

  if (!includeAllActive && !hasExplicitAnchor) {
    let promoted = 0;
    for (const key of orderedKeys) {
      if (promoted >= CHAOXING_FALLBACK_COURSE_LIMIT) {
        break;
      }
      if (reasons[key] === 'inactive_history') {
        reasons[key] = 'fallback_recent';
        promoted++;
      }
    }
  }

  return reasons;
}

function cloneCourseSummary(src: CourseSummary, forceZeroPending: boolean): CourseSummary {
  const copy = new CourseSummary();
  copy.courseId = src.courseId;
  copy.clazzId = src.clazzId;
  copy.personId = src.personId;
  copy.name = src.name;
  copy.className = src.className;
  copy.pendingCount = forceZeroPending ? 0 : src.pendingCount;
  copy.taskPoints = src.taskPoints.slice();
  return copy;
}

interface ParsedChaoxingChannel {
  course: CourseSummary;
  isRetired: boolean;
  workListUrl: string;
}

class ConcurrencyAbortHolder {
  error: Error | null = null;
}

async function runWithConcurrency(
  total: number,
  limit: number,
  worker: (index: number) => Promise<void>
): Promise<void> {
  if (total <= 0) {
    return;
  }
  const workerCount = Math.max(1, Math.min(limit, total));
  let cursor = 0;
  const abortHolder = new ConcurrencyAbortHolder();
  const runners: Promise<void>[] = [];
  for (let w = 0; w < workerCount; w++) {
    runners.push((async (): Promise<void> => {
      while (abortHolder.error === null && cursor < total) {
        const idx = cursor++;
        try {
          await worker(idx);
        } catch (err) {
          if (isAuthExpiredError(err)) {
            if (abortHolder.error === null) {
              abortHolder.error = err instanceof Error ? err : new Error(String(err));
            }
            break;
          }
          throw err as Error;
        }
      }
    })());
  }
  await Promise.all(runners);
  if (abortHolder.error !== null) {
    const errToThrow: Error = abortHolder.error;
    throw errToThrow;
  }
}

async function fetchChaoxingNotices(cookie: string, maxPages: number = 2): Promise<ChaoxingNoticeItem[]> {
  const url = 'https://notice.chaoxing.com/pc/notice/getNoticeList';
  const referer = 'https://notice.chaoxing.com/pc/notice/myNotice';
  const extraHeaders: Record<string, string> = { 'X-Requested-With': 'XMLHttpRequest' };
  const all: ChaoxingNoticeItem[] = [];
  const seen = new Set<string>();
  let lastValue = '';

  const pages = Math.max(1, maxPages);
  for (let p = 0; p < pages; p++) {
    const body = `type=2&notice_type=&lastValue=${encodeURIComponent(lastValue)}` +
      '&sort=&folderUUID=&kw=&startTime=&endTime=&gKw=&gName=&year=&tag=&fidsCode=&queryFolderSize=0';
    const json = await NetworkClient.postForm(url, cookie, referer, body, extraHeaders);
    const parsed = parseChaoxingNoticeList(json);
    let added = 0;
    for (const item of parsed.items) {
      if (!seen.has(item.idCode)) {
        seen.add(item.idCode);
        all.push(item);
        added++;
      }
    }
    if (parsed.lastPage === 1 || added === 0 || parsed.lastGetId.length === 0 ||
      parsed.lastGetId === lastValue) {
      break;
    }
    lastValue = parsed.lastGetId;
  }
  return all;
}

function isWebChaoxingWorkUrl(url: string): boolean {
  const lower = url.toLowerCase();
  return lower.includes('/work/getallwork') || lower.includes('/work/stu-work');
}

export function resolveChaoxingHomeworkListUrl(
  courseId: number,
  fallbackUrl: string,
  courseWorkUrls: Record<number, string>
): string {
  const perCourse = courseId > 0 ? (courseWorkUrls[courseId] ?? '') : '';
  if (perCourse.length > 0 && isWebChaoxingWorkUrl(perCourse)) {
    return perCourse;
  }
  if (fallbackUrl.length > 0 && isWebChaoxingWorkUrl(fallbackUrl)) {
    return fallbackUrl;
  }
  return CHAOXING_HOMEWORK_LIST_URL;
}

function formatNoticeNote(n: ChaoxingNoticeItem): string {
  const lines: string[] = [];
  const meta: string[] = [];
  if (n.sender.length > 0) {
    meta.push(`发送人：${n.sender}`);
  }
  if (n.sendTime !== null && n.sendTime > 0) {
    const d = new Date(n.sendTime);
    const yyyy = d.getFullYear();
    const mm = `${d.getMonth() + 1}`.padStart(2, '0');
    const dd = `${d.getDate()}`.padStart(2, '0');
    const hh = `${d.getHours()}`.padStart(2, '0');
    const min = `${d.getMinutes()}`.padStart(2, '0');
    meta.push(`发布时间：${yyyy}-${mm}-${dd} ${hh}:${min}`);
  }
  if (meta.length > 0) {
    lines.push(meta.join(' · '));
  }
  if (n.content.length > 0) {
    lines.push(n.content);
  }
  return lines.join('\n\n').trim();
}

export function mergeChaoxingAll(
  homeworks: TodoItem[],
  exams: TodoItem[],
  courseWorks: ChaoxingCourseWorkItem[],
  notices: ChaoxingNoticeItem[],
  courseWorkUrls: Record<number, string> = {},
  activities: ChaoxingActivityItem[] = [],
  anchor: number = Date.now()
): TodoItem[] {
  const noticeByWorkId = new Map<number, ChaoxingNoticeItem>();
  const noticeByExamId = new Map<number, ChaoxingNoticeItem>();
  const noticeByExamTitle = new Map<string, ChaoxingNoticeItem>();
  const announcements: TodoItem[] = [];

  for (const n of notices) {
    if (!n.isWorkOrExam) {
      const ann = new TodoItem();
      ann.id = `ann-cx-${n.idCode}`;
      ann.kind = TodoKind.Announcement;
      ann.title = n.title;
      ann.courseName = n.courseName.length > 0 ? n.courseName : (n.sender.length > 0 ? n.sender : '学习通通知');
      ann.subject = n.courseName;
      ann.classroomId = n.courseId;
      ann.publishedAt = n.sendTime;
      ann.status = TodoStatus.Unknown;
      ann.note = formatNoticeNote(n);
      ann.sourceUrl = n.sourceUrl;
      announcements.push(ann);
      continue;
    }
    if (n.workOrExamKind === 'exam') {
      if (n.taskRefId > 0 && !noticeByExamId.has(n.taskRefId)) {
        noticeByExamId.set(n.taskRefId, n);
      }
      if (n.courseName.length > 0 && !noticeByExamTitle.has(n.courseName.toLowerCase())) {
        noticeByExamTitle.set(n.courseName.toLowerCase(), n);
      }
    } else if (n.taskRefId > 0) {
      const existing = noticeByWorkId.get(n.taskRefId);
      if (existing === undefined || (existing.taskEndAt === null && n.taskEndAt !== null)) {
        noticeByWorkId.set(n.taskRefId, n);
      }
    }
  }

  const courseWorkById = new Map<number, ChaoxingCourseWorkItem>();
  for (const cw of courseWorks) {
    if (cw.workId > 0 && !courseWorkById.has(cw.workId)) {
      courseWorkById.set(cw.workId, cw);
    }
  }

  const merged: TodoItem[] = [];
  const seenIds = new Set<string>();

  for (const hw of homeworks) {
    if (seenIds.has(hw.id)) continue;
    seenIds.add(hw.id);
    const workIdMatch = /^hw-cx-work-(\d+)$/.exec(hw.id);
    const workId = workIdMatch !== null ? Number(workIdMatch[1]) : 0;
    const cw = workId > 0 ? courseWorkById.get(workId) : undefined;
    const notice = workId > 0 ? noticeByWorkId.get(workId) : undefined;

    const item = TodoItem.from(hw);
    const exactDue = cw?.dueAt ?? notice?.taskEndAt ?? null;
    const published = cw?.startAt ?? notice?.taskStartAt ?? notice?.sendTime ?? null;
    if (exactDue !== null) {
      item.dueAt = exactDue;
      item.deadlineAnchor = null;
      item.remainingAtSync = null;
    }
    if (published !== null) {
      item.publishedAt = published;
    }
    const betterRaw = pickBetterChaoxingStatus(item.platformStatusText, cw?.status ?? '');
    const mapped = mapChaoxingStatus(betterRaw, cw?.score ?? item.score, cw?.hasHuping ?? false);
    item.status = mapped.status;
    item.platformStatusText = mapped.platformStatusText;
    if (cw !== undefined && cw.score !== null) {
      item.score = cw.score;
    }
    if (item.courseName.trim().length === 0) {
      item.courseName = cw?.courseName ?? notice?.courseName ?? '';
      item.subject = item.courseName;
    }
    const resolvedCid = item.classroomId > 0 ? item.classroomId : (cw?.courseId ?? 0);
    if (resolvedCid > 0) {
      item.classroomId = resolvedCid;
    }
    item.sourceUrl = resolveChaoxingHomeworkListUrl(resolvedCid, cw?.sourceUrl ?? item.sourceUrl, courseWorkUrls);
    merged.push(item);
  }

  for (const cw of courseWorks) {
    const id = `hw-cx-work-${cw.workId}`;
    if (seenIds.has(id)) continue;
    seenIds.add(id);
    const notice = noticeByWorkId.get(cw.workId);
    const item = new TodoItem();
    item.id = id;
    item.kind = TodoKind.Homework;
    item.title = cw.title;
    item.courseName = cw.courseName;
    item.subject = cw.courseName;
    item.classroomId = cw.courseId;
    item.dueAt = cw.dueAt ?? notice?.taskEndAt ?? null;
    item.publishedAt = cw.startAt ?? notice?.taskStartAt ?? notice?.sendTime ?? null;
    const mapped = mapChaoxingStatus(cw.status, cw.score, cw.hasHuping);
    item.status = mapped.status;
    item.platformStatusText = mapped.platformStatusText;
    item.score = cw.score;
    item.sourceUrl = resolveChaoxingHomeworkListUrl(cw.courseId, cw.sourceUrl, courseWorkUrls);
    merged.push(item);
  }

  for (const ex of exams) {
    if (seenIds.has(ex.id)) continue;
    seenIds.add(ex.id);
    const examIdMatch = /^hw-cx-exam-(\d+)$/.exec(ex.id);
    const examId = examIdMatch !== null ? Number(examIdMatch[1]) : 0;
    const notice = (examId > 0 ? noticeByExamId.get(examId) : undefined) ??
      noticeByExamTitle.get(ex.title.toLowerCase());
    const item = TodoItem.from(ex);
    if (notice !== undefined) {
      if (notice.courseName.length > 0) {
        item.courseName = notice.courseName;
        item.subject = notice.courseName;
      }
      if (item.classroomId <= 0 && notice.courseId > 0) {
        item.classroomId = notice.courseId;
      }
      if (notice.taskEndAt !== null) {
        item.dueAt = notice.taskEndAt;
        item.deadlineAnchor = null;
        item.remainingAtSync = null;
      }
      const pub = notice.taskStartAt ?? notice.sendTime;
      if (pub !== null) {
        item.publishedAt = pub;
      }
    }
    merged.push(item);
  }

  for (const act of activities) {
    if (act.activeId <= 0) {
      continue;
    }
    const id = act.kind === 'group_task' ? `hw-cx-group-${act.activeId}` : `hw-cx-discuss-${act.activeId}`;
    if (seenIds.has(id)) {
      continue;
    }
    seenIds.add(id);
    const item = new TodoItem();
    item.id = id;
    item.kind = TodoKind.Homework;
    item.title = act.title;
    item.courseName = act.courseName;
    item.subject = act.courseName;
    item.classroomId = act.courseId;
    item.dueAt = act.endAt;
    item.publishedAt = act.startAt;
    if (act.endAt === null && act.remainingMs !== null) {
      item.deadlineAnchor = anchor;
      item.remainingAtSync = act.remainingMs;
    }
    item.status = act.status;
    item.platformStatusText = act.platformStatusText;
    item.sourceUrl = act.sourceUrl;
    merged.push(item);
  }

  announcements.sort((a: TodoItem, b: TodoItem): number => (b.publishedAt ?? 0) - (a.publishedAt ?? 0));
  return merged.concat(announcements);
}
