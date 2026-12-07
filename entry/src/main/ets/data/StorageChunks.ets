export function splitText(value: string): string[] {
  const limit = 131072;
  const result: string[] = [];
  for (let start = 0; start < value.length;) {
    let end = Math.min(start + limit, value.length);
    if (end < value.length) {
      const last = value.charCodeAt(end - 1);
      if (last >= 0xD800 && last <= 0xDBFF) end--;
    }
    result.push(value.substring(start, end));
    start = end;
  }
  if (result.length === 0) result.push('');
  return result;
}
