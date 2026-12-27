import { LengthMetrics } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import {
  defaultPeriods,
  formatWeekdaySelection,
  formatWeekSelection,
  parseWeekdaySelection,
  parseWeekSelection,
  PeriodSlot
} from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import { formatClockTime, parseClockTime } from '../service/TimeIntervalHelper';
import {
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

const WEEK_ROWS: number[][] = [
  [1, 2, 3, 4, 5],
  [6, 7, 8, 9, 10],
  [11, 12, 13, 14, 15],
  [16, 17, 18, 19, 20]
];

const WEEKDAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];
const WEEKDAY_VALUES: number[] = [1, 2, 3, 4, 5, 6, 7];

@Component
export struct PeriodsEditor {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  @State private slots: PeriodSlot[] = [];
  @State private selectedWeeks: number[] = [];
  @State private selectedWeekdays: number[] = [];
  @State private conditionsExpanded: boolean = false;
  @State private error: string = '';
  @State private revision: number = 0;

  aboutToAppear(): void {
    this.slots = this.store.schedule.periods.map((slot: PeriodSlot) => PeriodSlot.from(slot));
    const profiles = this.store.schedule.periodSchedules;
    const primary = Array.isArray(profiles) && profiles.length > 0 ? profiles[0] : null;
    this.selectedWeeks = parseWeekSelection(primary ? primary.activeWeeks : '');
    this.selectedWeekdays = parseWeekdaySelection(primary ? primary.activeWeekdays : '');
    if (primary !== null && (primary.activeWeeks.trim().length > 0 || primary.activeWeekdays.trim().length > 0)) {
      this.conditionsExpanded = true;
    }
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private inputBg(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private neutralBtnBg(): string {
    return this.immersive() ? controlBg(this.dark(), true) : subSurfaceBg(this.dark(), false);
  }

  private neutralBtnBorder(): string {
    return this.immersive() ? glassHighlightColor(this.dark(), true) : borderHairline(this.dark());
  }

  private cloneSlots(): PeriodSlot[] {
    return this.slots.map((slot: PeriodSlot) => PeriodSlot.from(slot));
  }

  private setTime(index: number, isStart: boolean, value: string): void {
    const next = this.cloneSlots();
    if (isStart) {
      next[index].startTime = value.trim();
    } else {
      next[index].endTime = value.trim();
    }
    this.slots = next;
  }

  private toggleDisabled(index: number, disabled: boolean): void {
    const next = this.cloneSlots();
    if (disabled) {
      next[index].startTime = Timetable.DISABLED_TIME;
      next[index].endTime = Timetable.DISABLED_TIME;
    } else {
      const preset = defaultPeriods();
      const fallback = preset[index];
      next[index].startTime = fallback !== undefined ? fallback.startTime : '08:00';
      next[index].endTime = fallback !== undefined ? fallback.endTime : '08:45';
    }
    this.slots = next;
    this.revision++;
  }

  private appendSlot(): void {
    if (this.slots.length >= Timetable.MAX_PERIOD) {
      this.error = `最多 ${Timetable.MAX_PERIOD} 节`;
      return;
    }
    const next = this.cloneSlots();
    const preset = defaultPeriods();
    const source = preset[next.length];
    const slot = new PeriodSlot();
    slot.period = next.length + 1;
    slot.startTime = source !== undefined ? source.startTime : '08:00';
    slot.endTime = source !== undefined ? source.endTime : '08:45';
    next.push(slot);
    this.slots = next;
    this.error = '';
  }

  private removeSlot(): void {
    if (this.slots.length <= 1) {
      this.error = '至少保留 1 节';
      return;
    }
    const next = this.cloneSlots();
    next.pop();
    this.slots = next;
    this.error = '';
  }

  private restoreDefault(): void {
    this.slots = defaultPeriods();
    this.selectedWeeks = parseWeekSelection('');
    this.selectedWeekdays = parseWeekdaySelection('');
    this.revision++;
    this.error = '';
  }

  private toggleWeek(week: number): void {
    const exists = this.selectedWeeks.indexOf(week) >= 0;
    if (exists) {
      if (this.selectedWeeks.length <= 1) {
        return;
      }
      this.selectedWeeks = this.selectedWeeks.filter((w: number) => w !== week);
    } else {
      const next = this.selectedWeeks.concat([week]);
      next.sort((a: number, b: number) => a - b);
      this.selectedWeeks = next;
    }
  }

  private applyWeekPreset(preset: string): void {
    if (preset === 'all') {
      this.selectedWeeks = parseWeekSelection('');
    } else if (preset === 'first8') {
      this.selectedWeeks = parseWeekSelection('1-8');
    } else if (preset === 'next8') {
      this.selectedWeeks = parseWeekSelection('9-16');
    } else if (preset === 'odd') {
      this.selectedWeeks = parseWeekSelection('1-20单');
    } else if (preset === 'even') {
      this.selectedWeeks = parseWeekSelection('1-20双');
    }
  }

  private isWeekPresetActive(preset: string): boolean {
    const cur = formatWeekSelection(this.selectedWeeks);
    if (preset === 'all') return cur === '';
    if (preset === 'first8') return cur === '1-8';
    if (preset === 'next8') return cur === '9-16';
    if (preset === 'odd') return cur === formatWeekSelection(parseWeekSelection('1-20单'));
    if (preset === 'even') return cur === formatWeekSelection(parseWeekSelection('1-20双'));
    return false;
  }

  private toggleWeekday(day: number): void {
    const exists = this.selectedWeekdays.indexOf(day) >= 0;
    if (exists) {
      if (this.selectedWeekdays.length <= 1) {
        return;
      }
      this.selectedWeekdays = this.selectedWeekdays.filter((d: number) => d !== day);
    } else {
      const next = this.selectedWeekdays.concat([day]);
      next.sort((a: number, b: number) => a - b);
      this.selectedWeekdays = next;
    }
  }

  private applyWeekdayPreset(preset: string): void {
    if (preset === 'all') {
      this.selectedWeekdays = [1, 2, 3, 4, 5, 6, 7];
    } else if (preset === 'workdays') {
      this.selectedWeekdays = [1, 2, 3, 4, 5];
    } else if (preset === 'weekend') {
      this.selectedWeekdays = [6, 7];
    }
  }

  private isWeekdayPresetActive(preset: string): boolean {
    const cur = formatWeekdaySelection(this.selectedWeekdays);
    if (preset === 'all') return cur === '';
    if (preset === 'workdays') return cur === '1,2,3,4,5';
    if (preset === 'weekend') return cur === '6,7';
    return false;
  }

  private conditionSummary(): string {
    const weekStr = formatWeekSelection(this.selectedWeeks);
    const dayStr = formatWeekdaySelection(this.selectedWeekdays);
    const weekPart = weekStr.length === 0 ? '全部周' : `第 ${weekStr} 周`;
    let dayPart = '每天';
    if (dayStr === '1,2,3,4,5') {
      dayPart = '工作日';
    } else if (dayStr === '6,7') {
      dayPart = '周末';
    } else if (dayStr.length > 0) {
      dayPart = `周${dayStr.split(',').map((d: string) => WEEKDAY_LABELS[Number(d) - 1] ?? d).join('、')}`;
    }
    return `${weekPart} · ${dayPart}`;
  }

  private save(): void {
    const activeWeeks = formatWeekSelection(this.selectedWeeks);
    const activeWeekdays = formatWeekdaySelection(this.selectedWeekdays);
    this.store.savePeriods(this.slots, activeWeeks, activeWeekdays).then((message: string) => {
      if (message.length > 0) {
        this.error = message;
      } else {
        this.store.showToast('已保存节次时间表');
        this.onClose();
      }
    }).catch((error: Error) => {
      this.error = `保存失败：${error.message}`;
    });
  }

  @Builder
  presetChip(label: string, active: boolean, onTap: () => void) {
    Button(label, { type: ButtonType.Capsule })
      .height(28)
      .padding({ left: 11, right: 11 })
      .fontSize(11)
      .fontWeight(active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(active ? Color.White : textSecondary(this.dark()))
      .borderWidth(active ? 0 : 0.75)
      .borderColor(this.neutralBtnBorder())
      .backgroundColor(active ? accentFill(this.dark()) : this.neutralBtnBg())
      .onClick(() => onTap())
  }

  @Builder
  conditionsSection() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('生效条件（可选）')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.dark()))
          Text(this.conditionSummary())
            .fontSize(11)
            .fontColor(textTertiary(this.dark()))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.conditionsExpanded ? '收起' : '展开')
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
      }
      .width('100%')
      .onClick(() => {
        this.conditionsExpanded = !this.conditionsExpanded;
      })

      if (this.conditionsExpanded) {
        Column({ space: 8 }) {
          Text('启用周次')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark()))
            .width('100%')

          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            this.presetChip('全部周', this.isWeekPresetActive('all'), () => this.applyWeekPreset('all'))
            this.presetChip('1-8周', this.isWeekPresetActive('first8'), () => this.applyWeekPreset('first8'))
            this.presetChip('9-16周', this.isWeekPresetActive('next8'), () => this.applyWeekPreset('next8'))
            this.presetChip('单周', this.isWeekPresetActive('odd'), () => this.applyWeekPreset('odd'))
            this.presetChip('双周', this.isWeekPresetActive('even'), () => this.applyWeekPreset('even'))
          }
          .width('100%')

          Column({ space: 6 }) {
            ForEach(WEEK_ROWS, (row: number[]) => {
              Row({ space: 6 }) {
                ForEach(row, (week: number) => {
                  Button(`${week}`, { type: ButtonType.Capsule })
                    .layoutWeight(1)
                    .height(30)
                    .fontSize(11.5)
                    .fontWeight(this.selectedWeeks.indexOf(week) >= 0 ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.selectedWeeks.indexOf(week) >= 0 ? Color.White : textSecondary(this.dark()))
                    .borderWidth(this.selectedWeeks.indexOf(week) >= 0 ? 0 : 0.75)
                    .borderColor(this.neutralBtnBorder())
                    .backgroundColor(this.selectedWeeks.indexOf(week) >= 0
                      ? accentFill(this.dark()) : this.neutralBtnBg())
                    .onClick(() => this.toggleWeek(week))
                }, (week: number) => `w-${week}`)
              }
              .width('100%')
            }, (row: number[]) => `row-${row[0]}`)
          }
          .width('100%')

          Text('启用星期')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark()))
            .width('100%')
            .padding({ top: 4 })

          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            this.presetChip('每天', this.isWeekdayPresetActive('all'), () => this.applyWeekdayPreset('all'))
            this.presetChip('工作日', this.isWeekdayPresetActive('workdays'), () => this.applyWeekdayPreset('workdays'))
            this.presetChip('周末', this.isWeekdayPresetActive('weekend'), () => this.applyWeekdayPreset('weekend'))
          }
          .width('100%')

          Row({ space: 6 }) {
            ForEach(WEEKDAY_VALUES, (day: number, idx: number) => {
              Button(WEEKDAY_LABELS[idx], { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(32)
                .fontSize(12)
                .fontWeight(this.selectedWeekdays.indexOf(day) >= 0 ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.selectedWeekdays.indexOf(day) >= 0 ? Color.White : textSecondary(this.dark()))
                .borderWidth(this.selectedWeekdays.indexOf(day) >= 0 ? 0 : 0.75)
                .borderColor(this.neutralBtnBorder())
                .backgroundColor(this.selectedWeekdays.indexOf(day) >= 0
                  ? accentFill(this.dark()) : this.neutralBtnBg())
                .onClick(() => this.toggleWeekday(day))
            }, (day: number) => `day-${day}`)
          }
          .width('100%')
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .borderWidth(0.75)
    .borderColor(this.neutralBtnBorder())
    .borderRadius(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
  }

  @Builder
  periodTimeButton(index: number, isStart: boolean, timeText: string, disabled: boolean) {
    Button({ type: ButtonType.Capsule }) {
      Text(disabled ? '--:--' : timeText)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(disabled ? textTertiary(this.dark()) : textPrimary(this.dark()))
    }
    .layoutWeight(1)
    .height(34)
    .borderWidth(0.75)
    .borderColor(this.neutralBtnBorder())
    .backgroundColor(this.inputBg())
    .opacity(disabled ? 0.5 : 1)
    .enabled(!disabled)
    .onClick(() => {
      TimePickerDialog.show({
        selected: parseClockTime(timeText, 8, 0),
        useMilitaryTime: true,
        onAccept: (value: TimePickerResult) => {
          const hhmm = formatClockTime(value.hour ?? 8, value.minute ?? 0);
          this.setTime(index, isStart, hhmm);
          this.revision++;
        }
      });
    })
  }

  @Builder
  periodRow(slot: PeriodSlot, index: number) {
    Row({ space: 6 }) {
      Text(`${slot.period}`)
        .fontSize(11.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(textTertiary(this.dark()))
        .width(20)
      this.periodTimeButton(index, true, slot.startTime, Timetable.isPeriodDisabled(slot))
      Text('至')
        .fontSize(10.5)
        .fontColor(textTertiary(this.dark()))
      this.periodTimeButton(index, false, slot.endTime, Timetable.isPeriodDisabled(slot))
      Toggle({ type: ToggleType.Switch, isOn: !Timetable.isPeriodDisabled(slot) })
        .selectedColor(accentPrimary(this.dark()))
        .width(40)
        .height(24)
        .onChange((value: boolean) => this.toggleDisabled(index, !value))
    }
    .width('100%')
    .height(46)
    .padding({ left: 10, right: 8 })
    .borderWidth(0.75)
    .borderColor(this.neutralBtnBorder())
    .borderRadius(16)
    .backgroundColor(this.inputBg())
  }

  build() {
    Column() {
      Row() {
        Text('节次时间表')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([textTertiary(this.dark())])
        }
        .width(36)
        .height(36)
        .borderWidth(0.75)
        .borderColor(this.neutralBtnBorder())
        .backgroundColor(this.neutralBtnBg())
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('关闭')
        .accessibilityDescription('关闭')
        .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ bottom: 8 })

      Text('关闭开关即停用该节')
        .fontSize(11)
        .fontColor(textTertiary(this.dark()))
        .lineHeight(17)
        .width('100%')
        .margin({ bottom: 10 })

      Row({ space: 8 }) {
        Button('加一节', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(accentPrimary(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.neutralBtnBorder())
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .layoutWeight(1)
          .onClick(() => this.appendSlot())
        Button('删末节', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.neutralBtnBorder())
          .backgroundColor(this.neutralBtnBg())
          .layoutWeight(1)
          .onClick(() => this.removeSlot())
        Button('恢复默认', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.neutralBtnBorder())
          .backgroundColor(this.neutralBtnBg())
          .layoutWeight(1)
          .onClick(() => this.restoreDefault())
      }
      .width('100%')
      .margin({ bottom: 10 })

      Row({ space: 6 }) {
        Text('节')
          .fontSize(10.5)
          .fontColor(textTertiary(this.dark()))
          .width(20)
        Text('开始')
          .fontSize(10.5)
          .fontColor(textTertiary(this.dark()))
          .layoutWeight(1)
        Text('结束')
          .fontSize(10.5)
          .fontColor(textTertiary(this.dark()))
          .layoutWeight(1)
        Text('启用')
          .fontSize(10.5)
          .fontColor(textTertiary(this.dark()))
          .width(46)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ left: 10, right: 8, bottom: 4 })

      Scroll() {
        Column({ space: 8 }) {
          this.conditionsSection()
          Column({ space: 6 }) {
            ForEach(this.slots, (slot: PeriodSlot, index: number) => {
              this.periodRow(slot, index)
            }, (slot: PeriodSlot) => `${slot.period}-${this.revision}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
          }
          .width('100%')
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)

      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(12)
          .fontColor(overduePrimary(this.dark()))
          .width('100%')
          .margin({ top: 8 })
      }

      Row({ space: 10 }) {
        Blank()
        Button('取消', { type: ButtonType.Capsule })
          .height(42)
          .fontSize(14)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.neutralBtnBorder())
          .backgroundColor(this.neutralBtnBg())
          .padding({ left: 20, right: 20 })
          .onClick(() => this.onClose())
        Button('保存', { type: ButtonType.Capsule })
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.dark()))
          .padding({ left: 24, right: 24 })
          .onClick(() => this.save())
      }
      .width('100%')
      .padding({ top: 14 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 22 })
    .backgroundColor(Color.Transparent)
  }
}
