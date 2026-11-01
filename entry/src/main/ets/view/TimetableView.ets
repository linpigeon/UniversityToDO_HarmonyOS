import { AppStore } from '../viewmodel/AppStore';
import { PeriodSlot, ScheduleItem } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import { dateKey } from '../common/DateUtils';
import { TodoColors } from './Theme';
import { glassColor, glassMaterial } from './Glass';

const TIME_COL_WIDTH: number = 46;
const WEEKDAY_LABELS: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

const LIGHT_BG: string[] = ['#E8F0FD', '#E6F4EA', '#FBEFE3', '#F0E9FB', '#E3F2F5', '#FBE9ED'];
const LIGHT_FG: string[] = ['#1F3A5F', '#1E4620', '#5C3A1E', '#3B2A5C', '#15424A', '#5C1F2B'];
const DARK_BG: string[] = ['#1F3A5F', '#1E3A2A', '#3E2E1F', '#2E2340', '#173A40', '#3E1F26'];
const DARK_FG: string[] = ['#BFD4F5', '#BFE3C8', '#EBD3B8', '#D6C4F0', '#B9E0E6', '#F0C4CC'];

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
  key: string = '';
}

@Component
export struct TimetableView {
  @ObjectLink store: AppStore;
  showBack: boolean = false;
  onBack: () => void = () => {};
  onEdit: (item: ScheduleItem | null, weekday: number, period: number) => void = () => {};
  onImport: () => void = () => {};
  onPeriods: () => void = () => {};
  @State private gridWidth: number = 0;
  @State private gridHeight: number = 0;
  private suppressGridClick: boolean = false;
  private suppressTimer: number = -1;

