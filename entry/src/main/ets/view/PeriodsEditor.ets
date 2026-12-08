import { AppStore } from '../viewmodel/AppStore';
import { defaultPeriods, PeriodSlot } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import {
  accentFill,
  accentPrimary,
  overduePrimary,
  textPrimary,
  textTertiary
} from './Theme';
import {
  cardBlur,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

@Component
export struct PeriodsEditor {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  @State private slots: PeriodSlot[] = [];
  @State private error: string = '';
  @State private revision: number = 0;

  aboutToAppear(): void {
    this.slots = this.store.schedule.periods.map((slot: PeriodSlot) => PeriodSlot.from(slot));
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
    this.revision++;
    this.error = '';
  }

  private save(): void {
    this.store.savePeriods(this.slots).then((message: string) => {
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
  periodRow(slot: PeriodSlot, index: number) {
    Row({ space: 6 }) {
      Text(`${slot.period}`)
        .fontSize(11.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(textTertiary(this.dark()))
        .width(20)
      TextInput({ text: slot.startTime })
        .fontColor(textPrimary(this.dark()))
        .placeholderColor(textTertiary(this.dark()))
        .fontSize(12)
        .height(34)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(14)
        .backgroundColor(this.inputBg())
        .layoutWeight(1)
        .enabled(!Timetable.isPeriodDisabled(slot))
        .onChange((value: string) => this.setTime(index, true, value))
      Text('至')
        .fontSize(10.5)
        .fontColor(textTertiary(this.dark()))
      TextInput({ text: slot.endTime })
        .fontColor(textPrimary(this.dark()))
        .placeholderColor(textTertiary(this.dark()))
        .fontSize(12)
        .height(34)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(14)
        .backgroundColor(this.inputBg())
        .layoutWeight(1)
        .enabled(!Timetable.isPeriodDisabled(slot))
        .onChange((value: string) => this.setTime(index, false, value))
      Toggle({ type: ToggleType.Switch, isOn: !Timetable.isPeriodDisabled(slot) })
        .selectedColor(accentPrimary(this.dark()))
        .width(40)
        .height(24)
        .onChange((value: boolean) => this.toggleDisabled(index, !value))
    }
    .width('100%')
    .height(46)
    .padding({ left: 10, right: 8 })
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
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
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('关闭')
        .accessibilityDescription('关闭')
        .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ bottom: 8 })

      Text('课表按节次显示，课程时间由这里推导。关闭开关即停用该节（00:00-00:00），停用节不显示也不参与时间重叠校验。')
        .fontSize(11)
        .fontColor(textTertiary(this.dark()))
        .lineHeight(17)
        .width('100%')
        .margin({ bottom: 10 })

      Row({ space: 8 }) {
        Button('末尾加一节', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(accentPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .layoutWeight(1)
          .onClick(() => this.appendSlot())
        Button('删除最后一节', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .layoutWeight(1)
          .onClick(() => this.removeSlot())
        Button('恢复默认', { type: ButtonType.Capsule })
          .fontSize(11.5)
          .height(36)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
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
        Column({ space: 6 }) {
          ForEach(this.slots, (slot: PeriodSlot, index: number) => {
            this.periodRow(slot, index)
          }, (slot: PeriodSlot) => `${slot.period}-${this.revision}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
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
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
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
