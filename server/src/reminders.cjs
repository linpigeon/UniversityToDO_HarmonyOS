const DAY_MS = 86400000;
const HORIZON_MS = 10 * 60000;
const MISSED_MS = 30 * 60000;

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

module.exports = { collectReminders, sessionsForDate, shouldSend, chinaTimestamp, dateKey };
