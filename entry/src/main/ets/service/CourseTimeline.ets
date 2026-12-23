import { parseLocalDateTime } from '../common/DateUtils';
import { ClassSession } from '../model/Schedule';

export class CourseTimeline {
  key: string = '';
  phase: string = '';
  session: ClassSession = new ClassSession();
  startAt: number = 0;
  endAt: number = 0;
  title: string = '';
  detail: string = '';
  shortName: string = '';
  shortLocation: string = '';
  teacherText: string = '';
  capsuleTitle: string = '';
  capsuleContent: string = '';
  contentText: string = '';
  contentPrefix: string = '';
  contentHighlight: string = '';
  contentSuffix: string = '';
  extensionText: string = '';
  additionalText: string = '';
  accentColor: string = '#FF0A59F7';
  trackBackgroundColor: string = '#240B8A5E';
  externalBgColor: string = '#F1F5FF';
  nextCourseSummary: string = '';
  startLabel: string = '';
  endLabel: string = '';
  spaceText: string = '';
  timerMs: number = 0;
  countdown: boolean = false;
  progress: number = 0;
  keepSeconds: number = 0;
  aliveSeconds: number = 15;
}

interface TimedSession {
  session: ClassSession;
  startAt: number;
  endAt: number;
}

const SHORT_BREAK_MS: number = 900000;
const AFTER_WINDOW_MS: number = 300000;
const PROGRESS_TICK_MS: number = 120000;
const UPCOMING_COLOR: string = '#FF0A59F7';
const CURRENT_COLOR: string = '#FF0B8A5E';
const TRACK_BG_COLOR: string = '#240B8A5E';
const UPCOMING_EXTERNAL_BG: string = '#F1F5FF';
const CURRENT_EXTERNAL_BG: string = '#EEF8F4';

export function compactText(raw: string, maxUnits: number): string {
  const text = raw.trim().replace(/\s+/g, ' ');
  if (text.length === 0 || maxUnits <= 0) return '';
  let totalUnits = 0;
  for (let i = 0; i < text.length; ) {
    const code = text.codePointAt(i) ?? 0;
    const step = code > 0xffff ? 2 : 1;
    totalUnits += code <= 0x7f ? 0.5 : 1;
    i += step;
  }
  if (totalUnits <= maxUnits) return text;
  if (maxUnits <= 1) return '…';
  const limit = maxUnits - 1;
  let used = 0;
  let out = '';
  for (let i = 0; i < text.length; ) {
    const code = text.codePointAt(i) ?? 0;
    const step = code > 0xffff ? 2 : 1;
    const unit = code <= 0x7f ? 0.5 : 1;
    if (used + unit > limit) break;
    out += text.substring(i, i + step);
    used += unit;
    i += step;
  }
  return `${out.trimEnd()}…`;
}

function duration(value: number): string {
  const minutes = Math.max(1, Math.ceil(value / 60000));
  if (minutes < 60) return `${minutes} 分钟`;
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return rest > 0 ? `${hours} 小时 ${rest} 分钟` : `${hours} 小时`;
}

function durationCompact(value: number): string {
  const minutes = Math.max(1, Math.round(value / 60000));
  if (minutes <= 120) {
    return compactText(`${minutes}分钟`, 6);
  }
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  const raw = rest > 0 ? `${hours}小时${rest}分` : `${hours}小时`;
  return compactText(raw, 6);
}

function timed(session: ClassSession): TimedSession | null {
  const startAt = parseLocalDateTime(`${session.date} ${session.startTime}`);
  const rawEndAt = parseLocalDateTime(`${session.date} ${session.endTime}`);
  if (startAt === null || rawEndAt === null) return null;
  const endAt = rawEndAt <= startAt ? rawEndAt + 86400000 : rawEndAt;
  return { session, startAt, endAt };
}

function normalizeUpcomingWindowMs(upcomingWindowMinutes: number): number {
  const minutes = Math.max(15, Math.min(60, Math.round(upcomingWindowMinutes || 30)));
  return minutes * 60000;
}

