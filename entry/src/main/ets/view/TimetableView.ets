import { curves } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import { CoursePalette, coursePaletteFor } from '../service/CourseColor';
import { computeWeekNumber, dateKey } from '../common/DateUtils';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  borderHairline,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  navBg,
  navBlur,
  sheetBg,
  sheetBlur,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

const TIME_COL_WIDTH: number = 34;
const MIN_ROW_HEIGHT: number = 66;
const WEEKDAY_LABELS: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const QUICK_WEEKS: number[] = [
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
  11, 12, 13, 14, 15, 16, 17, 18, 19, 20
];

class CellPos {
  day: number = 0;
  row: number = 0;
  period: string = '';
  key: string = '';
}

class BlockPos {
  item: ScheduleItem = new ScheduleItem();
  day: number = 1;
  rowStart: number = 0;
  rowEnd: number = 0;
  slot: number = 0;
  slots: number = 1;
  isCurrent: boolean = true;
  key: string = '';
}

@Component
export struct TimetableView {
  @ObjectLink store: AppStore;
  @Prop showBack: boolean = false;
  @Prop bottomPadding: number = 0;
  onBack: () => void = () => {};
  onEdit: (item: ScheduleItem | null, weekday: number, period: number) => void = () => {};
  onImport: () => void = () => {};
  onImportText: () => void = () => {};
  onPeriods: () => void = () => {};

  @State private gridWidth: number = 0;
  @State private viewportHeight: number = 0;
  @State private showNonCurrentWeek: boolean = false;
  @State private weekPickerOpen: boolean = false;
  @State private importMenuOpen: boolean = false;
  @State private detailCourse: ScheduleItem | null = null;
  @State private courseSheetOpen: boolean = false;
  @State private nowTick: number = Date.now();

  private suppressGridClick: boolean = false;
  private suppressTimer: number = -1;
  private clockTimer: number = -1;
  private cachedCellsKey: string = '';
  private cachedCells: CellPos[] = [];
  private cachedBlocksKey: string = '';
  private cachedBlocks: BlockPos[] = [];

  aboutToAppear(): void {
    this.nowTick = Date.now();
    this.clockTimer = setInterval(() => {
      this.nowTick = Date.now();
    }, 60000);
  }

