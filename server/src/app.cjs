const http = require('node:http');
const crypto = require('node:crypto');

function json(response, status, value) {
  const body = JSON.stringify(value);
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff'
  });
  response.end(body);
}

function authorized(request, apiKey) {
  const header = request.headers.authorization || '';
  const supplied = header.startsWith('Bearer ') ? header.slice(7) : '';
  const expected = typeof apiKey === 'string' ? apiKey : '';
  const left = crypto.createHash('sha256').update(supplied).digest();
  const right = crypto.createHash('sha256').update(expected).digest();
  const equal = crypto.timingSafeEqual(left, right);
  return supplied.length > 0 && expected.length > 0 && equal;
}

async function readJson(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 2 * 1024 * 1024) throw Object.assign(new Error('请求体过大'), { statusCode: 413 });
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch (_) {
    throw Object.assign(new Error('JSON 请求体无效'), { statusCode: 400 });
  }
}

function validateUtility(value) {
  if (value === undefined) return undefined;
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw Object.assign(new Error('水电配置无效'), { statusCode: 400 });
  }
  const account = value.electricityAccount === undefined ? '' : String(value.electricityAccount).trim();
  if (account.length > 64) throw Object.assign(new Error('电费账号过长'), { statusCode: 400 });
  const threshold = Number(value.electricityLowThreshold ?? 20);
  if (!Number.isFinite(threshold) || threshold < 0 || threshold > 100000) {
    throw Object.assign(new Error('电费提醒阈值无效'), { statusCode: 400 });
  }
  for (const key of ['notifyElectricityLowBalance', 'notifyWaterBill']) {
    if (value[key] !== undefined && typeof value[key] !== 'boolean') {
      throw Object.assign(new Error(`${key} 必须为布尔值`), { statusCode: 400 });
    }
  }
  return {
    electricityAccount: account,
    electricityLowThreshold: threshold,
    notifyElectricityLowBalance: value.notifyElectricityLowBalance ?? true,
    notifyWaterBill: value.notifyWaterBill ?? true
  };
}

function validateReminders(value) {
  if (value === undefined) return undefined;
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw Object.assign(new Error('提醒配置无效'), { statusCode: 400 });
  }
  const source = value;
  const dueSoonMinutes = Number(source.dueSoonMinutes ?? 60);
  const classReminderMinutes = Number(source.classReminderMinutes ?? 15);
  if (!Number.isFinite(dueSoonMinutes) || dueSoonMinutes < 5 || dueSoonMinutes > 1440 ||
    !Number.isFinite(classReminderMinutes) || classReminderMinutes < 0 || classReminderMinutes > 120) {
    throw Object.assign(new Error('提醒时间配置无效'), { statusCode: 400 });
  }
  for (const key of ['notifyOnNewHomework', 'notifyDueSoon', 'notifyOverdue', 'courseLiveViewEnabled']) {
    if (source[key] !== undefined && typeof source[key] !== 'boolean') {
      throw Object.assign(new Error(`${key} 必须为布尔值`), { statusCode: 400 });
    }
  }
  if (source.overdueDigestTime !== undefined && !/^([01]\d|2[0-3]):[0-5]\d$/.test(source.overdueDigestTime)) {
    throw Object.assign(new Error('逾期摘要时间无效'), { statusCode: 400 });
  }
  return {
    notifyOnNewHomework: source.notifyOnNewHomework ?? true,
    notifyDueSoon: source.notifyDueSoon ?? true,
    dueSoonMinutes,
    notifyOverdue: source.notifyOverdue ?? true,
    overdueDigestTime: source.overdueDigestTime || '08:00',
    classReminderMinutes,
    courseLiveViewEnabled: source.courseLiveViewEnabled ?? true
  };
}

const TODO_NUMBER_FIELDS = [
  'kind', 'classroomId', 'dueAt', 'deadlineAnchor', 'remainingAtSync', 'publishedAt',
  'status', 'done', 'total', 'score', 'noticeId', 'priority', 'remindAt'
];

function invalidTodo() {
  return Object.assign(new Error('待办数据无效'), { statusCode: 400 });
}

function validateTodos(value) {
  if (value === undefined || value === null) return [];
  if (!Array.isArray(value) || value.length > 2000) throw invalidTodo();
  return value.map((todo) => {
    if (!todo || typeof todo !== 'object' || Array.isArray(todo)) throw invalidTodo();
    if (typeof todo.id !== 'string' || todo.id.length === 0 || todo.id.length > 512) throw invalidTodo();
    if (typeof todo.title !== 'string' || todo.title.length === 0 || todo.title.length > 1000) throw invalidTodo();
    for (const key of TODO_NUMBER_FIELDS) {
      const field = todo[key];
      if (field !== undefined && field !== null && !Number.isFinite(field)) throw invalidTodo();
    }
    if (todo.tags !== undefined && (!Array.isArray(todo.tags) || todo.tags.length > 200 ||
      todo.tags.some((tag) => typeof tag !== 'string'))) {
      throw invalidTodo();
    }
    return todo;
  });
}

