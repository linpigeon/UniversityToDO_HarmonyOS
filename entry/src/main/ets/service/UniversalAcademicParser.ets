import { AcademicStats, ExamInfo, GradeInfo } from '../model/Academic';
import { mergeHeaderKeywords } from './AcademicRulesService';

type JsonScalar = string | number | boolean | null | undefined;
type JsonRow = Record<string, Object>;

export class UniversalExamParseResult {
  items: ExamInfo[] = [];
  sourceLabel: string = '';
  diagnosticMessage: string = '';
}

export class UniversalGradeParseResult {
  items: GradeInfo[] = [];
  stats: AcademicStats = new AcademicStats();
  sourceLabel: string = '';
  diagnosticMessage: string = '';
}

const CONTEXT_ROUTE_MARKERS: string[] = [
  '/xtgl/',
  '/kwgl/',
  '/cjcx/',
  '/kbcx/',
  '/jxzxjhgl/',
  '/xsxxxggl/',
  '/xkgl/',
  '/bysj/'
];

export function extractZhengfangContextPrefix(url: string): string {
  const trimmed = url.trim();
  const schemeMatch = /^https?:\/\/[^/?#]+([^?#]*)/i.exec(trimmed);
  if (schemeMatch === null) {
    return '';
  }
  const path = schemeMatch[1] ?? '';
  if (path.length === 0 || path === '/') {
    return '';
  }
  const lower = path.toLowerCase();
  for (let i = 0; i < CONTEXT_ROUTE_MARKERS.length; i++) {
    const marker = CONTEXT_ROUTE_MARKERS[i];
    const idx = lower.indexOf(marker);
    if (idx > 0) {
      return path.substring(0, idx).replace(/\/+$/, '');
    }
    if (idx === 0) {
      return '';
    }
  }
  const bareMatch = /^(\/jw[^/]*)\/?$/i.exec(path);
  if (bareMatch !== null) {
    return bareMatch[1].replace(/\/+$/, '');
  }
  return '';
}

export function isLikelyZhengfangUrl(url: string): boolean {
  const lower = url.trim().toLowerCase();
  if (lower.length === 0) {
    return false;
  }
  const indicators = [
    '/jwglxt',
    '/xtgl/',
    'login_slogin',
    '/kwgl/',
    '/cjcx/',
    '/kbcx/',
    'kscx_cxxsksxxindex',
    'cjcx_cxdg',
    'gnmkdm=',
    'xskbcx'
  ];
  for (let i = 0; i < indicators.length; i++) {
    if (lower.includes(indicators[i])) {
      return true;
    }
  }
  return false;
}

function readRowText(row: JsonRow, keys: string[]): string {
  for (let i = 0; i < keys.length; i++) {
    const val = row[keys[i]] as JsonScalar | Object;
    if (val === undefined || val === null) {
      continue;
    }
    if (typeof val === 'string') {
      const s = val.trim();
      if (s.length > 0) {
        return s;
      }
    } else if (typeof val === 'number' || typeof val === 'boolean') {
      return `${val}`;
    }
  }
  return '';
}

function readRowNumber(row: JsonRow, keys: string[]): number | null {
  const raw = readRowText(row, keys);
  if (raw.length === 0) {
    return null;
  }
  const num = Number(raw);
  return Number.isFinite(num) ? num : null;
}

function parseTermCode(raw: string, fallbackYear: number, fallbackSemester: number): number[] {
  const trimmed = raw.trim();
  const match = /(\d{4})\s*[-–~]\s*\d{4}[^\d]*(\d)/.exec(trimmed);
  if (match !== null) {
    const y = Number(match[1]);
    const s = Number(match[2]);
    if (Number.isFinite(y) && Number.isFinite(s)) {
      return [y, s];
    }
  }
  const yearOnly = /^(\d{4})/.exec(trimmed);
  if (yearOnly !== null) {
    const y = Number(yearOnly[1]);
    const semMatch = /第\s*(\d)\s*学期/.exec(trimmed);
    const s = semMatch !== null ? Number(semMatch[1]) : fallbackSemester;
    return [y, Number.isFinite(s) && s > 0 ? s : fallbackSemester];
  }
  return [fallbackYear, fallbackSemester];
}

export function tryParseFlexibleExamTime(raw: string): number[] {
  const text = raw
    .replace(/\u00a0/g, ' ')
    .replace(/年/g, '-')
    .replace(/月/g, '-')
    .replace(/日/g, ' ')
    .replace(/[（]/g, '(')
    .replace(/[）]/g, ')')
    .replace(/[～~至]/g, '-')
    .trim();
  if (text.length === 0) {
    return [0, 0];
  }

  const dateMatch = /(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})/.exec(text);
  if (dateMatch === null) {
    return [0, 0];
  }
  const y = Number(dateMatch[1]);
  const m = Number(dateMatch[2]);
  const d = Number(dateMatch[3]);
  if (!Number.isFinite(y) || !Number.isFinite(m) || !Number.isFinite(d) || m < 1 || m > 12 || d < 1 || d > 31) {
    return [0, 0];
  }

  const afterDate = text.substring(dateMatch.index + dateMatch[0].length);
  const rangeMatch = /(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})/.exec(afterDate);
  if (rangeMatch !== null) {
    const sh = Number(rangeMatch[1]);
    const sm = Number(rangeMatch[2]);
    const eh = Number(rangeMatch[3]);
    const em = Number(rangeMatch[4]);
    const start = new Date(y, m - 1, d, sh, sm, 0, 0).getTime();
    const end = new Date(y, m - 1, d, eh, em, 0, 0).getTime();
    if (start < end) {
      return [start, end];
    }
    if (Number.isFinite(start)) {
      return [start, start + 2 * 60 * 60 * 1000];
    }
  }

  const singleTime = /(\d{1,2}):(\d{2})/.exec(afterDate);
  if (singleTime !== null) {
    const sh = Number(singleTime[1]);
    const sm = Number(singleTime[2]);
    const start = new Date(y, m - 1, d, sh, sm, 0, 0).getTime();
    if (Number.isFinite(start)) {
      return [start, start + 2 * 60 * 60 * 1000];
    }
  }

  const fallbackStart = new Date(y, m - 1, d, 9, 0, 0, 0).getTime();
  return Number.isFinite(fallbackStart) ? [fallbackStart, fallbackStart + 2 * 60 * 60 * 1000] : [0, 0];
}

