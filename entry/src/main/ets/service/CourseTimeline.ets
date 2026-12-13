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

const UPCOMING_WINDOW_MS: number = 1800000;
const SHORT_BREAK_MS: number = 900000;
const AFTER_WINDOW_MS: number = 300000;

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

function timed(session: ClassSession): TimedSession | null {
  const startAt = parseLocalDateTime(`${session.date} ${session.startTime}`);
  const rawEndAt = parseLocalDateTime(`${session.date} ${session.endTime}`);
  if (startAt === null || rawEndAt === null) return null;
  const endAt = rawEndAt <= startAt ? rawEndAt + 86400000 : rawEndAt;
  return { session, startAt, endAt };
}

function create(timed: TimedSession, phase: string, now: number): CourseTimeline {
  const result = new CourseTimeline();
  const session = timed.session;
  result.key = `${session.scheduleItemId}:${session.date}:${session.startTime}`;
  result.phase = phase;
  result.session = session;
  result.startAt = timed.startAt;
  result.endAt = timed.endAt;
  result.shortName = compactText(session.name, 10) || '课程';
  result.shortLocation = compactText(session.location, 7);
  const teacher = compactText(session.teacher ?? '', 10);
  result.teacherText = teacher.length > 0 ? `授课教师：${teacher}` : '';
  result.startLabel = session.startTime;
  result.endLabel = session.endTime;
  result.spaceText = compactText(session.location, 6) || '即将上课';
  const capsuleFallback = phase === 'upcoming' ? '即将上课' : (phase === 'current' ? '上课中' : '已下课');
  result.capsuleContent = compactText(session.name, 6) || capsuleFallback;
  const location = session.location.trim().length > 0 ? ` · ${session.location.trim()}` : '';
  if (phase === 'upcoming') {
    result.title = `即将上课 · ${result.shortName}`;
    result.detail = `${session.startTime} 上课${location} · 距上课 ${duration(timed.startAt - now)}`;
    result.contentText = result.shortLocation.length > 0
      ? `${result.shortLocation} · 距上课 ${'${placeholder.timer}'}`
      : `${session.startTime} · 距上课 ${'${placeholder.timer}'}`;
    result.timerMs = Math.max(0, timed.startAt - now);
    result.countdown = true;
    result.progress = 0;
    result.keepSeconds = 0;
    result.aliveSeconds = Math.max(15, Math.min(28800, Math.ceil((timed.endAt + AFTER_WINDOW_MS - now) / 1000)));
  } else if (phase === 'current') {
    result.title = `上课中 · ${result.shortName}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 已进行 ${duration(now - timed.startAt)}`;
    result.contentText = result.shortLocation.length > 0
      ? `${result.shortLocation} · 已进行 ${'${placeholder.timer}'}`
      : `${session.startTime}–${session.endTime} · 已进行 ${'${placeholder.timer}'}`;
    result.timerMs = Math.max(0, now - timed.startAt);
    result.countdown = false;
    result.progress = Math.max(0, Math.min(100, (now - timed.startAt) * 100 / (timed.endAt - timed.startAt)));
    result.keepSeconds = 0;
    result.aliveSeconds = Math.max(15, Math.min(28800, Math.ceil((timed.endAt + AFTER_WINDOW_MS - now) / 1000)));
  } else {
    result.title = `已下课 · ${result.shortName}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 已下课 ${duration(now - timed.endAt)}`;
    result.contentText = `${session.startTime}–${session.endTime} · 课程已结束`;
    result.capsuleTitle = '已下课';
    result.timerMs = 0;
    result.countdown = false;
    result.progress = 100;
    result.keepSeconds = 300;
    result.aliveSeconds = 300;
  }
  return result;
}

export function buildCourseTimeline(sessions: ClassSession[], now: number): CourseTimeline | null {
  const items: TimedSession[] = [];
  for (const session of sessions) {
    const item = timed(session);
    if (item !== null) items.push(item);
  }
  items.sort((left: TimedSession, right: TimedSession): number => left.startAt - right.startAt);
  const current = items.find((item: TimedSession): boolean => now >= item.startAt && now < item.endAt);
  if (current) return create(current, 'current', now);
  const upcoming = items.find((item: TimedSession): boolean => now < item.startAt && item.startAt - now <= UPCOMING_WINDOW_MS);
  if (upcoming && upcoming.startAt - now <= SHORT_BREAK_MS) {
    return create(upcoming, 'upcoming', now);
  }
  const after = items.filter((item: TimedSession): boolean => now >= item.endAt && now - item.endAt <= AFTER_WINDOW_MS)
    .sort((left: TimedSession, right: TimedSession): number => right.endAt - left.endAt)[0];
  if (after) return create(after, 'after', now);
  return upcoming ? create(upcoming, 'upcoming', now) : null;
}
