import { TodoItem, TodoSource } from '../model/TodoItem';

export enum AnnouncementCategory {
  ScheduleAndAttendance = 0,
  ExamAndHomework = 1,
  MaterialAndCourseware = 2,
  CourseNotice = 3,
  SystemAndOther = 4
}

export const ANNOUNCEMENT_KEY_ALL: string = 'all';
export const ANNOUNCEMENT_KEY_SCHEDULE: string = 'schedule';
export const ANNOUNCEMENT_KEY_EXAM: string = 'exam';
export const ANNOUNCEMENT_KEY_MATERIAL: string = 'material';
export const ANNOUNCEMENT_KEY_COURSE: string = 'course';
export const ANNOUNCEMENT_KEY_SYSTEM: string = 'system';

export interface AnnouncementCategoryOption {
  key: string;
  label: string;
}

class AnnouncementCategoryOptionImpl implements AnnouncementCategoryOption {
  key: string;
  label: string;

  constructor(key: string, label: string) {
    this.key = key;
    this.label = label;
  }
}

export const ANNOUNCEMENT_CATEGORY_OPTIONS: AnnouncementCategoryOption[] = [
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_ALL, '全部'),
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_SCHEDULE, '调课考勤'),
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_EXAM, '作业考试'),
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_MATERIAL, '课件资料'),
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_COURSE, '课程通知'),
  new AnnouncementCategoryOptionImpl(ANNOUNCEMENT_KEY_SYSTEM, '系统通知')
];

export interface AnnouncementBadgeColors {
  fg: string;
  bg: string;
}

class AnnouncementBadgeColorsImpl implements AnnouncementBadgeColors {
  fg: string;
  bg: string;

  constructor(fg: string, bg: string) {
    this.fg = fg;
    this.bg = bg;
  }
}

const SCHEDULE_KEYWORDS: string[] = [
  '调课', '停课', '补课', '换教室', '教室变更', '改到', '上课地点', '上课时间',
  '线上上课', '线上授课', '腾讯会议', '会议号', '直播课', '签到', '考勤',
  '点名', '请假', '放假', '节假日', '实验时间', '上机时间', '实验地点'
];

const EXAM_KEYWORDS: string[] = [
  '考试', '期中', '期末', '补考', '缓考', '重修', '测验', '小测', '随堂测',
  '作业', '实验报告', '大作业', '论文', '答辩', '结课', '提交', '截止',
  '成绩', '查分', '分数', '互评', '打回', '重做', '学习任务', '考核'
];

const MATERIAL_KEYWORDS: string[] = [
  '课件', 'ppt', 'pdf', '讲义', '资料', '教材', '题库', '复习', '提纲',
  '重点', '答案', '解析', '参考', '视频', '录屏', '回放', '网盘',
  '提取码', '群号', 'qq群', '微信群', '加群'
];

function matchCategoryInText(loweredText: string): AnnouncementCategory | null {
  if (loweredText.length === 0) {
    return null;
  }
  for (const kw of SCHEDULE_KEYWORDS) {
    if (loweredText.indexOf(kw) >= 0) {
      return AnnouncementCategory.ScheduleAndAttendance;
    }
  }
  for (const kw of EXAM_KEYWORDS) {
    if (loweredText.indexOf(kw) >= 0) {
      return AnnouncementCategory.ExamAndHomework;
    }
  }
  for (const kw of MATERIAL_KEYWORDS) {
    if (loweredText.indexOf(kw) >= 0) {
      return AnnouncementCategory.MaterialAndCourseware;
    }
  }
  return null;
}

export function classifyAnnouncement(item: TodoItem): AnnouncementCategory {
  const titleLower = (item.title ?? '').trim().toLowerCase();
  const titleHit = matchCategoryInText(titleLower);
  if (titleHit !== null) {
    return titleHit;
  }
  const bodyLower = (item.note ?? '').trim().toLowerCase();
  const bodyHit = matchCategoryInText(bodyLower);
  if (bodyHit !== null) {
    return bodyHit;
  }
  if (item.source() === TodoSource.Ykt || item.classroomId > 0 || item.subject.trim().length > 0) {
    return AnnouncementCategory.CourseNotice;
  }
  return AnnouncementCategory.SystemAndOther;
}

export function announcementCategoryToKey(cat: AnnouncementCategory): string {
  switch (cat) {
    case AnnouncementCategory.ScheduleAndAttendance:
      return ANNOUNCEMENT_KEY_SCHEDULE;
    case AnnouncementCategory.ExamAndHomework:
      return ANNOUNCEMENT_KEY_EXAM;
    case AnnouncementCategory.MaterialAndCourseware:
      return ANNOUNCEMENT_KEY_MATERIAL;
    case AnnouncementCategory.CourseNotice:
      return ANNOUNCEMENT_KEY_COURSE;
    default:
      return ANNOUNCEMENT_KEY_SYSTEM;
  }
}

export function announcementCategoryToLabel(cat: AnnouncementCategory): string {
  switch (cat) {
    case AnnouncementCategory.ScheduleAndAttendance:
      return '调课考勤';
    case AnnouncementCategory.ExamAndHomework:
      return '作业考试';
    case AnnouncementCategory.MaterialAndCourseware:
      return '课件资料';
    case AnnouncementCategory.CourseNotice:
      return '课程通知';
    default:
      return '系统通知';
  }
}

export function normalizeAnnouncementCategoryKey(key: string): string {
  const lowered = (key ?? '').trim().toLowerCase();
  if (lowered === ANNOUNCEMENT_KEY_SCHEDULE ||
    lowered === ANNOUNCEMENT_KEY_EXAM ||
    lowered === ANNOUNCEMENT_KEY_MATERIAL ||
    lowered === ANNOUNCEMENT_KEY_COURSE ||
    lowered === ANNOUNCEMENT_KEY_SYSTEM) {
    return lowered;
  }
  return ANNOUNCEMENT_KEY_ALL;
}

export function announcementCategoryColors(cat: AnnouncementCategory, dark: boolean): AnnouncementBadgeColors {
  switch (cat) {
    case AnnouncementCategory.ScheduleAndAttendance:
      return dark
        ? new AnnouncementBadgeColorsImpl('#FFC470', '#2E2212')
        : new AnnouncementBadgeColorsImpl('#9A4B00', '#FFF0DB');
    case AnnouncementCategory.ExamAndHomework:
      return dark
        ? new AnnouncementBadgeColorsImpl('#FF9B94', '#3A1B19')
        : new AnnouncementBadgeColorsImpl('#B3261E', '#FCEAE8');
    case AnnouncementCategory.MaterialAndCourseware:
      return dark
        ? new AnnouncementBadgeColorsImpl('#66E3C4', '#15332C')
        : new AnnouncementBadgeColorsImpl('#0B6352', '#E0F4EF');
    case AnnouncementCategory.CourseNotice:
      return dark
        ? new AnnouncementBadgeColorsImpl('#87B9FF', '#182A47')
        : new AnnouncementBadgeColorsImpl('#084AD4', '#E5EEFE');
    default:
      return dark
        ? new AnnouncementBadgeColorsImpl('#C7CDD9', '#2C2F36')
        : new AnnouncementBadgeColorsImpl('#45484F', '#ECEEF2');
  }
}
