const DAY_MS = 86400000;
const HORIZON_MS = 10 * 60000;
const MISSED_MS = 30 * 60000;
const LIVE_VIEW_ACTIVITY_ID = 20261125;
const SHORT_BREAK_MS = 15 * 60000;
const AFTER_WINDOW_MS = 5 * 60000;

function chinaParts(now) {
  const date = new Date(now + 8 * 3600000);
  return {
    year: date.getUTCFullYear(), month: date.getUTCMonth() + 1, day: date.getUTCDate(),
    hour: date.getUTCHours(), minute: date.getUTCMinutes(), weekday: date.getUTCDay() || 7
  };
}

function chinaTimestamp(year, month, day, hour = 0, minute = 0) {
  return Date.UTC(year, month - 1, day, hour - 8, minute, 0, 0);
}

function dayStart(now) {
  const parts = chinaParts(now);
  return chinaTimestamp(parts.year, parts.month, parts.day);
}

function formatTime(value) {
  const parts = chinaParts(value);
  return `${parts.year}-${`${parts.month}`.padStart(2, '0')}-${`${parts.day}`.padStart(2, '0')} ` +
    `${`${parts.hour}`.padStart(2, '0')}:${`${parts.minute}`.padStart(2, '0')}`;
}

function formatHhMm(value) {
  const parts = chinaParts(value);
  return `${`${parts.hour}`.padStart(2, '0')}:${`${parts.minute}`.padStart(2, '0')}`;
}

function dateKey(now) {
  const parts = chinaParts(now);
  return `${parts.year}-${`${parts.month}`.padStart(2, '0')}-${`${parts.day}`.padStart(2, '0')}`;
}

function shouldSend(target, now) {
  return Number.isFinite(target) && target - now <= HORIZON_MS && now - target <= MISSED_MS;
}

function dueAt(item) {
  if (Number.isFinite(item.dueAt)) return item.dueAt;
  if (Number.isFinite(item.deadlineAnchor) && Number.isFinite(item.remainingAtSync)) {
    return item.deadlineAnchor + item.remainingAtSync;
  }
  return null;
}

function monday(value) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(value || ''));
  if (!match) return null;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) return null;
  const timestamp = chinaTimestamp(year, month, day);
  const weekday = chinaParts(timestamp).weekday;
  return timestamp - (weekday - 1) * DAY_MS;
}

function periodTime(periods, period, fallback) {
  const slot = periods.find((value) => value.period === period);
  if (!slot || (slot.startTime === '00:00' && slot.endTime === '00:00')) return fallback;
  return slot;
}

function sessionsForDate(device, timestamp) {
  const schedule = device.schedule || { items: [], periods: [] };
  const start = monday(device.termStartDate || schedule.termStartDate);
  if (start === null) return [];
  const week = Math.floor((timestamp - start) / (7 * DAY_MS)) + 1;
  if (week < 1) return [];
  const weekday = chinaParts(timestamp).weekday;
  const sessions = [];
  for (const item of schedule.items || []) {
    if (item.weekday !== weekday || item.startWeek > week || item.endWeek < week) continue;
    if (item.term && item.term !== device.term) continue;
    const parity = item.weekParity;
    if ((parity === 1 || parity === 'Odd') && week % 2 === 0) continue;
    if ((parity === 2 || parity === 'Even') && week % 2 === 1) continue;
    const startSlot = periodTime(schedule.periods || [], item.startPeriod, { startTime: item.startTime, endTime: item.endTime });
    const endSlot = periodTime(schedule.periods || [], item.endPeriod, { startTime: item.startTime, endTime: item.endTime });
    if (!startSlot || !endSlot) continue;
    let disabled = false;
    for (let period = item.startPeriod; period <= item.endPeriod; period++) {
      const slot = (schedule.periods || []).find((value) => value.period === period);
      if (slot && slot.startTime === '00:00' && slot.endTime === '00:00') disabled = true;
    }
    if (disabled) continue;
    const startAt = timestamp + minutesOfDay(startSlot.startTime) * 60000;
    const endAt = timestamp + minutesOfDay(endSlot.endTime) * 60000;
    if (!Number.isFinite(startAt) || !Number.isFinite(endAt) || endAt <= startAt) continue;
    sessions.push({
      id: `${item.id}:${dateKey(timestamp)}`,
      name: String(item.name || '未命名课程'),
      teacher: String(item.teacher || ''),
      location: String(item.location || ''),
      startAt,
      endAt
    });
  }
  return sessions.sort((left, right) => left.startAt - right.startAt);
}

