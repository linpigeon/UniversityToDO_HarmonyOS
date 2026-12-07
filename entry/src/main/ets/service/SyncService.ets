import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { CourseSummary } from '../model/Course';
import { NetworkClient, cookieValue } from './NetworkClient';
import { cleanHtml, parseChaoxingTasks, parsePendingTaskPointCount, parsePigaiTasks } from './SourceParsers';

type FlexibleValue = string | number | boolean | null;

interface YktCourseMeta {
  id?: FlexibleValue;
  name?: string;
}

interface YktCourse {
  classroom_id?: FlexibleValue;
  name?: string;
  term?: FlexibleValue;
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

interface YktArchivedClassroom {
  id?: FlexibleValue;
  name?: string;
  term?: FlexibleValue;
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
  uv_id: number = 3214;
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
  async syncYkt(cookie: string, term: number, universityId: number, previous: TodoItem[],
    previousSignatures: Record<string, string>, fullSyncedAt: Record<string, number>): Promise<YktSyncResult> {
    const result = new YktSyncResult();
    for (const key of Object.keys(previousSignatures)) {
      result.courseSignatures[key] = previousSignatures[key];
    }
    for (const key of Object.keys(fullSyncedAt)) {
      result.courseFullSyncedAt[key] = fullSyncedAt[key];
    }
    const base = 'https://changjiang.yuketang.cn';
    const headers: Record<string, string> = { 'xtbz': 'ykt' };
    const courseText = await NetworkClient.get(`${base}/v2/api/web/courses/list?identity=2`, cookie, `${base}/`, headers);
    const courseResponse = JSON.parse(courseText) as YktCourseListResponse;
    const courseList = courseResponse.data?.list;
    if (!Array.isArray(courseList)) {
      throw new Error('课程列表返回格式异常');
    }
    const courses = courseList.filter((course: YktCourse) =>
      flexibleNumber(course.term) === term && flexibleNumber(course.classroom_id) !== null);
    try {
      const archiveText = await NetworkClient.get(`${base}/v2/api/web/classroom_archive`, cookie, `${base}/`, headers);
      const archived = (JSON.parse(archiveText) as YktArchiveResponse).data?.classrooms ?? [];
      for (const classroom of archived) {
        const classroomId = flexibleNumber(classroom.id);
        if (flexibleNumber(classroom.term) !== term || classroomId === null ||
          courses.some((course: YktCourse) => flexibleNumber(course.classroom_id) === classroomId)) {
          continue;
        }
        const course: YktCourse = {
          classroom_id: classroomId,
          name: classroom.name,
          term: classroom.term,
          course: classroom.course
        };
        courses.push(course);
      }
    } catch (error) {
      if (error instanceof Error && error.message.indexOf('登录态') >= 0) {
        throw error;
      }
      result.warnings.push(`归档课程读取失败（${this.errorReason(error)}）`);
    }
    if (courses.length === 0) {
      result.canReplace = false;
      result.items = previous;
      result.warnings.push('当前学期接口返回 0 门课程，已保留雨课堂缓存');
      return result;
    }
    for (const course of courses) {
      const classroomId = flexibleNumber(course.classroom_id) ?? 0;
      const courseName = course.name ?? '雨课堂课程';
      const cached = previous.filter((item: TodoItem) => item.classroomId === classroomId);
      let activities: YktActivity[] = [];
      try {
        const logText = await NetworkClient.get(
          `${base}/v2/api/web/logs/learn/${classroomId}?actype=-1&page=0&offset=500&sort=-1&term=latest&uv_id=${universityId}`,
          cookie, `${base}/`, headers);
        const activityList = (JSON.parse(logText) as YktLogResponse).data?.activities;
        if (!Array.isArray(activityList)) {
          throw new Error('学习日志返回格式异常');
        }
        activities = activityList;
      } catch (error) {
        if (error instanceof Error && error.message.indexOf('登录态') >= 0) {
          throw error;
        }
        result.warnings.push(`${courseName}：学习日志读取失败，已保留该课缓存（${this.errorReason(error)}）`);
        result.items.push(...cached);
        await delay(200);
        continue;
      }

      const signature = this.activitySignature(activities);
      const signatureKey = `${classroomId}`;
      const hasChapterTask = activities.some((activity: YktActivity) => activity.type === 5 || activity.type === 19);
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
              `${base}/mooc-api/v1/lms/learn/course/chapter?cid=${classroomId}&term=latest&uv_id=${universityId}&classroom_id=${classroomId}`,
              cookie, `${base}/`, headers);
            const chapterList = (JSON.parse(chapterText) as YktChapterResponse).data?.course_chapter;
            if (!Array.isArray(chapterList)) {
              throw new Error('章节信息返回格式异常');
            }
            chapters = chapterList;
            chaptersOk = true;
            result.courseFullSyncedAt[signatureKey] = Date.now();
          } catch (error) {
            if (error instanceof Error && error.message.indexOf('登录态') >= 0) {
              throw error;
            }
            result.warnings.push(`${courseName}：章节信息读取失败（${this.errorReason(error)}）`);
          }
        }
        await delay(200);
        try {
          const request = new YktProgressRequest();
          request.classroom_id = classroomId;
          request.cid = classroomId;
          request.uv_id = universityId;
          const csrf = cookieValue(cookie, 'csrftoken');
          const progressHeaders: Record<string, string> = { 'xtbz': 'ykt', 'X-CSRFToken': csrf };
          const progressText = await NetworkClient.postJson(
            `${base}/mooc-api/v1/lms/learn/course/pub_new_pro?cid=${classroomId}&term=latest&uv_id=${universityId}&classroom_id=${classroomId}`,
            cookie, `${base}/`, JSON.stringify(request), progressHeaders);
          const schedules = (JSON.parse(progressText) as YktProgressResponse).data?.leaf_schedules;
          if (!schedules || Array.isArray(schedules)) {
            throw new Error('作业进度返回格式异常');
          }
          progress = schedules;
          progressLoaded = true;
        } catch (error) {
          if (error instanceof Error && error.message.indexOf('登录态') >= 0) {
            throw error;
          }
          result.warnings.push(`${courseName}：作业进度读取失败（${this.errorReason(error)}）`);
        }
      }
      for (const activity of activities) {
        const mapped = this.mapYktActivity(activity, course, classroomId, universityId, chapters, progress, cached);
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
      }
      await delay(200);
    }
    return result;
  }

  private errorReason(error: Object): string {
    return error instanceof Error ? error.message : `${error}`;
  }

  private activitySignature(activities: YktActivity[]): string {
    const content = activities.filter((activity: YktActivity) => activity.type === 5 || activity.type === 19)
      .map((activity: YktActivity): string =>
        `${flexibleNumber(activity.id) ?? ''}|${activity.type ?? ''}|${cleanHtml(activity.title ?? '')}|` +
        `${flexibleNumber(activity.create_time) ?? ''}|${flexibleNumber(activity.content?.leaf_id) ?? ''}|` +
        `${flexibleNumber(activity.content?.score_d) ?? ''}`)
      .join('\n');
    let hash = 2166136261;
    for (let index = 0; index < content.length; index++) {
      hash = Math.imul(hash ^ content.charCodeAt(index), 16777619) >>> 0;
    }
    return hash.toString(16).padStart(8, '0');
  }

  private mapYktActivity(activity: YktActivity, course: YktCourse, classroomId: number,
    universityId: number, chapters: YktChapter[], progress: Record<string, YktProgressValue>,
    cached: TodoItem[]): TodoItem | null {
    if (activity.type !== 5 && activity.type !== 9 && activity.type !== 19) {
      return null;
    }
    const id = flexibleNumber(activity.id) ?? 0;
    const coursewareId = flexibleNumber(activity.courseware_id) ?? 0;
    const originalLeafId = activity.type === 5 ? coursewareId : flexibleNumber(activity.content?.leaf_id) ?? 0;
    const title = cleanHtml(activity.title ?? '');
    if (id <= 0 || title.length === 0 || (activity.type !== 9 && originalLeafId <= 0)) {
      return null;
    }
    const cachedItem: TodoItem | undefined = activity.type === 9 ? undefined : cached.find((item: TodoItem) => item.title === title);
    const cachedLeafId: number = cachedItem ? Number(cachedItem.id.substring(cachedItem.id.lastIndexOf('-') + 1)) : 0;
    const chapterLeaf: YktLeaf | null = activity.type === 9 ? null : this.findChapterLeaf(chapters, title);
    const progressLeafId = flexibleNumber(chapterLeaf?.id) ?? (cachedLeafId > 0 ? cachedLeafId : originalLeafId);
    const item = new TodoItem();
    item.kind = activity.type === 9 ? TodoKind.Announcement : TodoKind.Homework;
    item.id = activity.type === 9 ? `ann-${classroomId}-${id}` : `hw-${classroomId}-${progressLeafId}`;
    item.title = title;
    item.courseName = course.name ?? '';
    item.subject = course.course?.name ?? course.name ?? '';
    item.classroomId = classroomId;
    item.publishedAt = cleanTimestamp(activity.create_time);
    item.status = TodoStatus.Unknown;
    const base = 'https://changjiang.yuketang.cn';
    if (activity.type === 9) {
      item.noticeId = coursewareId;
      item.sourceUrl = `${base}/v2/web/noticeView/${classroomId}/${coursewareId}?identity=0&type=9`;
    } else if (activity.type === 5) {
      item.sourceUrl = `${base}/v2/web/exam/${classroomId}/${coursewareId}`;
      item.dueAt = cleanTimestamp(chapterLeaf?.score_deadline);
    } else {
      const exerciseId = flexibleNumber(activity.content?.leaf_type_id) ?? originalLeafId;
      const skuId = flexibleNumber(activity.content?.sku_id) ?? 0;
      item.sourceUrl = `${base}/v2/web/exercise/${classroomId}/${exerciseId}/${skuId}`;
      item.dueAt = cleanTimestamp(activity.content?.score_d) ?? cleanTimestamp(chapterLeaf?.score_deadline);
    }
    if (item.kind === TodoKind.Homework) {
      const value = progress[`${progressLeafId}`];
      if (value !== undefined && typeof value !== 'number') {
        item.done = flexibleNumber(value.done);
        item.total = flexibleNumber(value.total);
        item.score = flexibleNumber(value.score);
        if (item.done !== null && item.total !== null && item.total > 0 && item.done >= item.total) {
          item.status = TodoStatus.Completed;
        } else if (item.done === 0) {
          item.status = TodoStatus.NotStarted;
        } else if (item.done !== null && item.total !== null && item.done > 0) {
          item.status = TodoStatus.InProgress;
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

  async syncChaoxing(cookie: string, previous: CourseSummary[]): Promise<ChaoxingSyncResult> {
    const result = new ChaoxingSyncResult();
    const base = 'https://mooc1-api.chaoxing.com';
    const work = await NetworkClient.get(`${base}/work/stu-work`, cookie, `${base}/`);
    const exams = await NetworkClient.get(`${base}/exam-ans/exam/phone/examcode`, cookie, `${base}/`);
    const anchor = Date.now();
    result.items = parseChaoxingTasks(work, false, anchor).concat(parseChaoxingTasks(exams, true, anchor));
    const courseText = await NetworkClient.get(`${base}/mycourse/backclazzdata?view=json&rss=1`, cookie, `${base}/`);
    const channels = (JSON.parse(courseText) as ChaoxingCourseResponse).channelList;
    if (!Array.isArray(channels)) {
      throw new Error('学习通课程列表返回格式异常');
    }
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
      course.name = courseData.name ?? content.name ?? '';
      try {
        const page = await NetworkClient.get(
          `https://mooc1-2.chaoxing.com/visit/stucoursemiddle?courseid=${courseId}&clazzid=${clazzId}&vc=1&cpi=${personId}`,
          cookie, 'https://mooc1-2.chaoxing.com/');
        course.pendingCount = parsePendingTaskPointCount(page);
        result.courses.push(course);
      } catch (error) {
        const cached = previous.find((item: CourseSummary) => item.courseId === courseId && item.clazzId === clazzId);
        if (cached) {
          result.courses.push(cached);
        }
        result.warnings.push(`${course.name}：任务点暂时无法读取`);
      }
      await delay(200);
    }
    return result;
  }

  async syncPigai(cookie: string): Promise<TodoItem[]> {
    const html = await NetworkClient.get('https://www.pigai.org/index.php?c=write&a=waitComplete&bf=4',
      cookie, 'https://www.pigai.org/');
    return parsePigaiTasks(html);
  }
}