const TIME_OF_DAY = /^([01]\d|2[0-3]):[0-5]\d$/;

function invalidSchedule() {
  return Object.assign(new Error('课表数据无效'), { statusCode: 400 });
}

function integerInRange(value, minimum, maximum) {
  return Number.isInteger(value) && value >= minimum && value <= maximum;
}

function validateScheduleItem(item) {
  if (!item || typeof item !== 'object' || Array.isArray(item)) throw invalidSchedule();
  if (typeof item.id !== 'string' || item.id.length === 0 || item.id.length > 512) throw invalidSchedule();
  if (typeof item.name !== 'string' || item.name.length > 1000) throw invalidSchedule();
  for (const key of ['teacher', 'location']) {
    if (item[key] !== undefined && (typeof item[key] !== 'string' || item[key].length > 500)) throw invalidSchedule();
  }
  if (!integerInRange(item.weekday, 1, 7) ||
    !integerInRange(item.startPeriod, 1, 30) || !integerInRange(item.endPeriod, 1, 30) ||
    item.startPeriod > item.endPeriod ||
    !integerInRange(item.startWeek, 1, 60) || !integerInRange(item.endWeek, 1, 60) ||
    item.startWeek > item.endWeek) {
    throw invalidSchedule();
  }
  if (typeof item.startTime !== 'string' || !TIME_OF_DAY.test(item.startTime) ||
    typeof item.endTime !== 'string' || !TIME_OF_DAY.test(item.endTime)) {
    throw invalidSchedule();
  }
  if (item.term !== undefined && item.term !== null && item.term !== 0 && !integerInRange(item.term, 1, 999999)) throw invalidSchedule();
  if (item.weekParity !== undefined && item.weekParity !== null &&
    ![0, 1, 2, 'Every', 'Odd', 'Even'].includes(item.weekParity)) {
    throw invalidSchedule();
  }
  return {
    ...item,
    teacher: item.teacher === undefined ? '' : item.teacher,
    location: item.location === undefined ? '' : item.location,
    term: item.term === undefined || item.term === null ? 0 : item.term,
    weekParity: item.weekParity === undefined || item.weekParity === null ? 0 : item.weekParity
  };
}

function validatePeriod(slot) {
  if (!slot || typeof slot !== 'object' || Array.isArray(slot)) throw invalidSchedule();
  if (!integerInRange(slot.period, 1, 30)) throw invalidSchedule();
  if (typeof slot.startTime !== 'string' || !TIME_OF_DAY.test(slot.startTime) ||
    typeof slot.endTime !== 'string' || !TIME_OF_DAY.test(slot.endTime)) {
    throw invalidSchedule();
  }
  return { period: slot.period, startTime: slot.startTime, endTime: slot.endTime };
}

function validateSchedule(value) {
  if (value === undefined || value === null) return { schemaVersion: 1, items: [], periods: [] };
  if (!value || typeof value !== 'object' || Array.isArray(value) ||
    !Array.isArray(value.items) || value.items.length > 500 ||
    !Array.isArray(value.periods) || value.periods.length > 30) {
    throw invalidSchedule();
  }
  return {
    schemaVersion: Number.isInteger(value.schemaVersion) ? value.schemaVersion : 1,
    items: value.items.map(validateScheduleItem),
    periods: value.periods.map(validatePeriod)
  };
}

function validateLocalState(value) {
  const result = { done: [], readAnnouncements: [], starred: [], inMyDay: [] };
  if (value === undefined) return result;
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw Object.assign(new Error('完成状态无效'), { statusCode: 400 });
  }
  for (const key of Object.keys(result)) {
    const ids = value[key];
    if (ids === undefined || ids === null) continue;
    if (!Array.isArray(ids) || ids.length > 10000 ||
      ids.some((id) => typeof id !== 'string' || id.length === 0 || id.length > 512)) {
      throw Object.assign(new Error('完成状态无效'), { statusCode: 400 });
    }
    result[key] = ids;
  }
  return result;
}

function validateTermStartDate(value) {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') return '';
  const text = value.trim();
  if (text.length === 0) return '';
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text);
  if (!match) throw Object.assign(new Error('学期开始日期无效'), { statusCode: 400 });
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    throw Object.assign(new Error('学期开始日期无效'), { statusCode: 400 });
  }
  return text;
}