  aboutToDisappear(): void {
    if (this.suppressTimer >= 0) {
      clearTimeout(this.suppressTimer);
      this.suppressTimer = -1;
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

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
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
    const rows = this.activePeriods().length;
    return rows > 0 ? this.gridHeight / rows : 0;
  }

  private paletteIndex(item: ScheduleItem): number {
    let hash = 0;
    for (let index = 0; index < item.name.length; index++) {
      hash = (hash * 31 + item.name.charCodeAt(index)) % 9973;
    }
    return hash % LIGHT_BG.length;
  }

  private courseBg(item: ScheduleItem): string {
    const index = this.paletteIndex(item);
    return this.store.isDark() ? DARK_BG[index] : LIGHT_BG[index];
  }

  private courseFg(item: ScheduleItem): string {
    const index = this.paletteIndex(item);
    return this.store.isDark() ? DARK_FG[index] : LIGHT_FG[index];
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

  private buildCells(): CellPos[] {
    const cells: CellPos[] = [];
    const active = this.activePeriods();
    for (let row = 0; row < active.length; row++) {
      const timeCell = new CellPos();
      timeCell.day = 0;
      timeCell.row = row;
      timeCell.period = `${active[row].period}`;
      timeCell.key = `t-${active[row].period}`;
      cells.push(timeCell);
    }
    const blocked: boolean[][] = [];
    for (let day = 1; day <= 7; day++) {
      const covered: boolean[] = [];
      for (let row = 0; row < active.length; row++) {
        covered.push(false);
      }
      for (const item of this.store.weekClasses(day)) {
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
      blocked.push(covered);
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
    return cells;
  }

  private buildBlocks(): BlockPos[] {
    const blocks: BlockPos[] = [];
    const active = this.activePeriods();
    for (let day = 1; day <= 7; day++) {
      const groups: Map<number, ScheduleItem[]> = new Map<number, ScheduleItem[]>();
      const starts: number[] = [];
      for (const item of this.store.weekClasses(day)) {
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
          block.key = `b-${item.id}`;
          blocks.push(block);
          slot++;
        }
      }
    }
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
    return dateKey(dates[weekday - 1]) === dateKey(new Date());
  }

  private isCurrentWeek(): boolean {
    const anchor = Timetable.weekDates(this.store.weekAnchor)[0];
    const today = Timetable.weekDates(new Date())[0];
    return dateKey(anchor) === dateKey(today);
  }

  private cellX(day: number): number {
    return this.timeColPx() + (day - 1) * this.colPx();
  }

  @Builder
  courseBlock(block: BlockPos) {
    Column({ space: 1 }) {
      Text(block.item.name)
        .fontSize(block.slots > 1 ? 8 : 9)
        .lineHeight(block.slots > 1 ? 10 : 11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.courseFg(block.item))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (this.rowPx() * (block.rowEnd - block.rowStart + 1) > 40) {
        Text(block.item.location.length > 0 ? block.item.location : `${block.item.startPeriod}-${block.item.endPeriod}节`)
          .fontSize(8)
          .lineHeight(10)
          .fontColor(this.courseFg(block.item))
          .opacity(0.75)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .position({
      x: this.cellX(block.day) + block.slot * (this.colPx() / block.slots) + 1,
      y: block.rowStart * this.rowPx() + 1
    })
    .width(this.colPx() / block.slots - 2)
    .height(this.rowPx() * (block.rowEnd - block.rowStart + 1) - 2)
    .padding({ left: block.slots > 1 ? 2 : 3, right: block.slots > 1 ? 2 : 3, top: 2, bottom: 2 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.courseBg(block.item))
    .borderRadius(7)
    .shadow({ radius: 4, color: '#14000000', offsetY: 1 })
    .clip(true)
    .onClick(() => {
      if (this.suppressGridClick) {
        return;
      }
      this.onEdit(block.item, block.item.weekday, block.item.startPeriod);
    })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        if (this.showBack) {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(17)
              .fontColor([this.textColor()])
          }
          .width(32)
          .height(32)
          .backgroundColor(Color.Transparent)
          .borderRadius(8)
          .accessibilityText('返回')
          .accessibilityDescription('返回')
          .onClick(() => this.onBack())
        }
        Column({ space: 2 }) {
          Text('课表')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(this.store.settings.termStartDate.length === 0
            ? `第 ${this.store.currentWeek} 周 · 请在设置中配置学期开始日期`
            : `第 ${this.store.currentWeek} 周`)
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(17)
            .fontColor([this.store.isDark() ? TodoColors.textDark : TodoColors.text])
        }
        .width(32)
        .height(32)
        .backgroundColor(glassColor(this.store.isDark()))
        .borderRadius(12)
        .systemMaterial(glassMaterial(this.store.isDark()))
        .accessibilityText('添加课程')
        .accessibilityDescription('添加课程')
        .onClick(() => this.onEdit(null, 1, 0))
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
            .fontSize(17)
            .fontColor([TodoColors.accent])
        }
        .width(32)
        .height(32)
        .backgroundColor(glassColor(this.store.isDark()))
        .borderRadius(12)
        .systemMaterial(glassMaterial(this.store.isDark()))
        .accessibilityText('导入教务课表')
        .accessibilityDescription('导入教务课表')
        .onClick(() => this.onImport())
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(17)
            .fontColor([this.store.isDark() ? TodoColors.textDark : TodoColors.text])
        }
        .width(32)
        .height(32)
        .backgroundColor(glassColor(this.store.isDark()))
        .borderRadius(12)
        .systemMaterial(glassMaterial(this.store.isDark()))
        .accessibilityText('节次时间表')
        .accessibilityDescription('节次时间表')
        .onClick(() => this.onPeriods())
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 10, bottom: 2 })

      Row({ space: 4 }) {
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(14)
            .fontColor([TodoColors.accent])
        }
        .height(26)
        .padding({ left: 6, right: 6 })
        .backgroundColor(Color.Transparent)
        .accessibilityText('上一周')
        .accessibilityDescription('上一周')
        .onClick(() => this.store.shiftWeek(-1))
        Button(this.isCurrentWeek() ? `本周 · 第 ${this.store.currentWeek} 周` : '回到本周')
          .fontSize(11)
          .height(26)
          .fontColor(TodoColors.accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.store.goCurrentWeek())
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(14)
            .fontColor([TodoColors.accent])
        }
        .height(26)
        .padding({ left: 6, right: 6 })
        .backgroundColor(Color.Transparent)
        .accessibilityText('下一周')
        .accessibilityDescription('下一周')
        .onClick(() => this.store.shiftWeek(1))
        Blank()
        Text(`${this.activePeriods().length} 节`)
          .fontSize(10)
          .fontColor(TodoColors.tertiary)
          .margin({ right: 4 })
      }
      .width('100%')
      .padding({ left: 8, right: 12, top: 4, bottom: 4 })
      .backgroundColor(glassColor(this.store.isDark()))
      .borderRadius(12)
      .systemMaterial(glassMaterial(this.store.isDark()))
      .margin({ left: 10, right: 10, bottom: 6 })