function unwrapJsonString(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed.startsWith('"')) {
    try {
      const unwrapped = JSON.parse(trimmed) as Object;
      if (typeof unwrapped === 'string') {
        return unwrapped.trim();
      }
    } catch (_) {
    }
  }
  return trimmed;
}

function collectCandidateRows(payload: string): JsonRow[] | null {
  const normalized = unwrapJsonString(payload);
  if (!normalized.startsWith('{') && !normalized.startsWith('[')) {
    return null;
  }
  try {
    const parsed = JSON.parse(normalized) as Object;
    if (Array.isArray(parsed)) {
      return parsed as JsonRow[];
    }
    if (parsed === null || typeof parsed !== 'object') {
      return null;
    }
    const root = parsed as Record<string, Object>;
    const directKeys = ['items', 'rows', 'ksapList', 'cjList', 'list', 'records', 'result'];
    for (let i = 0; i < directKeys.length; i++) {
      const val = root[directKeys[i]];
      if (Array.isArray(val)) {
        return val as JsonRow[];
      }
    }
    const dataObj = root['data'];
    if (Array.isArray(dataObj)) {
      return dataObj as JsonRow[];
    }
    if (dataObj !== undefined && dataObj !== null && typeof dataObj === 'object') {
      const dataRec = dataObj as Record<string, Object>;
      for (let i = 0; i < directKeys.length; i++) {
        const nested = dataRec[directKeys[i]];
        if (Array.isArray(nested)) {
          return nested as JsonRow[];
        }
      }
    }
    const datasObj = root['datas'];
    if (datasObj !== undefined && datasObj !== null && typeof datasObj === 'object') {
      const datasRec = datasObj as Record<string, Object>;
      const datasetKeys = Object.keys(datasRec);
      for (let i = 0; i < datasetKeys.length; i++) {
        const ds = datasRec[datasetKeys[i]];
        if (ds !== undefined && ds !== null && typeof ds === 'object') {
          const rows = (ds as Record<string, Object>)['rows'];
          if (Array.isArray(rows)) {
            return rows as JsonRow[];
          }
        }
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

function examRowToInfo(row: JsonRow, fallbackYear: number, fallbackSemester: number): ExamInfo | null {
  const courseName = readRowText(row, ['kcmc', 'courseName', 'KCMC', 'kcm', 'kmmc', 'course_name', 'name']);
  if (courseName.length === 0) {
    return null;
  }
  const exam = new ExamInfo();
  exam.courseName = courseName;
  exam.courseCode = readRowText(row, ['kch', 'courseCode', 'KCH', 'kcdm']);
  exam.examName = readRowText(row, ['ksmc', 'examName', 'KSMC', 'ksapmc', 'kspcmc']);
  exam.examMethod = readRowText(row, ['ksfs', 'examMethod', 'KSFS', 'ksxs', 'khfsmc']);
  exam.location = readRowText(row, ['cdmc', 'cdbh', 'location', 'JASMC', 'jsmc', 'kcdd', 'ksdd', 'room', 'dd']);
  exam.campus = readRowText(row, ['xqmc', 'campus', 'XQMC']);
  exam.seatNumber = readRowText(row, ['zwh', 'seatNumber', 'ZWH', 'ksswh', 'seat']);
  exam.teachingClass = readRowText(row, ['jxbmc', 'teachingClass']);
  exam.college = readRowText(row, ['kkxy', 'kkbmmc', 'college']);
  exam.retakeFlag = readRowText(row, ['cxbj', 'retakeFlag']);
  exam.remark = readRowText(row, ['bz', 'remark', 'note']);

  const termStr = readRowText(row, ['xnmc', 'xnxq', 'xqmc_id', 'term']);
  const parsedTerm = termStr.length > 0 ? parseTermCode(termStr, fallbackYear, fallbackSemester) : [fallbackYear, fallbackSemester];
  exam.academicYear = readRowNumber(row, ['xnm', 'xn', 'academicYear']) ?? parsedTerm[0];
  exam.semester = readRowNumber(row, ['xqmmc', 'xq', 'semester']) ?? parsedTerm[1];

  const dateText = readRowText(row, ['ksrq', 'examDate', 'KSRQ', 'rq']);
  const timeText = readRowText(row, ['kssj', 'examTime', 'KSSJ', 'kssjmc', 'time', 'sj']);
  const combinedTime = dateText.length > 0 && timeText.length > 0 && !timeText.includes(dateText)
    ? `${dateText} ${timeText}`
    : (timeText.length > 0 ? timeText : dateText);
  const times = tryParseFlexibleExamTime(combinedTime);
  exam.startAt = times[0];
  exam.endAt = times[1];
  return exam;
}

function gradeRowToInfo(row: JsonRow, fallbackYear: number, fallbackSemester: number): GradeInfo | null {
  const courseName = readRowText(row, ['kcmc', 'courseName', 'KCMC', 'kcm', 'kmmc', 'course_name']);
  if (courseName.length === 0) {
    return null;
  }
  const grade = new GradeInfo();
  grade.courseName = courseName;
  grade.courseCode = readRowText(row, ['kch', 'courseCode', 'KCH', 'kcdm']);
  grade.courseNature = readRowText(row, ['kcxzmc', 'courseNature', 'KCXZMC', 'kclxmc', 'kcsxmc']);
  grade.credits = readRowNumber(row, ['xf', 'credits', 'XF']) ?? 0;
  grade.gradeText = readRowText(row, ['cj', 'zcj', 'gradeText', 'CJ', 'kccj', 'score']);
  const percent = readRowNumber(row, ['bfzcj', 'percentScore', 'BFZCJ']) ??
    readRowNumber(row, ['cj', 'zcj', 'score', 'kccj']);
  grade.hasPercentScore = percent !== null;
  grade.percentScore = percent ?? 0;
  grade.gradePoint = readRowNumber(row, ['jd', 'gradePoint', 'JD', 'xfjd_val', 'gpa']) ?? 0;
  grade.creditPoint = readRowNumber(row, ['xfjd', 'creditPoint', 'XFJD']) ??
    Math.round(grade.credits * grade.gradePoint * 1000) / 1000;
  grade.assessment = readRowText(row, ['khfsmc', 'assessment', 'ksfsmc', 'KHFSMC']);
  grade.examNature = readRowText(row, ['ksxz', 'ksxzmc', 'examNature', 'KSXZMC', 'cjbz']);
  grade.teacher = readRowText(row, ['jsxm', 'teacher', 'JSXM']);
  grade.college = readRowText(row, ['kkbmmc', 'kkxy', 'college']);
  grade.collegeId = readRowText(row, ['jg_id']);
  grade.majorId = readRowText(row, ['zyh_id']);
  grade.admissionYear = readRowText(row, ['njdm_id']);
  const voidFlag = readRowText(row, ['cjsfzf', 'isVoid']);
  grade.isVoid = voidFlag === '是' || voidFlag.toLowerCase() === 'true' || voidFlag === '1';

  const termStr = readRowText(row, ['xnxq', 'xnmc', 'xqm_mc', 'term']);
  const parsedTerm = termStr.length > 0 ? parseTermCode(termStr, fallbackYear, fallbackSemester) : [fallbackYear, fallbackSemester];
  grade.academicYear = readRowNumber(row, ['xnm', 'xn', 'academicYear']) ?? parsedTerm[0];
  grade.semester = readRowNumber(row, ['xqmmc', 'xq', 'semester']) ?? parsedTerm[1];
  return grade;
}

function decodeHtmlEntities(input: string): string {
  return input
    .replace(/&nbsp;/gi, ' ')
    .replace(/&amp;/gi, '&')
    .replace(/&lt;/gi, '<')
    .replace(/&gt;/gi, '>')
    .replace(/&quot;/gi, '"')
    .replace(/&#39;/gi, '\'')
    .replace(/<[^>]+>/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function splitHtmlFrames(html: string): string[] {
  return html
    .split(/<!--__UTODO_FRAME__-->|<!--\s*FRAME\s*:[^>]*-->/i)
    .map((part: string): string => part.trim())
    .filter((part: string): boolean => part.length > 0);
}

function extractTablesFromHtml(html: string): string[][][] {
  const cleaned = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, ' ');
  const tables: string[][][] = [];
  const tableRegex = /<table\b[^>]*>([\s\S]*?)<\/table>/gi;
  let tableMatch = tableRegex.exec(cleaned);
  while (tableMatch !== null) {
    const rows: string[][] = [];
    const trRegex = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
    let trMatch = trRegex.exec(tableMatch[1]);
    while (trMatch !== null) {
      const cells: string[] = [];
      const cellRegex = /<(?:th|td)\b[^>]*>([\s\S]*?)<\/(?:th|td)>/gi;
      let cellMatch = cellRegex.exec(trMatch[1]);
      while (cellMatch !== null) {
        cells.push(decodeHtmlEntities(cellMatch[1]));
        cellMatch = cellRegex.exec(trMatch[1]);
      }
      if (cells.length > 0) {
        rows.push(cells);
      }
      trMatch = trRegex.exec(tableMatch[1]);
    }
    if (rows.length >= 2) {
      tables.push(rows);
    }
    tableMatch = tableRegex.exec(cleaned);
  }
  return tables;
}

function matchHeaderIndex(headers: string[], keywords: string[]): number {
  const lowerHeaders = headers.map((h: string): string => h.replace(/\s+/g, '').toLowerCase());
  for (let k = 0; k < keywords.length; k++) {
    const kw = keywords[k].replace(/\s+/g, '').toLowerCase();
    for (let i = 0; i < lowerHeaders.length; i++) {
      if (lowerHeaders[i] === kw) {
        return i;
      }
    }
  }
  for (let k = 0; k < keywords.length; k++) {
    const kw = keywords[k].replace(/\s+/g, '').toLowerCase();
    for (let i = 0; i < lowerHeaders.length; i++) {
      if (lowerHeaders[i].includes(kw)) {
        return i;
      }
    }
  }
  return -1;
}

function findHeaderRowIndex(rows: string[][], courseKeywords: string[]): number {
  const limit = Math.min(rows.length, 4);
  for (let r = 0; r < limit; r++) {
    if (rows[r].length >= 2 && matchHeaderIndex(rows[r], courseKeywords) >= 0) {
      return r;
    }
  }
  return -1;
}

function cellAt(row: string[], idx: number): string {
  return idx >= 0 && idx < row.length ? row[idx].trim() : '';
}

function deduplicateExams(items: ExamInfo[]): ExamInfo[] {
  const result: ExamInfo[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < items.length; i++) {
    const e = items[i];
    const key = `${e.academicYear}|${e.semester}|${e.courseName}|${e.startAt}-${e.endAt}|${e.location}|${e.seatNumber}`;
    if (!seen.has(key)) {
      seen.add(key);
      result.push(e);
    }
  }
  return result;
}

function deduplicateGrades(items: GradeInfo[]): GradeInfo[] {
  const result: GradeInfo[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < items.length; i++) {
    const g = items[i];
    const key = `${g.academicYear}|${g.semester}|${g.courseCode}|${g.courseName}|${g.gradeText}|${g.credits}`;
    if (!seen.has(key)) {
      seen.add(key);
      result.push(g);
    }
  }
  return result;
}

export function computeAcademicStats(grades: GradeInfo[]): AcademicStats {
  const valid = grades.filter((item: GradeInfo): boolean => !item.isVoid);
  let earned = 0;
  let creditTotal = 0;
  let pointTotal = 0;
  let scoreTotal = 0;
  let scoreCount = 0;
  for (let i = 0; i < valid.length; i++) {
    const item = valid[i];
    if (item.gradePoint > 0 || (item.hasPercentScore && item.percentScore >= 60)) {
      earned += item.credits;
    }
    if (item.credits > 0) {
      creditTotal += item.credits;
    }
    pointTotal += item.creditPoint;
    if (item.hasPercentScore) {
      scoreTotal += item.percentScore;
      scoreCount++;
    }
  }
  const stats = new AcademicStats();
  stats.earnedCredits = Math.round(earned * 100) / 100;
  stats.weightedGradePoint = creditTotal > 0 ? Math.round((pointTotal / creditTotal) * 100) / 100 : 0;
  stats.averageScore = scoreCount > 0 ? Math.round((scoreTotal / scoreCount) * 100) / 100 : 0;
  return stats;
}

export function parseExamsAuto(
  pageUrl: string,
  payload: string,
  fallbackYear: number,
  fallbackSemester: number
): UniversalExamParseResult {
  const result = new UniversalExamParseResult();
  const rows = collectCandidateRows(payload);
  if (rows !== null) {
    const mapped: ExamInfo[] = [];
    for (let i = 0; i < rows.length; i++) {
      const exam = examRowToInfo(rows[i], fallbackYear, fallbackSemester);
      if (exam !== null) {
        mapped.push(exam);
      }
    }
    result.items = deduplicateExams(mapped);
    result.sourceLabel = isLikelyZhengfangUrl(pageUrl) ? '正方接口' : '教务JSON';
    result.diagnosticMessage = result.items.length > 0
      ? `识别到 ${result.items.length} 条考试安排`
      : '未在接口返回中识别到考试数据';
    return result;
  }

  const courseKeywords = mergeHeaderKeywords('exam', 'courseName', [
    '课程名称', '课程名', '课程', '科目名称', '科目', '考试课程'
  ]);
  const courseCodeKeywords = mergeHeaderKeywords('exam', 'courseCode', ['课程代码', '课程号', '课号']);
  const examTimeKeywords = mergeHeaderKeywords('exam', 'examTime', [
    '考试时间', '时间', '考核时间', '日期时间', '考试时段'
  ]);
  const examDateKeywords = mergeHeaderKeywords('exam', 'examDate', ['考试日期', '日期']);
  const locationKeywords = mergeHeaderKeywords('exam', 'location', [
    '考试地点', '考场', '地点', '教室', '场地', '试室'
  ]);
  const seatKeywords = mergeHeaderKeywords('exam', 'seatNumber', ['座号', '座位号', '考号', '座位']);
  const campusKeywords = mergeHeaderKeywords('exam', 'campus', ['校区']);
  const methodKeywords = mergeHeaderKeywords('exam', 'examMethod', ['考试方式', '考核方式', '考试形式']);
  const examNameKeywords = mergeHeaderKeywords('exam', 'examName', ['考试名称', '场次', '批次', '考试场次']);
  const remarkKeywords = mergeHeaderKeywords('exam', 'remark', ['备注', '说明']);

  const parsed: ExamInfo[] = [];
  const frames = splitHtmlFrames(payload);
  for (let f = 0; f < frames.length; f++) {
    const tables = extractTablesFromHtml(frames[f]);
    for (let t = 0; t < tables.length; t++) {
      const table = tables[t];
      const headerIdx = findHeaderRowIndex(table, courseKeywords);
      if (headerIdx < 0) {
        continue;
      }
      const headers = table[headerIdx];
      const iCourse = matchHeaderIndex(headers, courseKeywords);
      const iCode = matchHeaderIndex(headers, courseCodeKeywords);
      const iTime = matchHeaderIndex(headers, examTimeKeywords);
      const iDate = matchHeaderIndex(headers, examDateKeywords);
      const iLoc = matchHeaderIndex(headers, locationKeywords);
      const iSeat = matchHeaderIndex(headers, seatKeywords);
      const iCampus = matchHeaderIndex(headers, campusKeywords);
      const iMethod = matchHeaderIndex(headers, methodKeywords);
      const iName = matchHeaderIndex(headers, examNameKeywords);
      const iRemark = matchHeaderIndex(headers, remarkKeywords);

      if (iCourse < 0 || (iTime < 0 && iDate < 0 && iLoc < 0)) {
        continue;
      }

      for (let r = headerIdx + 1; r < table.length; r++) {
        const row = table[r];
        const courseName = cellAt(row, iCourse);
        if (courseName.length === 0 || courseKeywords.includes(courseName)) {
          continue;
        }
        const exam = new ExamInfo();
        exam.academicYear = fallbackYear;
        exam.semester = fallbackSemester;
        exam.courseName = courseName;
        exam.courseCode = cellAt(row, iCode);
        exam.location = cellAt(row, iLoc);
        exam.seatNumber = cellAt(row, iSeat);
        exam.campus = cellAt(row, iCampus);
        exam.examMethod = cellAt(row, iMethod);
        exam.examName = cellAt(row, iName);
        exam.remark = cellAt(row, iRemark);

        const dateStr = cellAt(row, iDate);
        const timeStr = cellAt(row, iTime);
        const combined = dateStr.length > 0 && timeStr.length > 0 && !timeStr.includes(dateStr)
          ? `${dateStr} ${timeStr}`
          : (timeStr.length > 0 ? timeStr : dateStr);
        const times = tryParseFlexibleExamTime(combined);
        exam.startAt = times[0];
        exam.endAt = times[1];
        parsed.push(exam);
      }
    }
  }

  result.items = deduplicateExams(parsed);
  result.sourceLabel = '通用表格解析';
  result.diagnosticMessage = result.items.length > 0
    ? `从教务表格识别到 ${result.items.length} 条考试`
    : '当前页面未找到考试表格，请先进入考试查询页面或使用一键申请反馈';
  return result;
}

export function parseGradesAuto(
  pageUrl: string,
  payload: string,
  fallbackYear: number,
  fallbackSemester: number
): UniversalGradeParseResult {
  const result = new UniversalGradeParseResult();
  const rows = collectCandidateRows(payload);
  if (rows !== null) {
    const mapped: GradeInfo[] = [];
    for (let i = 0; i < rows.length; i++) {
      const grade = gradeRowToInfo(rows[i], fallbackYear, fallbackSemester);
      if (grade !== null) {
        mapped.push(grade);
      }
    }
    result.items = deduplicateGrades(mapped);
    result.stats = computeAcademicStats(result.items);
    result.sourceLabel = isLikelyZhengfangUrl(pageUrl) ? '正方接口' : '教务JSON';
    result.diagnosticMessage = result.items.length > 0
      ? `识别到 ${result.items.length} 条成绩`
      : '未在接口返回中识别到成绩数据';
    return result;
  }

  const courseKeywords = mergeHeaderKeywords('grade', 'courseName', [
    '课程名称', '课程名', '课程', '科目名称', '科目'
  ]);
  const courseCodeKeywords = mergeHeaderKeywords('grade', 'courseCode', ['课程代码', '课程号', '课号']);
  const creditsKeywords = mergeHeaderKeywords('grade', 'credits', ['学分']);
  const gradeKeywords = mergeHeaderKeywords('grade', 'grade', [
    '成绩', '总评成绩', '最终成绩', '总成绩', '分数', '百分制成绩', '总评'
  ]);
  const gpaKeywords = mergeHeaderKeywords('grade', 'gradePoint', ['绩点', '平均绩点', '课程绩点', 'GPA']);
  const creditPointKeywords = mergeHeaderKeywords('grade', 'creditPoint', ['学分绩点']);
  const natureKeywords = mergeHeaderKeywords('grade', 'courseNature', ['课程性质', '课程类别', '类别', '修读性质']);
  const assessmentKeywords = mergeHeaderKeywords('grade', 'assessment', ['考核方式', '考试方式']);
  const examNatureKeywords = mergeHeaderKeywords('grade', 'examNature', ['考试性质', '成绩标志', '修读方式']);
  const teacherKeywords = mergeHeaderKeywords('grade', 'teacher', ['任课教师', '教师', '主讲教师']);
  const termKeywords = mergeHeaderKeywords('grade', 'term', ['学年学期', '开课学期']);
  const yearKeywords = mergeHeaderKeywords('grade', 'academicYear', ['学年']);
  const semesterKeywords = mergeHeaderKeywords('grade', 'semester', ['学期']);
  const voidKeywords = mergeHeaderKeywords('grade', 'isVoid', ['是否作废', '作废']);

  const parsed: GradeInfo[] = [];
  const frames = splitHtmlFrames(payload);
  for (let f = 0; f < frames.length; f++) {
    const tables = extractTablesFromHtml(frames[f]);
    for (let t = 0; t < tables.length; t++) {
      const table = tables[t];
      const headerIdx = findHeaderRowIndex(table, courseKeywords);
      if (headerIdx < 0) {
        continue;
      }
      const headers = table[headerIdx];
      const iCourse = matchHeaderIndex(headers, courseKeywords);
      const iCode = matchHeaderIndex(headers, courseCodeKeywords);
      const iCredits = matchHeaderIndex(headers, creditsKeywords);
      const iGrade = matchHeaderIndex(headers, gradeKeywords);
      const iGpa = matchHeaderIndex(headers, gpaKeywords);
      const iCreditPoint = matchHeaderIndex(headers, creditPointKeywords);
      const iNature = matchHeaderIndex(headers, natureKeywords);
      const iAssess = matchHeaderIndex(headers, assessmentKeywords);
      const iExamNature = matchHeaderIndex(headers, examNatureKeywords);
      const iTeacher = matchHeaderIndex(headers, teacherKeywords);
      const iTerm = matchHeaderIndex(headers, termKeywords);
      const iYear = matchHeaderIndex(headers, yearKeywords);
      const iSem = matchHeaderIndex(headers, semesterKeywords);
      const iVoid = matchHeaderIndex(headers, voidKeywords);

      if (iCourse < 0 || iGrade < 0) {
        continue;
      }

      for (let r = headerIdx + 1; r < table.length; r++) {
        const row = table[r];
        const courseName = cellAt(row, iCourse);
        if (courseName.length === 0 || courseKeywords.includes(courseName)) {
          continue;
        }
        const grade = new GradeInfo();
        grade.courseName = courseName;
        grade.courseCode = cellAt(row, iCode);
        const creditNum = Number(cellAt(row, iCredits));
        grade.credits = Number.isFinite(creditNum) ? creditNum : 0;
        grade.gradeText = cellAt(row, iGrade);
        const scoreNum = Number(grade.gradeText);
        if (grade.gradeText.length > 0 && Number.isFinite(scoreNum)) {
          grade.hasPercentScore = true;
          grade.percentScore = scoreNum;
        }
        const gpaNum = Number(cellAt(row, iGpa));
        grade.gradePoint = cellAt(row, iGpa).length > 0 && Number.isFinite(gpaNum) ? gpaNum : 0;
        const cpText = cellAt(row, iCreditPoint);
        const cpNum = Number(cpText);
        grade.creditPoint = cpText.length > 0 && Number.isFinite(cpNum)
          ? cpNum
          : Math.round(grade.credits * grade.gradePoint * 1000) / 1000;
        grade.courseNature = cellAt(row, iNature);
        grade.assessment = cellAt(row, iAssess);
        grade.examNature = cellAt(row, iExamNature);
        grade.teacher = cellAt(row, iTeacher);
        const voidVal = cellAt(row, iVoid);
        grade.isVoid = voidVal === '是' || voidVal.toLowerCase() === 'true' || voidVal === '1';

        const termCell = cellAt(row, iTerm);
        const yearCell = cellAt(row, iYear);
        const semCell = cellAt(row, iSem);
        if (termCell.length > 0) {
          const termPair = parseTermCode(termCell, fallbackYear, fallbackSemester);
          grade.academicYear = termPair[0];
          grade.semester = termPair[1];
        } else {
          const yNum = Number(yearCell.substring(0, 4));
          const sNum = Number(semCell);
          grade.academicYear = yearCell.length >= 4 && Number.isFinite(yNum) ? yNum : fallbackYear;
          grade.semester = semCell.length > 0 && Number.isFinite(sNum) && sNum > 0 ? sNum : fallbackSemester;
        }
        parsed.push(grade);
      }
    }
  }

  result.items = deduplicateGrades(parsed);
  result.stats = computeAcademicStats(result.items);
  result.sourceLabel = '通用表格解析';
  result.diagnosticMessage = result.items.length > 0
    ? `从教务表格识别到 ${result.items.length} 条成绩`
    : '当前页面未找到成绩表格，请先进入成绩查询页面或使用一键申请反馈';
  return result;
}
