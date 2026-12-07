export function academicYearOptions(): SelectOption[] {
  const options: SelectOption[] = [];
  for (let year = 2100; year >= 2000; year--) options.push({ value: `${year}–${year + 1}` });
  return options;
}

export function termDateText(year: number, month: number, day: number): string {
  const date = new Date(year, month, day);
  if (date.getFullYear() !== year || date.getMonth() !== month || date.getDate() !== day) return '';
  return `${year}-${`${month + 1}`.padStart(2, '0')}-${`${day}`.padStart(2, '0')}`;
}

export function parseTermDate(value: string): Date | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!match) return null;
  const year = Number(match[1]), month = Number(match[2]) - 1, day = Number(match[3]);
  return termDateText(year, month, day) === value ? new Date(year, month, day) : null;
}
