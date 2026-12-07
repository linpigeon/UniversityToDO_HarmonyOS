import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';

function decodeEntityName(entity: string): string | null {
  if (entity === 'amp') return '&';
  if (entity === 'lt') return '<';
  if (entity === 'gt') return '>';
  if (entity === 'quot') return '"';
  if (entity === 'apos') return "'";
  if (entity === 'nbsp') return ' ';
  if (entity.startsWith('#x')) return String.fromCharCode(parseInt(entity.substring(2), 16));
  if (entity.startsWith('#')) return String.fromCharCode(Number(entity.substring(1)));
  return null;
}

export function decodeHtml(value: string): string {
  const decoded = value.replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos|nbsp);/g,
    (whole: string, entity: string): string => decodeEntityName(entity) ?? whole);
  return decoded.replace(/&(amp|lt|gt|quot|apos|nbsp)$/,
    (whole: string, entity: string): string => decodeEntityName(entity) ?? whole);
}

export function cleanHtml(value: string): string {
  return decodeHtml(value.replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim();
}

function queryParameter(url: string, name: string): string {
  const match = url.match(new RegExp(`[?&]${name}=([^&]*)`));
  return match ? decodeURIComponent(match[1]) : '';
}

function segment(text: string, startMarker: string, endMarkers: string[]): string {
  const start = text.indexOf(startMarker);
  if (start < 0) {
    return '';
  }
  const from = start + startMarker.length;
  let end = text.length;
  for (const marker of endMarkers) {
    const candidate = text.indexOf(marker, from);
    if (candidate >= 0 && candidate < end) {
      end = candidate;
    }
  }
  return cleanHtml(text.substring(from, end).replace(/^[：:]/, '').replace(/[;；]\s*$/, ''));
}

function relativeMilliseconds(value: string): number | null {
  const days = value.match(/(\d+)天/);
  const hours = value.match(/(\d+)小时/);
  const minutes = value.match(/(\d+)分钟/);
  const total = (days ? Number(days[1]) : 0) * 86400000 +
    (hours ? Number(hours[1]) : 0) * 3600000 + (minutes ? Number(minutes[1]) : 0) * 60000;
  return total > 0 ? total : null;
}

function chaoxingStatus(value: string): TodoStatus {
  if (value === '未提交' || value === '未交') return TodoStatus.NotStarted;
  if (value === '待批阅') return TodoStatus.InProgress;
  if (value === '已批阅' || value === '已完成' || value === '已结束') return TodoStatus.Completed;
  return TodoStatus.Unknown;
}

export function parseChaoxingTasks(html: string, isExam: boolean, anchor: number): TodoItem[] {
  if (html.indexOf('<title>登录</title>') >= 0 || html.indexOf('passport2.chaoxing.com/login') >= 0) {
    throw new Error('学习通登录态已失效，请重新登录');
  }
  const result: TodoItem[] = [];
  let recognizedRows = 0;
  const rows = /<li[^>]*data="([^"]+)"[^>]*>([\s\S]*?)<\/li>/g;
  let row = rows.exec(html);
  while (row !== null) {
    const url = decodeHtml(row[1]);
    const labelMatch = row[2].match(/aria-label=["']([\s\S]*?)["']/);
    if (labelMatch && ((isExam && url.indexOf('/task-exam?') >= 0) ||
      (!isExam && url.indexOf('/mtaskmsgspecial') >= 0))) {
      recognizedRows++;
      const label = decodeHtml(labelMatch[1]);
      const title = isExam
        ? segment(label, '考试名称', ['考试状态', '剩余时间'])
        : segment(label, '作业名称', ['作业状态', '所属课程', '剩余时间']);
      const status = isExam
        ? segment(label, '考试状态', ['剩余时间'])
        : segment(label, '作业状态', ['所属课程', '剩余时间']);
      const course = isExam ? title : segment(label, '所属课程', ['剩余时间']).replace(/^[《]/, '').replace(/[》]$/, '');
      const remainingText = segment(label, '剩余时间', []);
      const taskId = queryParameter(url, 'taskrefId');
      if (title.length > 0 && taskId.length > 0) {
        const item = new TodoItem();
        item.id = `hw-cx-${isExam ? 'exam' : 'work'}-${taskId}`;
        item.kind = TodoKind.Homework;
        item.title = title;
        item.courseName = course;
        item.subject = course;
        item.classroomId = Number(queryParameter(url, 'courseId')) || 0;
        item.deadlineAnchor = anchor;
        item.remainingAtSync = relativeMilliseconds(remainingText);
        item.status = chaoxingStatus(status);
        item.sourceUrl = url.startsWith('http') ? url : `https://mooc1-api.chaoxing.com${url}`;
        result.push(item);
      }
    }
    row = rows.exec(html);
  }
  const emptyPage = /(暂无|没有|全部完成)[^。！？]{0,30}(作业|考试|任务|数据|事项)|全部(作业|考试|任务)已完成/.test(cleanHtml(html));
  if (recognizedRows !== result.length || (recognizedRows === 0 && !emptyPage)) {
    throw new Error(`${isExam ? '考试' : '作业'}页面格式无法识别`);
  }
  return result;
}

function parseBeijingDate(value: string): number | null {
  const match = value.match(/(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})/);
  if (!match) {
    return null;
  }
  return Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]), Number(match[4]) - 8, Number(match[5]));
}

