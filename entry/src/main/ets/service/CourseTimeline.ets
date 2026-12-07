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
  capsuleContent: string = '';
  timerMs: number = 0;
  countdown: boolean = false;
  progress: number = 0;
  aliveSeconds: number = 15;
}

interface TimedSession {
  session: ClassSession;
  startAt: number;
  endAt: number;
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
  result.capsuleContent = `${session.name} · ${session.startTime}–${session.endTime}`;
  const location = session.location.trim().length > 0 ? ` · ${session.location}` : '';
  if (phase === 'upcoming') {
    result.title = `即将上课 · ${session.name}`;
    result.detail = `${session.startTime} 上课${location} · 距上课 ${duration(timed.startAt - now)}`;
    result.timerMs = Math.max(0, timed.startAt - now);
    result.countdown = true;
  } else if (phase === 'current') {
    result.title = `上课中 · ${session.name}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 已进行 ${duration(now - timed.startAt)}`;
    result.timerMs = Math.max(0, now - timed.startAt);
    result.progress = Math.max(0, Math.min(100, (now - timed.startAt) * 100 / (timed.endAt - timed.startAt)));
  } else {
    result.title = `已下课 · ${session.name}`;
    result.detail = `${session.startTime}–${session.endTime}${location} · 已下课 ${duration(now - timed.endAt)}`;
    result.progress = 100;
  }
  result.aliveSeconds = Math.max(15, Math.min(28800, Math.ceil((timed.endAt + 600000 - now) / 1000)));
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
  const upcoming = items.find((item: TimedSession): boolean => now < item.startAt && item.startAt - now <= 7200000);
  if (upcoming && upcoming.startAt - now <= 900000) {
    return create(upcoming, 'upcoming', now);
  }
  const after = items.filter((item: TimedSession): boolean => now >= item.endAt && now - item.endAt <= 600000)
    .sort((left: TimedSession, right: TimedSession): number => right.endAt - left.endAt)[0];
  if (after) return create(after, 'after', now);
  return upcoming ? create(upcoming, 'upcoming', now) : null;
}