  aboutToDisappear(): void {
    if (this.suppressTimer >= 0) {
      clearTimeout(this.suppressTimer);
      this.suppressTimer = -1;
    }
    if (this.clockTimer >= 0) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  private releaseGridClickSuppression(): void {
    if (this.suppressTimer >= 0) {
      clearTimeout(this.suppressTimer);
    }
    this.suppressTimer = setTimeout(() => {
      this.suppressGridClick = false;
      this.suppressTimer = -1;
    }, 60);
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private activePeriods(): PeriodSlot[] {
    return this.store.schedule.periods.filter((slot: PeriodSlot) => !Timetable.isPeriodDisabled(slot));
  }

  private timeColPx(): number {
    return TIME_COL_WIDTH;
  }

  private colPx(): number {
    const width = this.gridWidth - TIME_COL_WIDTH;
    return width > 0 ? width / 7 : 0;
  }

  private rowPx(): number {
    const count = Math.max(1, this.activePeriods().length);
    const fitted = this.viewportHeight > 0 ? this.viewportHeight / count : MIN_ROW_HEIGHT;
    return Math.max(MIN_ROW_HEIGHT, fitted);
  }

  private totalGridHeight(): number {
    return this.rowPx() * Math.max(1, this.activePeriods().length);
  }

  private isInDisplayWeek(item: ScheduleItem): boolean {
    return this.store.currentWeek >= item.startWeek &&
      this.store.currentWeek <= item.endWeek &&
      Timetable.parityMatches(this.store.currentWeek, item.weekParity);
  }

  private dayCourses(day: number): ScheduleItem[] {
    if (!this.showNonCurrentWeek) {
      return this.store.weekClasses(day);
    }
    const term = this.store.settings.term;
    return this.store.schedule.items
      .filter((item: ScheduleItem) => (item.term === 0 || item.term === term) && item.weekday === day)
      .sort((left: ScheduleItem, right: ScheduleItem) => {
        const leftCur = this.isInDisplayWeek(left) ? 0 : 1;
        const rightCur = this.isInDisplayWeek(right) ? 0 : 1;
        if (leftCur !== rightCur) {
          return leftCur - rightCur;
        }
        return left.startPeriod - right.startPeriod;
      });
  }

  private endRowIndex(active: PeriodSlot[], item: ScheduleItem, startIndex: number): number {
    let result = startIndex;
    for (let index = 0; index < active.length; index++) {
      if (active[index].period <= item.endPeriod && index > result) {
        result = index;
      }
    }
    return result;
  }

  private gridCacheKey(active: PeriodSlot[]): string {
    return `${this.store.revision}|${this.store.currentWeek}|${this.showNonCurrentWeek ? 1 : 0}|${this.store.settings.term}|${active.length}`;
  }

  private buildCells(): CellPos[] {
    const active = this.activePeriods();
    const cacheKey = this.gridCacheKey(active);
    if (cacheKey === this.cachedCellsKey) {
      return this.cachedCells;
    }
    const cells: CellPos[] = [];
    for (let row = 0; row < active.length; row++) {
      const timeCell = new CellPos();
      timeCell.day = 0;
      timeCell.row = row;
      timeCell.period = `${active[row].period}`;
      timeCell.key = `t-${active[row].period}`;
      cells.push(timeCell);
    }
    for (let day = 1; day <= 7; day++) {
      const covered: boolean[] = [];
      for (let row = 0; row < active.length; row++) {
        covered.push(false);
      }
      for (const item of this.dayCourses(day)) {
        if (Timetable.rangeIncludesDisabled(this.store.schedule.periods, item.startPeriod, item.endPeriod)) {
          continue;
        }
        let startIndex = -1;
        for (let index = 0; index < active.length; index++) {
          if (active[index].period === item.startPeriod) {
            startIndex = index;
            break;
          }
        }
        if (startIndex < 0) {
          continue;
        }
        const endIndex = this.endRowIndex(active, item, startIndex);
        for (let row = startIndex; row <= endIndex; row++) {
          covered[row] = true;
        }
      }
      for (let row = 0; row < active.length; row++) {
        if (covered[row]) {
          continue;
        }
        const cell = new CellPos();
        cell.day = day;
        cell.row = row;
        cell.period = `${active[row].period}`;
        cell.key = `e-${day}-${row}`;
        cells.push(cell);
      }
    }
    this.cachedCellsKey = cacheKey;
    this.cachedCells = cells;
    return cells;
  }

  private buildBlocks(): BlockPos[] {
    const active = this.activePeriods();
    const cacheKey = this.gridCacheKey(active);
    if (cacheKey === this.cachedBlocksKey) {
      return this.cachedBlocks;
    }
    const blocks: BlockPos[] = [];
    for (let day = 1; day <= 7; day++) {
      const groups: Map<number, ScheduleItem[]> = new Map<number, ScheduleItem[]>();
      const starts: number[] = [];
      for (const item of this.dayCourses(day)) {
        if (Timetable.rangeIncludesDisabled(this.store.schedule.periods, item.startPeriod, item.endPeriod)) {
          continue;
        }
        let startIndex = -1;
        for (let index = 0; index < active.length; index++) {
          if (active[index].period === item.startPeriod) {
            startIndex = index;
            break;
          }
        }
        if (startIndex < 0) {
          continue;
        }
        const bucket = groups.get(startIndex);
        if (bucket === undefined) {
          groups.set(startIndex, [item]);
          starts.push(startIndex);
        } else {
          bucket.push(item);
        }
      }
      starts.sort((left: number, right: number) => left - right);
      for (const startIndex of starts) {
        const bucket = groups.get(startIndex);
        if (bucket === undefined) {
          continue;
        }
        let slot = 0;
        for (const item of bucket) {
          const block = new BlockPos();
          block.item = item;
          block.day = day;
          block.rowStart = startIndex;
          block.rowEnd = this.endRowIndex(active, item, startIndex);
          block.slot = slot;
          block.slots = bucket.length;
          block.isCurrent = this.isInDisplayWeek(item);
          block.key = `b-${item.id}`;
          blocks.push(block);
          slot++;
        }
      }
    }
    this.cachedBlocksKey = cacheKey;
    this.cachedBlocks = blocks;
    return blocks;
  }

  private dayDates(): Date[] {
    return Timetable.weekDates(this.store.weekAnchor);
  }

  private isToday(weekday: number): boolean {
    const dates = this.dayDates();
    if (weekday < 1 || weekday > dates.length) {
      return false;
    }
    return dateKey(dates[weekday - 1]) === dateKey(new Date(this.nowTick));
  }

  private todayWeekday(): number {
    for (let day = 1; day <= 7; day++) {
      if (this.isToday(day)) {
        return day;
      }
    }
    return -1;
  }

  private isCurrentWeek(): boolean {
    const anchor = Timetable.weekDates(this.store.weekAnchor)[0];
    const today = Timetable.weekDates(new Date(this.nowTick))[0];
    return dateKey(anchor) === dateKey(today);
  }

  private actualCurrentWeek(): number {
    return Math.max(1, Math.min(30, computeWeekNumber(new Date(this.nowTick), this.store.settings.termStartDate) ?? 1));
  }

  private selectWeek(week: number): void {
    const target = Math.max(1, Math.min(30, week));
    this.store.shiftWeek(target - this.store.currentWeek);
    this.weekPickerOpen = false;
  }

  private headerDate(): Date {
    return this.isCurrentWeek() ? new Date(this.nowTick) : this.dayDates()[0];
  }

  private headerDateText(): string {
    const date = this.headerDate();
    return `${date.getFullYear()}/${date.getMonth() + 1}/${date.getDate()}`;
  }

  private headerWeekday(): string {
    const index = (this.headerDate().getDay() + 6) % 7;
    return WEEKDAY_LABELS[index];
  }

  private periodStart(period: string): string {
    const slot = this.store.schedule.periods.find((entry: PeriodSlot) => `${entry.period}` === period);
    return slot === undefined ? '' : slot.startTime;
  }

  private periodEnd(period: string): string {
    const slot = this.store.schedule.periods.find((entry: PeriodSlot) => `${entry.period}` === period);
    return slot === undefined ? '' : slot.endTime;
  }

  private parseMinutes(hhmm: string): number {
    const match = /^(\d{2}):(\d{2})$/.exec(hhmm.trim());
    if (!match) {
      return -1;
    }
    return Number(match[1]) * 60 + Number(match[2]);
  }

  private currentTimeIndicatorY(): number {
    if (this.todayWeekday() < 1 || this.rowPx() <= 0 || this.totalGridHeight() <= 0) {
      return -1;
    }
    const active = this.activePeriods();
    if (active.length === 0) {
      return -1;
    }
    const firstStart = this.parseMinutes(active[0].startTime);
    const lastEnd = this.parseMinutes(active[active.length - 1].endTime);
    if (firstStart < 0 || lastEnd < 0) {
      return -1;
    }
    const now = new Date(this.nowTick);
    const nowMin = now.getHours() * 60 + now.getMinutes();
    if (nowMin < firstStart || nowMin > lastEnd) {
      return -1;
    }
    const rowHeight = this.rowPx();
    for (let i = 0; i < active.length; i++) {
      const s = this.parseMinutes(active[i].startTime);
      const e = this.parseMinutes(active[i].endTime);
      if (s < 0 || e < 0) {
        continue;
      }
      if (nowMin <= s) {
        return i * rowHeight;
      }
      if (nowMin <= e) {
        const ratio = (nowMin - s) / Math.max(1, e - s);
        return (i + ratio) * rowHeight;
      }
    }
    return active.length * rowHeight;
  }

  private blockHeight(block: BlockPos): number {
    return this.rowPx() * (block.rowEnd - block.rowStart + 1) - 2;
  }

  private showBlockLocation(block: BlockPos): boolean {
    return block.item.location.length > 0 && this.blockHeight(block) >= 44;
  }

  private showBlockTeacher(block: BlockPos): boolean {
    return block.item.teacher.length > 0 && this.blockHeight(block) >= 60 && block.isCurrent;
  }

  private blockNameLines(block: BlockPos): number {
    const reserved = (this.showBlockLocation(block) ? 22 : 0) +
      (this.showBlockTeacher(block) ? 11 : 0) +
      (!block.isCurrent ? 11 : 0);
    const lines = Math.floor((this.blockHeight(block) - 8 - reserved) / 12.5);
    return Math.max(1, Math.min(6, lines));
  }

  private cellX(day: number): number {
    return this.timeColPx() + (day - 1) * this.colPx();
  }

  private weekRangeLabel(item: ScheduleItem): string {
    const parity = item.weekParity === WeekParity.Odd
      ? '单周'
      : (item.weekParity === WeekParity.Even ? '双周' : '每周');
    return `第 ${item.startWeek}–${item.endWeek} 周 · ${parity}`;
  }

  private shortWeekBadge(item: ScheduleItem): string {
    const suffix = item.weekParity === WeekParity.Odd
      ? '单'
      : (item.weekParity === WeekParity.Even ? '双' : '');
    return suffix.length > 0 ? `${item.startWeek}-${item.endWeek}周(${suffix})` : `${item.startWeek}-${item.endWeek}周`;
  }

  private todayColumnTint(): string {
    return this.dark() ? '#165291FF' : '#0C0A59F7';
  }

  private courseBlockFill(name: string): string {
    const fill = coursePaletteFor(name, this.dark()).fill;
    if (this.immersive() && fill.startsWith('#') && fill.length === 7) {
      return `#${this.dark() ? 'CC' : 'DE'}${fill.substring(1)}`;
    }
    return fill;
  }

  @Builder
  courseBlock(block: BlockPos) {
    Row({ space: 0 }) {
      Column()
        .width(2)
        .height('100%')
        .backgroundColor(block.isCurrent
          ? coursePaletteFor(block.item.name, this.dark()).accent
          : borderHairline(this.dark()))

      Column({ space: 1.5 }) {
        Text(block.item.name)
          .fontSize(block.slots > 1 ? 10 : 10.5)
          .lineHeight(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(block.isCurrent
            ? coursePaletteFor(block.item.name, this.dark()).text
            : textSecondary(this.dark()))
          .maxLines(this.blockNameLines(block))
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (!block.isCurrent) {
          Text(this.shortWeekBadge(block.item))
            .fontSize(8.5)
            .lineHeight(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(textTertiary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        if (this.showBlockLocation(block)) {
          Text(block.item.location)
            .fontSize(8.8)
            .lineHeight(10.8)
            .fontColor(block.isCurrent
              ? coursePaletteFor(block.item.name, this.dark()).text
              : textSecondary(this.dark()))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        if (this.showBlockTeacher(block)) {
          Text(block.item.teacher)
            .fontSize(8.5)
            .lineHeight(10.5)
            .fontColor(block.isCurrent
              ? coursePaletteFor(block.item.name, this.dark()).text
              : textTertiary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ left: block.slots > 1 ? 2.5 : 3, right: block.slots > 1 ? 2 : 2.5, top: 3, bottom: 2.5 })
      .alignItems(HorizontalAlign.Start)
    }
    .position({
      x: this.cellX(block.day) + block.slot * (this.colPx() / block.slots) + 1,
      y: block.rowStart * this.rowPx() + 1
    })
    .width(Math.max(0, this.colPx() / block.slots - 2))
    .height(Math.max(0, this.rowPx() * (block.rowEnd - block.rowStart + 1) - 2))
    .backgroundColor(block.isCurrent
      ? this.courseBlockFill(block.item.name)
      : subSurfaceBg(this.dark(), this.immersive()))
    .borderWidth(this.immersive() ? 0.75 : (block.isCurrent ? 0 : 0.75))
    .borderColor(this.immersive()
      ? (this.dark() ? '#38FFFFFF' : '#B8FFFFFF')
      : (block.isCurrent ? '#00000000' : borderHairline(this.dark())))
    .borderRadius(12)
    .clip(true)
    .onClick(() => {
      if (this.suppressGridClick) {
        return;
      }
      this.detailCourse = block.item;
      this.courseSheetOpen = true;
    })
  }

  @Builder
  weekQuickPickerOverlay() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#44000000')
        .onClick(() => this.weekPickerOpen = false)

      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('选择周次')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
            Text(`当前教学周：第 ${this.actualCurrentWeek()} 周`)
              .fontSize(11)
              .fontColor(textTertiary(this.dark()))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Row() {
            Button('回到本周', { type: ButtonType.Capsule })
              .height(34)
              .fontSize(12)
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                this.store.goCurrentWeek();
                this.weekPickerOpen = false;
              })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(15)
                .fontColor([textTertiary(this.dark())])
            }
            .width(36)
            .height(36)
            .margin({ left: 8 })
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .accessibilityText('关闭')
            .accessibilityDescription('关闭')
            .onClick(() => this.weekPickerOpen = false)
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')

        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          ForEach(QUICK_WEEKS, (week: number) => {
            Column({ space: 2 }) {
              Text(`${week}`)
                .fontSize(13)
                .fontWeight(this.store.currentWeek === week ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.store.currentWeek === week
                  ? Color.White
                  : (this.actualCurrentWeek() === week ? accentPrimary(this.dark()) : textPrimary(this.dark())))
              if (this.actualCurrentWeek() === week) {
                Text('本周')
                  .fontSize(8.5)
                  .fontColor(this.store.currentWeek === week ? Color.White : accentPrimary(this.dark()))
              }
            }
            .width('18.5%')
            .height(42)
            .margin({ bottom: 6 })
            .borderWidth(this.immersive() && this.store.currentWeek !== week ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(10)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(this.store.currentWeek === week
              ? accentFill(this.dark())
              : (this.actualCurrentWeek() === week
                ? softAccentGlassBg(this.dark(), this.immersive())
                : subSurfaceBg(this.dark(), this.immersive())))
            .onClick(() => this.selectWeek(week))
          }, (week: number) =>
            `wk-${week}-${this.store.currentWeek === week ? 1 : 0}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
        }
        .width('100%')
      }
      .width('92%')
      .constraintSize({ maxWidth: 400 })
      .margin({ left: 14, right: 14, top: 62 })
      .padding(16)
      .backgroundColor(navBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(navBlur(this.immersive()), glassBlurOptions(this.dark()))
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .shadow({ radius: 18, color: this.dark() ? '#55000000' : '#1F000000', offsetY: 6 })
      .transition(TransitionEffect.OPACITY
        .animation({ curve: curves.springMotion(0.32, 0.88) }))
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  importActionOverlay() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#33000000')
        .onClick(() => this.importMenuOpen = false)

      Column({ space: 6 }) {
        Text('导入课表')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(textTertiary(this.dark()))
          .padding({ left: 8, top: 4, bottom: 2 })
          .width('100%')

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
              .fontSize(16)
              .fontColor([accentPrimary(this.dark())])
            Column({ space: 2 }) {
              Text('教务网页导入')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('登录正方教务自动抓取')
                .fontSize(10.5)
                .fontColor(textTertiary(this.dark()))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
        }
        .width('100%')
        .height(50)
        .padding({ left: 14, right: 14 })
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .onClick(() => {
          this.importMenuOpen = false;
          this.onImport();
        })

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(16)
              .fontColor([accentPrimary(this.dark())])
            Column({ space: 2 }) {
              Text('CSV / TSV 文本导入')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('粘贴表格文本批量解析')
                .fontSize(10.5)
                .fontColor(textTertiary(this.dark()))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
        }
        .width('100%')
        .height(50)
        .padding({ left: 14, right: 14 })
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .onClick(() => {
          this.importMenuOpen = false;
          this.onImportText();
        })
      }
      .width(236)
      .margin({ top: 58, right: 14 })
      .padding(12)
      .backgroundColor(navBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(navBlur(this.immersive()), glassBlurOptions(this.dark()))
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .shadow({ radius: 16, color: this.dark() ? '#55000000' : '#1F000000', offsetY: 6 })
      .transition(TransitionEffect.OPACITY
        .animation({ curve: curves.springMotion(0.32, 0.88) }))
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  courseDetailSheetBuilder() {
    Column() {
      if (this.detailCourse !== null) {
        this.courseDetailContent(this.detailCourse)
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  courseDetailContent(item: ScheduleItem) {
    Column({ space: 14 }) {
      // 同色顶部横幅
      Row({ space: 0 }) {
        Column()
          .width(4)
          .height('100%')
          .backgroundColor(this.paletteForDetail(item).accent)
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text(item.name)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.paletteForDetail(item).text)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`${WEEKDAY_LABELS[Math.max(0, Math.min(6, item.weekday - 1))]} · 第 ${item.startPeriod}–${item.endPeriod} 节`)
              .fontSize(12)
              .fontColor(this.paletteForDetail(item).text)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([this.paletteForDetail(item).text])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.immersive() ? controlBg(this.dark(), true) : '#18000000')
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('关闭')
          .accessibilityDescription('关闭')
          .onClick(() => {
            this.courseSheetOpen = false;
            this.detailCourse = null;
          })
        }
        .layoutWeight(1)
        .padding({ left: 14, right: 12, top: 14, bottom: 14 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .constraintSize({ minHeight: 68 })
      .backgroundColor(this.courseBlockFill(item.name))
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(this.immersive() ? (this.dark() ? '#38FFFFFF' : '#B8FFFFFF') : '#00000000')
      .borderRadius(16)
      .clip(true)

      if (!this.isInDisplayWeek(item)) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar_badge_clock'))
            .fontSize(14)
            .fontColor([this.dark() ? TodoColors.warningTextDark : TodoColors.warningText])
          Text(`当前为第 ${this.store.currentWeek} 周，该课程本周不上课`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.dark() ? TodoColors.warningTextDark : TodoColors.warningText)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor(this.dark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
        .borderRadius(12)
      }

      Column({ space: 10 }) {
        this.detailInfoRow(
          $r('sys.symbol.clock'),
          '上课时间',
          `${WEEKDAY_LABELS[Math.max(0, Math.min(6, item.weekday - 1))]} 第 ${item.startPeriod}–${item.endPeriod} 节 · ${Timetable.resolveTime(item, this.store.schedule.periods).join('–')}`
        )
        this.detailInfoRow(
          $r('sys.symbol.square_grid_2x2'),
          '上课地点',
          item.location.length > 0 ? item.location : '未填写地点'
        )
        this.detailInfoRow(
          $r('sys.symbol.book_pages'),
          '任课教师',
          item.teacher.length > 0 ? item.teacher : '未填写教师'
        )
        this.detailInfoRow(
          $r('sys.symbol.calendar_badge_clock'),
          '上课周次',
          this.weekRangeLabel(item)
        )
      }
      .width('100%')
      .padding(14)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(16)
      .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))

      Row({ space: 10 }) {
        Button('关闭', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor(textPrimary(this.dark()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .onClick(() => {
            this.courseSheetOpen = false;
            this.detailCourse = null;
          })

        Button('编辑课程', { type: ButtonType.Capsule })
          .layoutWeight(1.5)
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.dark()))
          .onClick(() => {
            const target = this.detailCourse;
            this.courseSheetOpen = false;
            this.detailCourse = null;
            if (target !== null) {
              this.onEdit(target, target.weekday, target.startPeriod);
            }
          })
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 540 })
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
    .backgroundColor(Color.Transparent)
  }

  private paletteForDetail(item: ScheduleItem): CoursePalette {
    return coursePaletteFor(item.name, this.dark());
  }

  @Builder
  detailInfoRow(icon: Resource, label: string, value: string) {
    Row({ space: 10 }) {
      SymbolGlyph(icon)
        .fontSize(15)
        .fontColor([accentPrimary(this.dark())])
      Text(label)
        .fontSize(12)
        .fontColor(textTertiary(this.dark()))
        .width(56)
      Text(value)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(textPrimary(this.dark()))
        .layoutWeight(1)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack() {
      Column() {
        // 顶栏 Row 0：标题 + 可点击第N周徽标 + 右侧紧凑按钮组
        Row({ space: 8 }) {
          if (this.showBack) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(17)
                .fontColor([textPrimary(this.dark())])
            }
            .width(36)
            .height(36)
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .accessibilityText('返回')
            .accessibilityDescription('返回')
            .onClick(() => this.onBack())
          }

          Column({ space: 2 }) {
            Row({ space: 8 }) {
              Text('课表')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor(textPrimary(this.dark()))

              Button({ type: ButtonType.Capsule }) {
                Row({ space: 4 }) {
                  Text(`第 ${this.store.currentWeek} 周`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(accentPrimary(this.dark()))
                  Text('▾')
                    .fontSize(12)
                    .fontColor(accentPrimary(this.dark()))
                }
              }
              .height(28)
              .padding({ left: 10, right: 9 })
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .onClick(() => {
                this.importMenuOpen = false;
                this.weekPickerOpen = !this.weekPickerOpen;
              })
            }
            .alignItems(VerticalAlign.Center)

            Text(`${this.headerDateText()} · ${this.headerWeekday()}`)
              .fontSize(11)
              .fontColor(textTertiary(this.dark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(17)
              .fontColor([textPrimary(this.dark())])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('添加课程')
          .accessibilityDescription('添加课程')
          .onClick(() => this.onEdit(null, 1, 0))

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
              .fontSize(17)
              .fontColor([accentPrimary(this.dark())])
          }
          .width(36)
          .height(36)
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('导入课表')
          .accessibilityDescription('导入课表')
          .onClick(() => {
            this.weekPickerOpen = false;
            this.importMenuOpen = !this.importMenuOpen;
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.clock'))
              .fontSize(17)
              .fontColor([textPrimary(this.dark())])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('节次时间表')
          .accessibilityDescription('节次时间表')
          .onClick(() => this.onPeriods())
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 6, bottom: 4 })

        // 顶栏 Row 1：< 本周 > 切换胶囊 + 显示非本周开关
        Row({ space: 6 }) {
          Row({ space: 2 }) {
            Button({ type: ButtonType.Capsule }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(13)
                .fontColor([accentPrimary(this.dark())])
            }
            .width(30)
            .height(28)
            .backgroundColor(Color.Transparent)
            .accessibilityText('上一周')
            .accessibilityDescription('上一周')
            .onClick(() => this.store.shiftWeek(-1))

            Button(this.isCurrentWeek() ? '本周' : '回到本周', { type: ButtonType.Capsule })
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .height(28)
              .padding({ left: 10, right: 10 })
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(this.isCurrentWeek() ? softAccentGlassBg(this.dark(), this.immersive()) : Color.Transparent)
              .onClick(() => this.store.goCurrentWeek())

            Button({ type: ButtonType.Capsule }) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([accentPrimary(this.dark())])
            }
            .width(30)
            .height(28)
            .backgroundColor(Color.Transparent)
            .accessibilityText('下一周')
            .accessibilityDescription('下一周')
            .onClick(() => this.store.shiftWeek(1))
          }
          .alignItems(VerticalAlign.Center)

          Blank()

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 5 }) {
              Column()
                .width(8)
                .height(8)
                .borderRadius(4)
                .backgroundColor(this.showNonCurrentWeek ? accentPrimary(this.dark()) : textTertiary(this.dark()))
              Text('显示非本周')
                .fontSize(11)
                .fontWeight(this.showNonCurrentWeek ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.showNonCurrentWeek ? accentPrimary(this.dark()) : textSecondary(this.dark()))
            }
          }
          .height(28)
          .padding({ left: 10, right: 10 })
          .backgroundColor(this.showNonCurrentWeek
            ? softAccentGlassBg(this.dark(), this.immersive())
            : controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .onClick(() => this.showNonCurrentWeek = !this.showNonCurrentWeek)

          Text(`${this.activePeriods().length}节`)
            .fontSize(10.5)
            .fontColor(textTertiary(this.dark()))
            .padding({ left: 2, right: 2 })
        }
        .alignSelf(ItemAlign.Stretch)
        .padding({ left: 8, right: 10, top: 4, bottom: 4 })
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(16)
        .systemMaterial(cardMaterial(this.dark(), this.immersive()))
        .margin({ left: 8, right: 8, bottom: 4 })

        if (this.store.liveViewStatus.length > 0) {
          Text(this.store.liveViewStatus)
            .fontSize(10.5)
            .fontColor(overduePrimary(this.dark()))
            .width('100%')
            .padding({ left: 12, right: 12, bottom: 4 })
        }

        // 星期表头
        Row() {
          Text('节')
            .fontSize(10)
            .fontColor(textTertiary(this.dark()))
            .width(TIME_COL_WIDTH)
            .textAlign(TextAlign.Center)
          ForEach([1, 2, 3, 4, 5, 6, 7], (weekday: number) => {
            Column({ space: 1 }) {
              Text(WEEKDAY_LABELS[weekday - 1].substring(1))
                .fontSize(10.5)
                .fontWeight(this.isToday(weekday) ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.isToday(weekday) ? accentPrimary(this.dark()) : textPrimary(this.dark()))
              Text(`${this.dayDates()[weekday - 1].getMonth() + 1}/${this.dayDates()[weekday - 1].getDate()}`)
                .fontSize(9)
                .fontColor(this.isToday(weekday) ? accentPrimary(this.dark()) : textTertiary(this.dark()))
            }
            .layoutWeight(1)
            .padding({ top: 3, bottom: 3 })
            .margin({ left: 1, right: 1 })
            .borderRadius(9)
            .backgroundColor(this.isToday(weekday) ? softAccentGlassBg(this.dark(), this.immersive()) : Color.Transparent)
          }, (weekday: number) =>
            `${weekday}-${this.isToday(weekday) ? 1 : 0}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
        }
        .alignSelf(ItemAlign.Stretch)
        .margin({ left: 4, right: 4, bottom: 4 })
        .padding({ top: this.immersive() ? 4 : 0, bottom: this.immersive() ? 4 : 0 })
        .backgroundColor(this.immersive() ? subSurfaceBg(this.dark(), true) : Color.Transparent)
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(14)

        if (this.activePeriods().length === 0) {
          Column({ space: 12 }) {
            Text('所有节次都已停用')
              .fontSize(13)
              .fontColor(textTertiary(this.dark()))
            Button('打开节次时间表', { type: ButtonType.Capsule })
              .height(38)
              .fontSize(13)
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .padding({ left: 18, right: 18 })
              .onClick(() => this.onPeriods())
          }
          .alignSelf(ItemAlign.Stretch)
          .layoutWeight(1)
          .margin({ left: 4, right: 4, bottom: this.showBack ? 24 : (this.bottomPadding > 0 ? this.bottomPadding + 8 : 12) })
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .borderRadius(20)
          .justifyContent(FlexAlign.Center)
        } else {
          // 课表网格（纵向可滚动，保证每节至少 MIN_ROW_HEIGHT，课程名与教室完整展示）
          Scroll() {
            Column() {
              Stack({ alignContent: Alignment.TopStart }) {
                // 今日列极淡主题色高亮背景带
                if (this.todayWeekday() >= 1 && this.colPx() > 0 && this.totalGridHeight() > 0) {
                  Column()
                    .position({ x: this.cellX(this.todayWeekday()), y: 0 })
                    .width(this.colPx())
                    .height(this.totalGridHeight())
                    .backgroundColor(this.todayColumnTint())
                    .hitTestBehavior(HitTestMode.None)
                }

                ForEach(this.buildCells(), (cell: CellPos) => {
                  if (cell.day === 0) {
                    Column({ space: 1 }) {
                      Text(cell.period)
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(textSecondary(this.dark()))
                      Text(this.periodStart(cell.period))
                        .fontSize(7.5)
                        .fontColor(textTertiary(this.dark()))
                        .maxLines(1)
                      if (this.rowPx() >= 34) {
                        Text(this.periodEnd(cell.period))
                          .fontSize(7.5)
                          .fontColor(textTertiary(this.dark()))
                          .maxLines(1)
                      }
                    }
                    .position({ x: 0, y: cell.row * this.rowPx() })
                    .width(this.timeColPx())
                    .height(this.rowPx())
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor(this.immersive() ? subSurfaceBg(this.dark(), true) : Color.Transparent)
                    .borderWidth({ right: 0.5, bottom: 0.5 })
                    .borderColor(borderHairline(this.dark()))
                  } else {
                    Column()
                      .position({ x: this.cellX(cell.day), y: cell.row * this.rowPx() })
                      .width(this.colPx())
                      .height(this.rowPx())
                      .backgroundColor(Color.Transparent)
                      .borderWidth({ right: 0.5, bottom: 0.5 })
                      .borderColor(borderHairline(this.dark()))
                      .onClick(() => {
                        if (this.suppressGridClick) {
                          return;
                        }
                        this.onEdit(null, cell.day, Number(cell.period));
                      })
                  }
                }, (cell: CellPos) =>
                  `${cell.key}-${cell.period}-${this.periodStart(cell.period)}-${this.periodEnd(cell.period)}-` +
                  `${Math.round(this.gridWidth)}-${Math.round(this.totalGridHeight())}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)

                ForEach(this.buildBlocks(), (block: BlockPos) => {
                  this.courseBlock(block)
                }, (block: BlockPos) =>
                  `${block.key}|${block.day}|${block.item.name}|${block.item.location}|${block.item.teacher}|` +
                  `${block.rowStart}-${block.rowEnd}-${block.slot}-${block.slots}-${block.isCurrent ? 1 : 0}-` +
                  `${this.store.currentWeek}-${Math.round(this.gridWidth)}-${Math.round(this.totalGridHeight())}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)

                // 当前时间指示线（今日列 + 2vp 实线 + 左端 8×8vp 圆点）
                if (this.currentTimeIndicatorY() >= 0 && this.todayWeekday() >= 1 && this.colPx() > 0) {
                  Row({ space: 0 }) {
                    Column()
                      .width(8)
                      .height(8)
                      .borderRadius(4)
                      .backgroundColor(overduePrimary(this.dark()))
                    Column()
                      .layoutWeight(1)
                      .height(2)
                      .backgroundColor(overduePrimary(this.dark()))
                  }
                  .position({
                    x: this.cellX(this.todayWeekday()) - 4,
                    y: this.currentTimeIndicatorY() - 4
                  })
                  .width(this.colPx() + 4)
                  .height(8)
                  .alignItems(VerticalAlign.Center)
                  .hitTestBehavior(HitTestMode.None)
                }
              }
              .width('100%')
              .height(this.totalGridHeight())
              .backgroundColor(cardBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
              .systemMaterial(cardMaterial(this.dark(), this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(20)
              .clip(true)
              .onAreaChange((_: Area, area: Area) => {
                this.gridWidth = Number(area.width);
              })
            }
            .width('100%')
            .padding({
              left: 4,
              right: 4,
              bottom: this.showBack ? 24 : (this.bottomPadding > 0 ? this.bottomPadding + 8 : 12)
            })
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onAreaChange((_: Area, area: Area) => {
            this.viewportHeight = Number(area.height);
          })
          .parallelGesture(
            PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
              .onActionStart(() => {
                this.suppressGridClick = true;
              })
              .onActionEnd((event: GestureEvent) => {
                const dx = event.offsetX;
                const dy = event.offsetY;
                if (Math.abs(dx) >= 60 && Math.abs(dx) > Math.abs(dy) * 1.5) {
                  this.store.shiftWeek(dx < 0 ? 1 : -1);
                }
                this.releaseGridClickSuppression();
              })
              .onActionCancel(() => {
                this.releaseGridClickSuppression();
              })
          )
        }
      }
      .width('100%')
      .height('100%')

      if (this.weekPickerOpen) {
        this.weekQuickPickerOverlay()
      }

      if (this.importMenuOpen) {
        this.importActionOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.courseSheetOpen, this.courseDetailSheetBuilder(), {
      detents: [SheetSize.FIT_CONTENT, SheetSize.MEDIUM],
      dragBar: true,
      showClose: false,
      backgroundColor: sheetBg(this.dark(), this.immersive()),
      blurStyle: sheetBlur(this.immersive()),
      onDisappear: () => {
        this.courseSheetOpen = false;
        this.detailCourse = null;
      }
    })
  }
}