export function parsePigaiTasks(html: string): TodoItem[] {
  if (html.indexOf('请先登录') >= 0) {
    throw new Error('批改网登录态已失效，请重新登录');
  }
  const result: TodoItem[] = [];
  let recognizedRows = 0;
  const rows = /<ul[^>]*class=["']reItemS["'][^>]*>([\s\S]*?)<\/ul>/g;
  let row = rows.exec(html);
  while (row !== null) {
    recognizedRows++;
    const block = row[1];
    const ridMatch = block.match(/[?&]c=v2&a=write&rid=(\d+)/);
    const titleMatch = block.match(/<a[^>]*href=["'][^"']*rid=\d+[^"']*["'][^>]*>([\s\S]*?)<\/a>/);
    if (ridMatch && titleMatch) {
      const columns: string[] = [];
      const columnPattern = /<li[^>]*>([\s\S]*?)<\/li>/g;
      let column = columnPattern.exec(block);
      while (column !== null) {
        columns.push(cleanHtml(column[1]));
        column = columnPattern.exec(block);
      }
      const rid = ridMatch[1];
      const item = new TodoItem();
      item.id = `hw-pg-${rid}`;
      item.kind = TodoKind.Homework;
      item.title = cleanHtml(titleMatch[1]);
      item.courseName = columns.length > 3 && columns[3].length > 0 ? columns[3] : '批改网';
      item.subject = columns.length > 4 && columns[4].length > 0
        ? columns[4].replace(/[,，]$/, '') : '批改网';
      item.classroomId = Number(rid);
      item.dueAt = columns.length > 5 ? parseBeijingDate(columns[5]) : null;
      item.status = TodoStatus.NotStarted;
      item.sourceUrl = `https://www.pigai.org/index.php?c=v2&a=write&rid=${rid}`;
      if (item.title.length > 0) {
        result.push(item);
      }
    }
    row = rows.exec(html);
  }
  const text = cleanHtml(html);
  const emptyPage = /(暂无|没有|全部完成|已完成全部)/.test(text) && /(作文|作业|写作|任务)/.test(text);
  if (recognizedRows !== result.length || (recognizedRows === 0 && !emptyPage)) {
    throw new Error('批改网页面格式无法识别');
  }
  return result;
}

function knowledgeJobCount(block: string): number {
  const inputs = block.match(/<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
  let count = 0;
  for (const input of inputs) {
    const value = input.match(/\bvalue=["'](\d+)["']/);
    if (value) {
      count += Number(value[1]);
    }
  }
  return count;
}

export function parsePendingTaskPointCount(html: string): number {
  if (html.indexOf('passport2.chaoxing.com') >= 0 || html.indexOf('用户登录') >= 0 ||
    html.indexOf('安全验证') >= 0) {
    throw new Error('登录态已失效，请重新登录');
  }
  if (html.indexOf('待完成任务点') < 0) {
    return 0;
  }
  let total = 0;
  const units = html.split(/<div[^>]*class=["'][^"']*units[^"']*["'][^>]*>/).slice(1);
  for (const unit of units) {
    const levelThree = unit.match(/<div[^>]*class=["'][^"']*levelthree[\s\S]{0,1800}?<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
    let count = 0;
    for (const block of levelThree) {
      count += knowledgeJobCount(block);
    }
    if (count === 0) {
      const levelTwo = unit.match(/<div[^>]*class=["'][^"']*leveltwo[\s\S]{0,1800}?<input\b[^>]*class=["'][^"']*knowledgeJobCount[^"']*["'][^>]*>/g) ?? [];
      for (const block of levelTwo) {
        count += knowledgeJobCount(block);
      }
    }
    total += count;
  }
  return total;
}
