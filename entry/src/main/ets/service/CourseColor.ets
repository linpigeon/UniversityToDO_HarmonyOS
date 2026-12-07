export class CoursePalette {
  readonly fill: string;
  readonly accent: string;
  readonly text: string;

  constructor(fill: string, accent: string, text: string) {
    this.fill = fill;
    this.accent = accent;
    this.text = text;
  }
}

const LIGHT_PALETTES: CoursePalette[] = [
  new CoursePalette('#E3F0FC', '#4F94D4', '#14456F'),
  new CoursePalette('#E6F6EC', '#57B57C', '#14522F'),
  new CoursePalette('#FDEDE4', '#DF8D58', '#7A3410'),
  new CoursePalette('#F3E9FB', '#9C6FD4', '#4A2373'),
  new CoursePalette('#FDE9EF', '#D96C91', '#7A1636'),
  new CoursePalette('#E4F5F6', '#54ACB1', '#0F4A4E'),
  new CoursePalette('#FBF3DC', '#C7A548', '#5F4A0B'),
  new CoursePalette('#ECEEF2', '#8492A6', '#2C3542')
];

const DARK_PALETTES: CoursePalette[] = [
  new CoursePalette('#1B3A5C', '#4C8DFF', '#D6E6FF'),
  new CoursePalette('#1B4530', '#4FBF85', '#D3F3E1'),
  new CoursePalette('#4A2E17', '#E0954F', '#FBE4CE'),
  new CoursePalette('#38235C', '#A57BE8', '#E8DBFB'),
  new CoursePalette('#4E1D31', '#E07A9E', '#FBD9E4'),
  new CoursePalette('#123F45', '#4FB3BC', '#D2F1F3'),
  new CoursePalette('#43390F', '#D4B44A', '#F7ECC7'),
  new CoursePalette('#2E3540', '#93A2B8', '#DFE5ED')
];

export function courseColorIndex(courseName: string): number {
  const trimmed = courseName.trim();
  if (trimmed.length === 0) {
    return 0;
  }
  let hash = 0x811c9dc5;
  for (let i = 0; i < trimmed.length; i++) {
    hash ^= trimmed.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash % LIGHT_PALETTES.length;
}

export function coursePaletteFor(courseName: string, dark: boolean): CoursePalette {
  const index = courseColorIndex(courseName);
  return dark ? DARK_PALETTES[index] : LIGHT_PALETTES[index];
}