function minutesOfDay(value) {
  const match = /^(\d{2}):(\d{2})$/.exec(String(value || ''));
  if (!match) return NaN;
  const hour = Number(match[1]);
  const minute = Number(match[2]);
  return hour < 24 && minute < 60 ? hour * 60 + minute : NaN;
}

function compactVisualText(raw, maxUnits) {
  const text = String(raw || '').trim().replace(/\s+/g, ' ');
  if (text.length === 0 || maxUnits <= 0) return '';
  let totalUnits = 0;
  for (let i = 0; i < text.length; ) {
    const code = text.codePointAt(i) || 0;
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
    const code = text.codePointAt(i) || 0;
    const step = code > 0xffff ? 2 : 1;
    const unit = code <= 0x7f ? 0.5 : 1;
    if (used + unit > limit) break;
    out += text.substring(i, i + step);
    used += unit;
    i += step;
  }
  return `${out.trimEnd()}…`;
}

function durationCompactMs(value) {
  const minutes = Math.max(1, Math.round(value / 60000));
  if (minutes <= 120) return compactVisualText(`${minutes}分钟`, 6);
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return compactVisualText(rest > 0 ? `${hours}小时${rest}分` : `${hours}小时`, 6);
}

function buildCourseLiveViewPush(device, now = Date.now()) {
  if (!device || (device.reminders && device.reminders.courseLiveViewEnabled === false)) {
    return null;
  }
  const sessions = sessionsForDate(device, dayStart(now));
  if (sessions.length === 0) return null;

  const rawReminder = Number(device.reminders && device.reminders.classReminderMinutes);
  const upcomingWindowMinutes = Math.max(30, Math.min(60, Math.round(Number.isFinite(rawReminder) ? rawReminder : 30)));
  const upcomingWindowMs = upcomingWindowMinutes * 60000;

  let target = sessions.find((s) => now >= s.startAt && now < s.endAt);
  let phase = target ? 'current' : '';
  const upcoming = sessions.find((s) => now < s.startAt && s.startAt - now <= upcomingWindowMs);
  if (!target && upcoming && upcoming.startAt - now <= SHORT_BREAK_MS) {
    target = upcoming;
    phase = 'upcoming';
  }
  if (!target) {
    const after = sessions
      .filter((s) => now >= s.endAt && now - s.endAt <= AFTER_WINDOW_MS)
      .sort((a, b) => b.endAt - a.endAt)[0];
    if (after) {
      target = after;
      phase = 'after';
    } else if (upcoming) {
      target = upcoming;
      phase = 'upcoming';
    }
  }
  if (!target) return null;

  const shortName = compactVisualText(target.name, 12) || '课程';
  const shortLoc = compactVisualText(target.location, 7);
  const teacher = compactVisualText(target.teacher, 10);
  const fullLoc = compactVisualText(target.location, 12);
  const startLabel = formatHhMm(target.startAt);
  const endLabel = formatHhMm(target.endAt);
  const capsuleContent = compactVisualText(target.name, 4) || (phase === 'upcoming' ? '将上课' : phase === 'current' ? '下课' : '已下课');
  const prevState = device.liveViewState || {};
  const prevSameSession = typeof prevState.lastStateKey === 'string' && prevState.lastStateKey.startsWith(`${target.id}:`);

  let accentColor = '#FF0B8A5E';
  let externalBgColor = '#EEF8F4';
  let operation = phase === 'after' ? 2 : (prevSameSession ? 1 : 0);
  let title = shortName;
  let extensionText = '';
  let contentText = [];
  let layoutData;
  let capsuleData;
  let timer;
  let keepTime = 0;
  let aliveTime = Math.max(15, Math.min(28800, Math.ceil((target.endAt + AFTER_WINDOW_MS - now) / 1000)));
  let progress = 0;
  let stateKey = `${target.id}:${phase}`;

  if (phase === 'upcoming') {
    accentColor = '#FF0A59F7';
    externalBgColor = '#F1F5FF';
    extensionText = '即将上课';
    const suffix = shortLoc ? ` · ${shortLoc}` : ' · 准备上课';
    contentText = [
      { text: '距上课 ' },
      { text: '${placeholder.timer}', textColor: accentColor },
      { text: suffix }
    ];
    const timerMs = Math.max(0, target.startAt - now);
    timer = { time: timerMs, isCountdown: true, isPaused: false };
    layoutData = {
      layoutType: 5,
      firstTitle: startLabel,
      firstContent: '上课时间',
      lastTitle: endLabel,
      lastContent: '下课时间',
      style: 0,
      spaceType: 1,
      spaceText: durationCompactMs(target.endAt - target.startAt) || '即将上课',
      isHorizontalLineDisplayed: true
    };
    if (teacher && fullLoc) layoutData.additionalText = `${teacher} · ${fullLoc}`;
    else if (teacher) layoutData.additionalText = `授课教师：${teacher}`;
    else if (fullLoc) layoutData.additionalText = fullLoc;

    capsuleData = {
      type: 2,
      status: 1,
      icon: 'course_capsule.png',
      content: capsuleContent,
      time: timerMs,
      isCountdown: true,
      isPaused: false,
      backgroundColor: accentColor,
      isContentDisplayed: true
    };
  } else if (phase === 'current') {
    extensionText = `${startLabel}-${endLabel}`;
    progress = Math.max(0, Math.min(100, Math.round((now - target.startAt) * 100 / (target.endAt - target.startAt))));
    stateKey = `${target.id}:current:${Math.floor(progress / 10)}`;
    const suffix = shortLoc ? ` · ${shortLoc}` : ' · 正在上课';
    contentText = [
      { text: '距下课 ' },
      { text: '${placeholder.timer}', textColor: accentColor },
      { text: suffix }
    ];
    const timerMs = Math.max(0, target.endAt - now);
    timer = { time: timerMs, isCountdown: true, isPaused: false };
    layoutData = {
      layoutType: 3,
      progress,
      color: accentColor,
      backgroundColor: '#240B8A5E',
      lineType: 2,
      indicatorType: 0,
      nodeIcons: ['course_node_empty.png', 'course_node_empty.png']
    };
    capsuleData = {
      type: 2,
      status: 1,
      icon: 'course_capsule.png',
      content: capsuleContent,
      time: timerMs,
      isCountdown: true,
      isPaused: false,
      backgroundColor: accentColor,
      isContentDisplayed: true
    };
  } else {
    title = `已下课 · ${shortName}`;
    keepTime = 300;
    aliveTime = 300;
    progress = 100;
    const nextSession = sessions.find((s) => s.startAt > now && s.startAt >= target.endAt);
    if (nextSession) {
      const nextTime = formatHhMm(nextSession.startAt);
      const nextName = compactVisualText(nextSession.name, 8) || '下节课程';
      const nextLoc = compactVisualText(nextSession.location, 7);
      extensionText = `下节 ${nextTime}`;
      contentText = [
        { text: '下节 ' },
        { text: nextTime, textColor: accentColor },
        { text: ` · ${nextName}${nextLoc ? ` · ${nextLoc}` : ''}` }
      ];
    } else {
      extensionText = '已下课';
      contentText = [{ text: `${startLabel}–${endLabel} · 今日课程已结束` }];
    }
    layoutData = {
      layoutType: 3,
      progress: 100,
      color: accentColor,
      backgroundColor: '#240B8A5E',
      lineType: 2,
      indicatorType: 0,
      nodeIcons: ['course_node_empty.png', 'course_node_empty.png']
    };
    capsuleData = {
      type: 1,
      status: -1,
      icon: 'course_capsule.png',
      title: '已下课',
      content: capsuleContent,
      backgroundColor: accentColor
    };
  }

  const baseVersion = Math.floor(now / 1000);
  const version = Number.isFinite(prevState.lastVersion) ? Math.max(baseVersion, prevState.lastVersion + 1) : baseVersion;
  const payload = {
    activityId: LIVE_VIEW_ACTIVITY_ID,
    event: 'SCHEDULE',
    operation,
    version,
    activityData: {
      notificationData: {
        title,
        content: contentText,
        keepTime,
        aliveTime,
        extensionData: { type: 2, text: extensionText },
        layoutData
      },
      capsuleData,
      externalData: {
        title,
        content: [{ text: contentText.map((part) => part.text).join('') }],
        backgroundColor: externalBgColor
      }
    }
  };
  if (timer) {
    payload.timer = timer;
  }
  return { stateKey, phase, session: target, payload };
}

