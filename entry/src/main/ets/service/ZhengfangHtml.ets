export class ListViewBlock {
  weekday: number = 1;
  periodText: string = '';
  name: string = '';
  weekText: string = '';
  teacherText: string = '';
  locationText: string = '';
}

const NAMED_ENTITIES: string[][] = [
  ['amp', '&'], ['lt', '<'], ['gt', '>'], ['quot', '"'], ['apos', "'"], ['nbsp', ' '],
  ['ensp', ' '], ['emsp', ' '], ['middot', '·'], ['hellip', '…'], ['mdash', '—']
];

function namedEntity(body: string): string | null {
  const lower = body.toLowerCase();
  for (const pair of NAMED_ENTITIES) {
    if (pair[0] === lower) {
      return pair[1];
    }
  }
  return null;
}

function isValidCodePoint(code: number): boolean {
  return code >= 0 && code <= 0x10FFFF && !(code >= 0xD800 && code <= 0xDFFF);
}

export function decodeEntities(text: string): string {
  if (text.length === 0) {
    return '';
  }
  return text.replace(/&(#x?[0-9a-fA-F]+|[a-zA-Z]+);/g, (whole: string, body: string): string => {
    if (body.charAt(0) === '#') {
      const isHex = body.length > 1 && (body.charAt(1) === 'x' || body.charAt(1) === 'X');
      const code = isHex ? parseInt(body.substring(2), 16) : parseInt(body.substring(1), 10);
      return Number.isNaN(code) || !isValidCodePoint(code) ? whole : String.fromCodePoint(code);
    }
    const named = namedEntity(body);
    return named === null ? whole : named;
  });
}

export function stripTags(html: string): string {
  if (html.length === 0) {
    return '';
  }
  let text = html.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ' ');
  text = text.replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, ' ');
  text = text.replace(/<br\s*\/?>/gi, '\n');
  text = text.replace(/<(?:p|div|li|tr)\b[^>]*>/gi, '\n');
  text = text.replace(/<\/(?:p|div|li|h[1-6]|tr)>/gi, '\n');
  text = text.replace(/<[^>]*>/g, ' ');
  text = decodeEntities(text);
  const lines: string[] = [];
  for (const raw of text.split('\n')) {
    const line = raw.replace(/[\t\f\v\u00a0\u3000]+/g, ' ').replace(/ {2,}/g, ' ').trim();
    if (line.length > 0) {
      lines.push(line);
    }
  }
  return lines.join('\n');
}

function pickListField(blockHtml: string, label: string): string {
  const match = new RegExp(label + '\\s*[：:]\\s*([^<]+)').exec(blockHtml);
  if (match === null) {
    return '';
  }
  return decodeEntities(match[1]).replace(/[\t\r\n\f\v\u00a0\u3000]+/g, ' ').replace(/ {2,}/g, ' ').trim();
}

export function extractListViewBlocks(html: string): ListViewBlock[] {
  const result: ListViewBlock[] = [];
  if (html.length === 0) {
    return result;
  }
  const tbodyRe = /<tbody\b[^>]*id\s*=\s*["']xq_([1-7])["'][^>]*>([\s\S]*?)<\/tbody>/gi;
  let tbody: RegExpExecArray | null = tbodyRe.exec(html);
  while (tbody !== null) {
    const weekday = Number(tbody[1]);
    const body = tbody[2];
    let lastPeriod = '';
    const trRe = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
    let row: RegExpExecArray | null = trRe.exec(body);
    while (row !== null) {
      const rowHtml = row[1];
      let periodText = '';
      const byId = /id\s*=\s*["']jc_\d+-(\d+(?:-\d+)?)["']/.exec(rowHtml);
      if (byId !== null) {
        periodText = byId[1].trim();
      } else {
        const byFestival = /class\s*=\s*["']festival["'][^>]*>([^<]+)</.exec(rowHtml);
        if (byFestival !== null) {
          periodText = byFestival[1].trim();
        }
      }
      if (periodText.length > 0) {
        lastPeriod = periodText;
      }
      if (lastPeriod.length > 0) {
        const conRe = /<div\b[^>]*class\s*=\s*["'][^"']*timetable_con[^"']*["'][^>]*>([\s\S]*?)<\/div>/gi;
        let cell: RegExpExecArray | null = conRe.exec(rowHtml);
        while (cell !== null) {
          const cellHtml = cell[1];
          const weekText = pickListField(cellHtml, '周数');
          if (weekText.length > 0) {
            const titleMatch = /<(span|u)\b[^>]*\bclass\s*=\s*["'][^"']*\btitle1?\b[^"']*["'][^>]*>([\s\S]*?)<\/\1>/i.exec(cellHtml);
            const block = new ListViewBlock();
            block.weekday = weekday;
            block.periodText = lastPeriod;
            block.name = titleMatch !== null ? stripTags(titleMatch[2]).trim() : '';
            block.weekText = weekText;
            block.teacherText = pickListField(cellHtml, '教师');
            block.locationText = pickListField(cellHtml, '上课地点');
            result.push(block);
          }
          cell = conRe.exec(rowHtml);
        }
      }
      row = trRe.exec(body);
    }
    tbody = tbodyRe.exec(html);
  }
  return result;
}

export function extractTableRows(html: string): string[][][] {
  const tables: string[][][] = [];
  if (html.length === 0) {
    return tables;
  }
  const tableRe = /<table\b[^>]*>([\s\S]*?)<\/table>/gi;
  let table: RegExpExecArray | null = tableRe.exec(html);
  while (table !== null) {
    const rows: string[][] = [];
    const carry: number[] = [];
    const trRe = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
    let tr: RegExpExecArray | null = trRe.exec(table[1]);
    while (tr !== null) {
      const cells: string[] = [];
      let col = 0;
      while (col < carry.length && carry[col] > 0) {
        cells.push('');
        carry[col] = carry[col] - 1;
        col++;
      }
      const cellRe = /<t[dh]\b([^>]*)>([\s\S]*?)<\/t[dh]>/gi;
      let cell: RegExpExecArray | null = cellRe.exec(tr[1]);
      while (cell !== null) {
        while (col < carry.length && carry[col] > 0) {
          cells.push('');
          carry[col] = carry[col] - 1;
          col++;
        }
        const attrs = cell[1];
        const text = stripTags(cell[2]);
        let rowSpan = 1;
        let colSpan = 1;
        const rs = /rowspan\s*=\s*["']?(\d+)/i.exec(attrs);
        if (rs !== null && Number(rs[1]) > 1) {
          rowSpan = Number(rs[1]);
        }
        const cs = /colspan\s*=\s*["']?(\d+)/i.exec(attrs);
        if (cs !== null && Number(cs[1]) > 1) {
          colSpan = Number(cs[1]);
        }
        while (carry.length < col + colSpan) {
          carry.push(0);
        }
        for (let k = 0; k < colSpan; k++) {
          cells.push(k === 0 ? text : '');
          carry[col] = rowSpan - 1;
          col++;
        }
        cell = cellRe.exec(tr[1]);
      }
      if (cells.length > 0) {
        rows.push(cells);
      }
      tr = trRe.exec(table[1]);
    }
    if (rows.length > 0) {
      tables.push(rows);
    }
    table = tableRe.exec(html);
  }
  return tables;
}