function create(
  item: TimedSession,
  phase: string,
  now: number,
  nextItem: TimedSession | null = null
): CourseTimeline {
  const result = new CourseTimeline();
  const session = item.session;
  result.key = `${session.scheduleItemId}:${session.date}:${session.startTime}`;
  result.phase = phase;
  result.session = session;
  result.startAt = item.startAt;
  result.endAt = item.endAt;
  result.shortName = compactText(session.name, 12) || '课程';
  result.shortLocation = compactText(session.location, 7);
  const teacher = compactText(session.teacher ?? '', 10);
  result.teacherText = teacher.length > 0 ? `授课教师：${teacher}` : '';
  const fullLocation = compactText(session.location, 12);
  if (teacher.length > 0 && fullLocation.length > 0) {
    result.additionalText = `${teacher} · ${fullLocation}`;
  } else if (teacher.length > 0) {
    result.additionalText = result.teacherText;
  } else if (fullLocation.length > 0) {
    result.additionalText = fullLocation;
  } else {
    result.additionalText = '';
  }
  result.startLabel = session.startTime;
  result.endLabel = session.endTime;
  result.spaceText = durationCompact(item.endAt - item.startAt) || '即将上课';
  const capsuleFallback = phase === 'upcoming' ? '将上课' : (phase === 'current' ? '下课' : '已下课');
  result.capsuleContent = compactText(session.name, 4) || capsuleFallback;
  const location = session.location.trim().length > 0 ? ` · ${session.location.trim()}` : '';
  result.trackBackgroundColor = TRACK_BG_COLOR;

  if (phase === 'upcoming') {
    result.accentColor = UPCOMING_COLOR;
    result.externalBgColor = UPCOMING_EXTERNAL_BG;
    result.title = result.shortName;
    result.extensionText = '即将上课';
    result.detail = `${session.startTime} 上课${location} · 距上课 ${duration(item.startAt - now)}`;
    result.contentPrefix = '距上课 ';
    result.contentHighlight = '${placeholder.timer}';
    result.contentSuffix = result.shortLocation.length > 0 ? ` · ${result.shortLocation}` : ' · 准备上课';
    result.contentText = `${result.contentPrefix}${result.contentHighlight}${result.contentSuffix}`;
    result.timerMs = Math.max(0, item.startAt - now);
    result.countdown = true;
    result.progress = 0;
    result.keepSeconds = 0;
    result.aliveSeconds = Math.max(15, Math.min(28800, Math.ceil((item.endAt + AFTER_WINDOW_MS - now) / 1000)));
  } else if (phase === 'current') {
    result.accentColor = CURRENT_COLOR;
    result.externalBgColor = CURRENT_EXTERNAL_BG;
    result.title = result.shortName;
    result.extensionText = `${session.startTime}-${session.endTime}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 距下课 ${duration(item.endAt - now)}`;
    result.contentPrefix = '距下课 ';
    result.contentHighlight = '${placeholder.timer}';
    result.contentSuffix = result.shortLocation.length > 0 ? ` · ${result.shortLocation}` : ' · 正在上课';
    result.contentText = `${result.contentPrefix}${result.contentHighlight}${result.contentSuffix}`;
    result.timerMs = Math.max(0, item.endAt - now);
    result.countdown = true;
    result.progress = Math.max(0, Math.min(100, (now - item.startAt) * 100 / (item.endAt - item.startAt)));
    result.keepSeconds = 0;
    result.aliveSeconds = Math.max(15, Math.min(28800, Math.ceil((item.endAt + AFTER_WINDOW_MS - now) / 1000)));
  } else {
    result.accentColor = CURRENT_COLOR;
    result.externalBgColor = CURRENT_EXTERNAL_BG;
    result.title = `已下课 · ${result.shortName}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 已下课 ${duration(now - item.endAt)}`;
    if (nextItem !== null) {
      const nextLoc = compactText(nextItem.session.location, 7);
      const nextName = compactText(nextItem.session.name, 8) || '下节课程';
      result.extensionText = `下节 ${nextItem.session.startTime}`;
      result.contentPrefix = '下节 ';
      result.contentHighlight = nextItem.session.startTime;
      result.contentSuffix = ` · ${nextName}${nextLoc.length > 0 ? ` · ${nextLoc}` : ''}`;
      result.contentText = `${result.contentPrefix}${result.contentHighlight}${result.contentSuffix}`;
      result.nextCourseSummary = result.contentText;
    } else {
      result.extensionText = '已下课';
      result.contentPrefix = `${session.startTime}–${session.endTime} · 今日课程已结束`;
      result.contentHighlight = '';
      result.contentSuffix = '';
      result.contentText = result.contentPrefix;
      result.nextCourseSummary = '';
    }
    result.capsuleTitle = '已下课';
    result.timerMs = 0;
    result.countdown = false;
    result.progress = 100;
    result.keepSeconds = 300;
    result.aliveSeconds = 300;
  }
  return result;
}

export function buildCourseTimeline(
  sessions: ClassSession[],
  now: number,
  upcomingWindowMinutes: number = 30
): CourseTimeline | null {
  const upcomingWindowMs = normalizeUpcomingWindowMs(upcomingWindowMinutes);
  const items: TimedSession[] = [];
  for (const session of sessions) {
    const item = timed(session);
    if (item !== null) items.push(item);
  }
  items.sort((left: TimedSession, right: TimedSession): number => left.startAt - right.startAt);
  const current = items.find((item: TimedSession): boolean => now >= item.startAt && now < item.endAt);
  if (current) return create(current, 'current', now);
  const upcoming = items.find((item: TimedSession): boolean => now < item.startAt && item.startAt - now <= upcomingWindowMs);
  if (upcoming && upcoming.startAt - now <= SHORT_BREAK_MS) {
    return create(upcoming, 'upcoming', now);
  }
  const after = items.filter((item: TimedSession): boolean => now >= item.endAt && now - item.endAt <= AFTER_WINDOW_MS)
    .sort((left: TimedSession, right: TimedSession): number => right.endAt - left.endAt)[0];
  if (after) {
    const nextSession = items.find((item: TimedSession): boolean => item.startAt > now && item.startAt >= after.endAt) ?? null;
    return create(after, 'after', now, nextSession);
  }
  return upcoming ? create(upcoming, 'upcoming', now) : null;
}

export function nextLiveViewTransitionDelayMs(
  sessions: ClassSession[],
  now: number,
  upcomingWindowMinutes: number = 30
): number {
  const upcomingWindowMs = normalizeUpcomingWindowMs(upcomingWindowMinutes);
  const candidates: number[] = [];
  for (const session of sessions) {
    const item = timed(session);
    if (item === null) continue;
    const boundaries = [
      item.startAt - upcomingWindowMs,
      item.startAt,
      item.endAt,
      item.endAt + AFTER_WINDOW_MS
    ];
    for (const ts of boundaries) {
      if (ts > now) {
        candidates.push(ts);
      }
    }
    if (now >= item.startAt && now < item.endAt) {
      const progressTick = now + PROGRESS_TICK_MS;
      if (progressTick < item.endAt) {
        candidates.push(progressTick);
      }
    }
  }
  if (candidates.length === 0) {
    return 0;
  }
  let earliest = candidates[0];
  for (let i = 1; i < candidates.length; i++) {
    if (candidates[i] < earliest) {
      earliest = candidates[i];
    }
  }
  return Math.max(1000, earliest - now);
}