function collectReminders(device, now = Date.now()) {
  const rules = device.reminders || {};
  const done = new Set(device.localState && Array.isArray(device.localState.done) ? device.localState.done : []);
  const sent = device.reminderState && device.reminderState.sent ? device.reminderState.sent : {};
  const result = [];
  const add = (item) => {
    if (!sent[item.id] && shouldSend(item.target, now)) result.push(item);
  };
  if (rules.notifyDueSoon ?? true) {
    for (const todo of device.todos || []) {
      if (todo.kind === 1 || todo.status === 3 || done.has(todo.id)) continue;
      const due = dueAt(todo);
      const hasCustomRemind = Number.isFinite(todo.remindAt);
      if (!hasCustomRemind && due === null) continue;
      const target = hasCustomRemind
        ? todo.remindAt
        : due - Number(rules.dueSoonMinutes ?? 60) * 60000;
      add({
        id: `todo:${todo.id}:${target}`,
        kind: 'todo',
        target,
        title: todo.title,
        body: due !== null ? `截止：${formatTime(due)}` : `提醒：${formatTime(target)}`
      });
    }
  }
  if (rules.notifyOverdue ?? true) {
    const match = /^(\d{2}):(\d{2})$/.exec(rules.overdueDigestTime || '08:00');
    if (match) {
      const overdue = (device.todos || []).filter((todo) => {
        const due = dueAt(todo);
        return todo.kind !== 1 && todo.status !== 3 && !done.has(todo.id) && due !== null && due < now;
      }).length;
      if (overdue > 0) {
        for (const offset of [-1, 0]) {
          const dayTimestamp = dayStart(now) + offset * DAY_MS;
          const parts = chinaParts(dayTimestamp);
          const target = chinaTimestamp(parts.year, parts.month, parts.day, Number(match[1]), Number(match[2]));
          add({
            id: `overdue:${dateKey(dayTimestamp)}`,
            kind: 'overdue',
            target,
            title: '每日逾期摘要',
            body: `当前有 ${overdue} 项事项已逾期，请及时处理。`
          });
        }
      }
    }
  }
  const classReminderMinutes = Number(rules.classReminderMinutes ?? 15);
  for (let offset = -1; offset <= 1; offset++) {
    const timestamp = dayStart(now) + offset * DAY_MS;
    for (const session of sessionsForDate(device, timestamp)) {
      if (classReminderMinutes > 0) {
        add({
          id: `class:${session.id}:start`,
          kind: 'classStart',
          target: session.startAt - classReminderMinutes * 60000,
          title: session.name,
          body: `${formatTime(session.startAt)} 上课${session.location ? ` · ${session.location}` : ''}`
        });
      }
      add({
        id: `class:${session.id}:end`,
        kind: 'classEnd',
        target: session.endAt,
        title: `已下课 · ${session.name}`,
        body: `${formatTime(session.startAt)}–${formatTime(session.endAt)} 已结束，注意休息`
      });
    }
  }
  return result.sort((left, right) => left.target - right.target);
}

module.exports = { collectReminders, buildCourseLiveViewPush, sessionsForDate, shouldSend, chinaTimestamp, dateKey };