function validateContractVersion(value) {
  if (value === undefined || value === null) return 1;
  const version = Number(value);
  if (!Number.isInteger(version) || version < 1 || version > 100) {
    throw Object.assign(new Error('contractVersion 无效'), { statusCode: 400 });
  }
  return version;
}

function validateRegistration(body) {
  if (!body || typeof body !== 'object' || typeof body.pushToken !== 'string' ||
    body.pushToken.length < 1 || body.pushToken.length > 16384) {
    throw Object.assign(new Error('pushToken 无效'), { statusCode: 400 });
  }
  if (!body.sessions || typeof body.sessions !== 'object' || Array.isArray(body.sessions)) {
    throw Object.assign(new Error('sessions 无效'), { statusCode: 400 });
  }
  const sessions = {};
  for (const source of ['ykt', 'chaoxing', 'pigai', 'jw', 'water']) {
    const value = body.sessions[source];
    if (value === undefined || value === null || value === '') continue;
    if (typeof value !== 'string' || value.length > 65536) {
      throw Object.assign(new Error(`${source} 会话无效`), { statusCode: 400 });
    }
    sessions[source] = value;
  }
  const term = Number(body.term);
  const universityId = Number(body.universityId);
  if (!Number.isInteger(term) || term < 200001 || term > 210003 ||
    !Number.isInteger(universityId) || universityId < 1) {
    throw Object.assign(new Error('学期或学校参数无效'), { statusCode: 400 });
  }
  const explicitContractVersion = validateContractVersion(body.contractVersion);
  const hasV2Payload = body.utility !== undefined || body.reminders !== undefined ||
    body.todos !== undefined || body.schedule !== undefined ||
    body.localState !== undefined || body.termStartDate !== undefined;
  const contractVersion = explicitContractVersion >= 2 || hasV2Payload ? 2 : 1;
  const result = {
    contractVersion,
    pushToken: body.pushToken,
    sessions,
    term,
    universityId,
    termStartDate: body.termStartDate === undefined ? undefined : validateTermStartDate(body.termStartDate),
    utility: validateUtility(body.utility),
    reminders: body.reminders === undefined ? undefined : validateReminders(body.reminders),
    todos: body.todos === undefined ? undefined : validateTodos(body.todos),
    schedule: body.schedule === undefined ? undefined : validateSchedule(body.schedule),
    localState: body.localState === undefined ? undefined : validateLocalState(body.localState)
  };
  return result;
}

function resolveDeviceKey(deviceKeys, id, fallbackKey) {
  if (deviceKeys instanceof Map) {
    const key = deviceKeys.get(id);
    if (typeof key === 'string' && key.length > 0) return key;
  } else if (deviceKeys && typeof deviceKeys === 'object' && Object.prototype.hasOwnProperty.call(deviceKeys, id)) {
    const key = deviceKeys[id];
    if (typeof key === 'string' && key.length > 0) return key;
  }
  return fallbackKey;
}

function createApp({ store, poller, apiKey, deviceKeys = null }) {
  return http.createServer(async (request, response) => {
    try {
      const url = new URL(request.url, 'http://localhost');
      if (request.method === 'GET' && url.pathname === '/healthz') {
        json(response, 200, { ok: true });
        return;
      }
      const match = url.pathname.match(/^\/v1\/devices\/([A-Za-z0-9_-]{1,128})(\/poll)?$/);
      if (!match) {
        json(response, 404, { error: '接口不存在' });
        return;
      }
      const id = match[1];
      if (!authorized(request, resolveDeviceKey(deviceKeys, id, apiKey))) {
        json(response, 401, { error: 'API 密钥无效' });
        return;
      }
      if (request.method === 'PUT' && !match[2]) {
        const registration = validateRegistration(await readJson(request));
        await store.upsertDevice(id, registration);
        json(response, 200, { ok: true });
        return;
      }
      if (request.method === 'GET' && !match[2]) {
        const status = store.status(id);
        if (!status) {
          json(response, 404, { error: '设备不存在' });
          return;
        }
        json(response, 200, status);
        return;
      }
      if (request.method === 'DELETE' && !match[2]) {
        await store.removeDevice(id);
        json(response, 200, { ok: true });
        return;
      }
      if (request.method === 'POST' && match[2]) {
        json(response, 200, await poller.pollDevice(id));
        return;
      }
      json(response, 405, { error: '请求方法不允许' });
    } catch (error) {
      json(response, error.statusCode || 500, { error: error.statusCode ? error.message : '服务端处理失败' });
      if (!error.statusCode) console.error(`[http] ${error.message}`);
    }
  });
}

module.exports = { createApp, authorized, readJson, validateRegistration };
