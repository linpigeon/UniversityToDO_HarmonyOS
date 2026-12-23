import {
  COMPACT_TIME_PRESETS,
  CalendarDayCell,
  TimePresetItem,
  WEEKDAY_LABELS,
  buildMonthCalendarGrid,
  composeDateTimeString,
  parseCompactDateTime,
  quickDateString,
  shiftCalendarMonth,
  stepHour,
  stepMinute
} from '../service/CompactDateTime';
import {
  TodoRadius,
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
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

@Component
export struct CompactDateTimePicker {
  @Prop label: string = '时间';
  @Prop valueText: string = '';
  @Prop defaultHour: number = 18;
  @Prop defaultMinute: number = 0;
  @Prop dark: boolean = false;
  @Prop immersive: boolean = false;
  @Prop @Watch('onExpandedChanged') expanded: boolean = false;
  onToggleExpand: () => void = () => {};
  onConfirm: (nextText: string) => void = () => {};

  @State private viewYear: number = 2026;
  @State private viewMonth: number = 1;
  @State private selectedYear: number = 2026;
  @State private selectedMonth: number = 1;
  @State private selectedDay: number = 1;
  @State private draftHour: number = 18;
  @State private draftMinute: number = 0;
  @State private hourInputText: string = '18';
  @State private minuteInputText: string = '00';
  @State private draftError: string = '';

  aboutToAppear(): void {
    this.initDraftFromValue();
  }

  private onExpandedChanged(): void {
    if (this.expanded) {
      this.initDraftFromValue();
    }
  }

  private initDraftFromValue(): void {
    const parsed = parseCompactDateTime(this.valueText);
    if (parsed !== null) {
      this.viewYear = parsed.year;
      this.viewMonth = parsed.month;
      this.selectedYear = parsed.year;
      this.selectedMonth = parsed.month;
      this.selectedDay = parsed.day;
      this.draftHour = parsed.hour;
      this.draftMinute = parsed.minute;
    } else {
      const now = new Date();
      this.viewYear = now.getFullYear();
      this.viewMonth = now.getMonth() + 1;
      this.selectedYear = now.getFullYear();
      this.selectedMonth = now.getMonth() + 1;
      this.selectedDay = now.getDate();
      this.draftHour = Math.max(0, Math.min(23, Math.trunc(this.defaultHour)));
      this.draftMinute = Math.max(0, Math.min(59, Math.trunc(this.defaultMinute)));
    }
    this.hourInputText = padTwo(this.draftHour);
    this.minuteInputText = padTwo(this.draftMinute);
    this.draftError = '';
  }

  private calendarRows(): CalendarDayCell[][] {
    const cells = buildMonthCalendarGrid(this.viewYear, this.viewMonth);
    const rows: CalendarDayCell[][] = [];
    for (let i = 0; i < 6; i++) {
      rows.push(cells.slice(i * 7, i * 7 + 7));
    }
    return rows;
  }

  private isCellSelected(cell: CalendarDayCell): boolean {
    return cell.year === this.selectedYear &&
      cell.month === this.selectedMonth &&
      cell.day === this.selectedDay;
  }

  private applyQuickDate(offsetDays: number): void {
    const targetText = quickDateString(new Date(), offsetDays, this.draftHour, this.draftMinute);
    const parsed = parseCompactDateTime(targetText);
    if (parsed !== null) {
      this.viewYear = parsed.year;
      this.viewMonth = parsed.month;
      this.selectedYear = parsed.year;
      this.selectedMonth = parsed.month;
      this.selectedDay = parsed.day;
      this.draftError = '';
    }
  }

  private isQuickDateSelected(offsetDays: number): boolean {
    const target = new Date();
    const date = new Date(target.getFullYear(), target.getMonth(), target.getDate() + offsetDays);
    return this.selectedYear === date.getFullYear() &&
      this.selectedMonth === date.getMonth() + 1 &&
      this.selectedDay === date.getDate();
  }

  private shiftMonth(delta: number): void {
    const next = shiftCalendarMonth(this.viewYear, this.viewMonth, delta);
    this.viewYear = next[0];
    this.viewMonth = next[1];
  }

  private jumpToCurrentMonth(): void {
    const now = new Date();
    this.viewYear = now.getFullYear();
    this.viewMonth = now.getMonth() + 1;
  }

  private adjustHour(delta: number): void {
    this.draftHour = stepHour(this.draftHour, delta);
    this.hourInputText = padTwo(this.draftHour);
    this.draftError = '';
  }

  private adjustMinute(delta: number): void {
    this.draftMinute = stepMinute(this.draftMinute, delta * 5);
    this.minuteInputText = padTwo(this.draftMinute);
    this.draftError = '';
  }

  private applyTimePreset(preset: TimePresetItem): void {
    this.draftHour = preset.hour;
    this.draftMinute = preset.minute;
    this.hourInputText = padTwo(preset.hour);
    this.minuteInputText = padTwo(preset.minute);
    this.draftError = '';
  }

  private confirmSelection(): void {
    const hourStr = this.hourInputText.trim();
    const minuteStr = this.minuteInputText.trim();
    if (hourStr.length === 0 || minuteStr.length === 0) {
      this.draftError = '请输入有效时间（00–23 时，00–59 分）';
      return;
    }
    const parsedHour = Number(hourStr);
    const parsedMinute = Number(minuteStr);
    if (!Number.isInteger(parsedHour) || parsedHour < 0 || parsedHour > 23 ||
      !Number.isInteger(parsedMinute) || parsedMinute < 0 || parsedMinute > 59) {
      this.draftError = '请输入有效时间（00–23 时，00–59 分）';
      return;
    }
    this.draftHour = parsedHour;
    this.draftMinute = parsedMinute;
    this.hourInputText = padTwo(parsedHour);
    this.minuteInputText = padTwo(parsedMinute);
    this.draftError = '';
    const composed = composeDateTimeString(
      this.selectedYear,
      this.selectedMonth,
      this.selectedDay,
      parsedHour,
      parsedMinute
    );
    this.onConfirm(composed);
  }

  @Builder
  quickDateButton(title: string, selected: boolean, onTap: () => void) {
    Button({ type: ButtonType.Capsule }) {
      Text(title)
        .fontSize(12)
        .fontWeight(selected ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(selected ? Color.White : textPrimary(this.dark))
    }
    .layoutWeight(1)
    .height(30)
    .borderWidth(this.immersive && !selected ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark, this.immersive))
    .backgroundColor(selected
      ? accentFill(this.dark)
      : subSurfaceBg(this.dark, this.immersive))
    .onClick(() => onTap())
  }

  build() {
    Column({ space: 8 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar'))
            .fontSize(15)
            .fontColor([this.valueText.trim().length > 0 ? accentPrimary(this.dark) : textSecondary(this.dark)])
          Text(this.label)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark))
          Text(this.valueText.trim().length > 0 ? this.valueText.trim() : '未设置')
            .fontSize(13.5)
            .fontWeight(this.valueText.trim().length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.valueText.trim().length > 0 ? textPrimary(this.dark) : textTertiary(this.dark))
            .layoutWeight(1)
            .textAlign(TextAlign.End)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(14)
            .fontColor([textSecondary(this.dark)])
        }
        .width('100%')
        .padding({ left: 12, right: 12 })
      }
      .width('100%')
      .height(44)
      .borderRadius(TodoRadius.lg)
      .borderWidth(this.expanded ? 1 : 0.5)
      .borderColor(this.expanded ? accentPrimary(this.dark) : borderHairline(this.dark))
      .backgroundColor(this.dark ? '#1C2436' : '#F2F4F8')
      .accessibilityText(this.label)
      .onClick(() => {
        if (!this.expanded) {
          this.initDraftFromValue();
        }
        this.onToggleExpand();
      })

      if (this.expanded) {
        Column({ space: 10 }) {
          // 1. 顶部 4 列等宽快捷日期行
          Row({ space: 6 }) {
            this.quickDateButton('今天', this.isQuickDateSelected(0), () => this.applyQuickDate(0))
            this.quickDateButton('明天', this.isQuickDateSelected(1), () => this.applyQuickDate(1))
            this.quickDateButton('下周', this.isQuickDateSelected(7), () => this.applyQuickDate(7))
            this.quickDateButton('无日期', false, () => {
              this.draftError = '';
              this.onConfirm('');
            })
          }
          .width('100%')

          // 2. 紧凑月份导航栏
          Row({ space: 8 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(13)
                .fontColor([textPrimary(this.dark)])
            }
            .width(28)
            .height(28)
            .backgroundColor(controlBg(this.dark, this.immersive))
            .accessibilityText('上个月')
            .onClick(() => this.shiftMonth(-1))

            Button({ type: ButtonType.Capsule }) {
              Text(`${this.viewYear}年${this.viewMonth}月`)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark))
            }
            .layoutWeight(1)
            .height(28)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.jumpToCurrentMonth())

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([textPrimary(this.dark)])
            }
            .width(28)
            .height(28)
            .backgroundColor(controlBg(this.dark, this.immersive))
            .accessibilityText('下个月')
            .onClick(() => this.shiftMonth(1))
          }
          .width('100%')

          // 3. 星期标题行 + 7×6 紧凑日历网格
          Column({ space: 3 }) {
            Row({ space: 2 }) {
              ForEach(WEEKDAY_LABELS, (weekday: string) => {
                Text(weekday)
                  .layoutWeight(1)
                  .height(20)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textTertiary(this.dark))
                  .textAlign(TextAlign.Center)
              }, (weekday: string) => weekday)
            }
            .width('100%')

            ForEach(this.calendarRows(), (row: CalendarDayCell[], rowIdx: number) => {
              Row({ space: 2 }) {
                ForEach(row, (cell: CalendarDayCell) => {
                  Button({ type: ButtonType.Normal }) {
                    Text(`${cell.day}`)
                      .fontSize(12)
                      .fontWeight(this.isCellSelected(cell) || cell.isToday ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(this.isCellSelected(cell)
                        ? Color.White
                        : (cell.isToday ? accentPrimary(this.dark) : textPrimary(this.dark)))
                  }
                  .layoutWeight(1)
                  .height(30)
                  .borderRadius(8)
                  .borderWidth(cell.isToday && !this.isCellSelected(cell) ? 1 : 0)
                  .borderColor(accentPrimary(this.dark))
                  .backgroundColor(this.isCellSelected(cell)
                    ? accentFill(this.dark)
                    : (cell.isToday
                      ? softAccentGlassBg(this.dark, this.immersive)
                      : Color.Transparent))
                  .opacity(cell.inCurrentMonth || this.isCellSelected(cell) ? 1 : 0.38)
                  .onClick(() => {
                    this.selectedYear = cell.year;
                    this.selectedMonth = cell.month;
                    this.selectedDay = cell.day;
                    this.viewYear = cell.year;
                    this.viewMonth = cell.month;
                    this.draftError = '';
                  })
                }, (cell: CalendarDayCell) => cell.dateKey)
              }
              .width('100%')
            }, (_row: CalendarDayCell[], rowIdx: number) => `${this.viewYear}-${this.viewMonth}-${rowIdx}`)
          }
          .width('100%')

          // 4. 内联 24 小时制时间选择行
          Row({ space: 6 }) {
            Text('时间')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textSecondary(this.dark))
              .layoutWeight(1)

            Row({ space: 4 }) {
              Button('−', { type: ButtonType.Circle })
                .width(28)
                .height(28)
                .padding(0)
                .fontSize(14)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(controlBg(this.dark, this.immersive))
                .accessibilityText('减少小时')
                .onClick(() => this.adjustHour(-1))

              TextInput({ text: this.hourInputText })
                .width(42)
                .height(30)
                .padding({ left: 4, right: 4 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .textAlign(TextAlign.Center)
                .type(InputType.Number)
                .maxLength(2)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(subSurfaceBg(this.dark, this.immersive))
                .borderRadius(8)
                .onChange((val: string) => {
                  const digits = val.replace(/[^0-9]/g, '');
                  this.hourInputText = digits;
                  if (digits.length > 0) {
                    const n = Number(digits);
                    if (Number.isInteger(n) && n >= 0 && n <= 23) {
                      this.draftHour = n;
                      this.draftError = '';
                    }
                  }
                })

              Button('+', { type: ButtonType.Circle })
                .width(28)
                .height(28)
                .padding(0)
                .fontSize(14)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(controlBg(this.dark, this.immersive))
                .accessibilityText('增加小时')
                .onClick(() => this.adjustHour(1))
            }

            Text(':')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(textSecondary(this.dark))

            Row({ space: 4 }) {
              Button('−', { type: ButtonType.Circle })
                .width(28)
                .height(28)
                .padding(0)
                .fontSize(14)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(controlBg(this.dark, this.immersive))
                .accessibilityText('减少分钟')
                .onClick(() => this.adjustMinute(-1))

              TextInput({ text: this.minuteInputText })
                .width(42)
                .height(30)
                .padding({ left: 4, right: 4 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .textAlign(TextAlign.Center)
                .type(InputType.Number)
                .maxLength(2)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(subSurfaceBg(this.dark, this.immersive))
                .borderRadius(8)
                .onChange((val: string) => {
                  const digits = val.replace(/[^0-9]/g, '');
                  this.minuteInputText = digits;
                  if (digits.length > 0) {
                    const n = Number(digits);
                    if (Number.isInteger(n) && n >= 0 && n <= 59) {
                      this.draftMinute = n;
                      this.draftError = '';
                    }
                  }
                })

              Button('+', { type: ButtonType.Circle })
                .width(28)
                .height(28)
                .padding(0)
                .fontSize(14)
                .fontColor(textPrimary(this.dark))
                .backgroundColor(controlBg(this.dark, this.immersive))
                .accessibilityText('增加分钟')
                .onClick(() => this.adjustMinute(1))
            }
          }
          .width('100%')

          // 5. 4 列等宽快捷时间预设行
          Row({ space: 6 }) {
            ForEach(COMPACT_TIME_PRESETS, (preset: TimePresetItem) => {
              Button({ type: ButtonType.Capsule }) {
                Text(preset.label)
                  .fontSize(12)
                  .fontWeight(this.draftHour === preset.hour && this.draftMinute === preset.minute
                    ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.draftHour === preset.hour && this.draftMinute === preset.minute
                    ? accentPrimary(this.dark) : textSecondary(this.dark))
              }
              .layoutWeight(1)
              .height(28)
              .borderWidth(this.draftHour === preset.hour && this.draftMinute === preset.minute ? 1 : 0)
              .borderColor(accentPrimary(this.dark))
              .backgroundColor(this.draftHour === preset.hour && this.draftMinute === preset.minute
                ? softAccentGlassBg(this.dark, this.immersive)
                : subSurfaceBg(this.dark, this.immersive))
              .onClick(() => this.applyTimePreset(preset))
            }, (preset: TimePresetItem) => preset.label)
          }
          .width('100%')

          if (this.draftError.length > 0) {
            Text(this.draftError)
              .fontSize(11.5)
              .fontColor(overduePrimary(this.dark))
              .width('100%')
          }

          // 6. 底部居中按钮行
          Row({ space: 10 }) {
            Button('清除', { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(34)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(textSecondary(this.dark))
              .borderWidth(this.immersive ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark, this.immersive))
              .backgroundColor(controlBg(this.dark, this.immersive))
              .onClick(() => {
                this.draftError = '';
                this.onConfirm('');
              })

            Button('确定', { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(34)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark))
              .onClick(() => this.confirmSelection())
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .borderRadius(TodoRadius.lg)
        .borderWidth(this.immersive ? 0.75 : 0.75)
        .borderColor(this.immersive
          ? glassHighlightColor(this.dark, true)
          : borderHairline(this.dark))
        .backgroundColor(cardBg(this.dark, this.immersive))
        .backgroundBlurStyle(cardBlur(this.immersive), glassBlurOptions(this.dark))
      }
    }
    .width('100%')
  }
}