      Row() {
        Text('节')
          .fontSize(10)
          .fontColor(TodoColors.tertiary)
          .width(TIME_COL_WIDTH)
          .textAlign(TextAlign.Center)
        ForEach([1, 2, 3, 4, 5, 6, 7], (weekday: number) => {
          Column({ space: 1 }) {
            Text(WEEKDAY_LABELS[weekday - 1])
              .fontSize(10)
              .fontWeight(this.isToday(weekday) ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.isToday(weekday) ? TodoColors.accent : this.textColor())
            Text(`${this.dayDates()[weekday - 1].getMonth() + 1}/${this.dayDates()[weekday - 1].getDate()}`)
              .fontSize(8)
              .fontColor(TodoColors.tertiary)
          }
          .layoutWeight(1)
        }, (weekday: number) => `${weekday}`)
      }
      .width('100%')
      .padding({ bottom: 2 })

      if (this.activePeriods().length === 0) {
        Column({ space: 10 }) {
          Text('所有节次都已停用')
            .fontSize(13)
            .fontColor(TodoColors.tertiary)
          Button('打开节次时间表')
            .fontSize(12)
            .fontColor(TodoColors.accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onPeriods())
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach(this.buildCells(), (cell: CellPos) => {
            if (cell.day === 0) {
              Column({ space: 1 }) {
                Text(cell.period)
                  .fontSize(9)
                  .fontColor(TodoColors.tertiary)
                Text(this.store.schedule.periods.filter((s: PeriodSlot) => `${s.period}` === cell.period)[0]?.startTime ?? '')
                  .fontSize(8)
                  .fontColor(TodoColors.tertiary)
                  .opacity(0.8)
              }
              .position({ x: 0, y: cell.row * this.rowPx() })
              .width(this.timeColPx())
              .height(this.rowPx())
              .justifyContent(FlexAlign.Center)
            } else {
              Column()
                .position({ x: this.cellX(cell.day), y: cell.row * this.rowPx() })
                .width(this.colPx())
                .height(this.rowPx())
                .backgroundColor(glassColor(this.store.isDark()))
                .border({ width: 0.5, color: this.store.isDark() ? TodoColors.borderDark : TodoColors.border })
                .onClick(() => {
                  if (this.suppressGridClick) {
                    return;
                  }
                  this.onEdit(null, cell.day, Number(cell.period));
                })
            }
          }, (cell: CellPos) => `${cell.key}-${Math.round(this.gridWidth)}-${Math.round(this.gridHeight)}`)

          ForEach(this.buildBlocks(), (block: BlockPos) => {
            this.courseBlock(block)
          }, (block: BlockPos) =>
            `${block.key}|${block.day}|${block.item.name}|${block.item.location}|` +
            `${block.rowStart}-${block.rowEnd}-${block.slot}-${block.slots}-` +
            `${Math.round(this.gridWidth)}-${Math.round(this.gridHeight)}`)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(glassColor(this.store.isDark()))
        .borderRadius(14)
        .clip(true)
        .gesture(
          PanGesture({ fingers: 1, direction: PanDirection.All, distance: 5 })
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
        .onAreaChange((_: Area, area: Area) => {
          this.gridWidth = Number(area.width);
          this.gridHeight = Number(area.height);
        })
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 145,
      colors: this.store.isDark()
        ? [['#172033', 0], ['#232323', 0.55], ['#241E2D', 1]]
        : [['#EAF3FF', 0], ['#FAF9F8', 0.55], ['#F6F1FC', 1]]
    })
  }
}
