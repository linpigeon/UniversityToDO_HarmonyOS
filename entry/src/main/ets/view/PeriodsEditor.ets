import { AppStore } from '../viewmodel/AppStore';
import { defaultPeriods, PeriodSlot } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import { TodoColors } from './Theme';
import { dialogMaterial, glassColor, glassMaterial } from './Glass';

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
        this.onClose();
      }
    });
  }

  @Builder
  periodRow(slot: PeriodSlot, index: number) {
    Row({ space: 6 }) {
      Text(`${slot.period}`)
        .fontSize(11)
        .fontColor(TodoColors.tertiary)
        .width(18)
      TextInput({ text: slot.startTime })
        .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
        .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
        .fontSize(12)
        .height(34)
        .layoutWeight(1)
        .enabled(slot.startTime !== Timetable.DISABLED_TIME)
        .onChange((value: string) => this.setTime(index, true, value))
      Text('至')
        .fontSize(10)
        .fontColor(TodoColors.tertiary)
      TextInput({ text: slot.endTime })
        .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
        .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
        .fontSize(12)
        .height(34)
        .layoutWeight(1)
        .enabled(slot.startTime !== Timetable.DISABLED_TIME)
        .onChange((value: string) => this.setTime(index, false, value))
      Toggle({ type: ToggleType.Switch, isOn: slot.startTime === Timetable.DISABLED_TIME })
        .selectedColor(TodoColors.accent)
        .width(40)
        .height(24)
        .onChange((value: boolean) => this.toggleDisabled(index, value))
    }
    .width('100%')
    .height(40)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => this.onClose())
      Column() {
        Row() {
          Text('节次时间表')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .layoutWeight(1)
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(17)
              .fontColor([TodoColors.tertiary])
          }
          .width(32)
          .height(32)
          .backgroundColor(Color.Transparent)
          .borderRadius(8)
          .accessibilityText('关闭')
          .accessibilityDescription('关闭')
          .onClick(() => this.onClose())
        }
        .width('100%')
        .padding({ bottom: 8 })

        Text('课表按节次显示，课程时间由这里推导。关闭开关即停用该节（00:00-00:00），停用节不显示也不参与时间重叠校验。')
          .fontSize(11)
          .fontColor(TodoColors.tertiary)
          .lineHeight(17)
          .width('100%')
          .margin({ bottom: 8 })

        Row({ space: 8 }) {
          Button('末尾加一节')
            .fontSize(11)
            .fontColor(TodoColors.accent)
            .backgroundColor(this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
            .borderRadius(6)
            .layoutWeight(1)
            .onClick(() => this.appendSlot())
          Button('删除最后一节')
            .fontSize(11)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
            .borderRadius(6)
            .layoutWeight(1)
            .onClick(() => this.removeSlot())
          Button('恢复默认')
            .fontSize(11)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
            .borderRadius(6)
            .layoutWeight(1)
            .onClick(() => this.restoreDefault())
        }
        .width('100%')
        .margin({ bottom: 8 })

        Row({ space: 6 }) {
          Text('节')
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .width(18)
          Text('开始')
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .layoutWeight(1)
          Text('结束')
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .layoutWeight(1)
          Text('停用')
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .width(46)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ bottom: 2 })

        Scroll() {
          Column({ space: 2 }) {
            ForEach(this.slots, (slot: PeriodSlot, index: number) => {
              this.periodRow(slot, index)
            }, (slot: PeriodSlot) => `${slot.period}-${this.revision}`)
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
            .fontColor(TodoColors.overdue)
            .width('100%')
            .margin({ top: 8 })
        }

        Row({ space: 10 }) {
          Blank()
          Button('取消')
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .backgroundColor(glassColor(this.store.isDark()))
            .borderRadius(12)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => this.onClose())
          Button('保存')
            .fontColor(Color.White)
            .backgroundColor(TodoColors.accent)
            .borderRadius(12)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => this.save())
        }
        .width('100%')
        .padding({ top: 12 })
      }
      .width('92%')
      .constraintSize({ maxWidth: 480, maxHeight: '88%' })
      .padding(24)
      .backgroundColor(glassColor(this.store.isDark()))
      .borderRadius(24)
      .systemMaterial(dialogMaterial(this.store.isDark()))
      .transition(TransitionEffect.OPACITY
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
        .combine(TransitionEffect.translate({ y: 16 }))
        .animation({ duration: 200, curve: Curve.Friction }))
    }
    .width('100%')
    .height('100%')
  }
}
