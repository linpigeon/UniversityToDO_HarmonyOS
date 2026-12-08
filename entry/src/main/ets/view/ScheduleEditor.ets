import { AppStore } from '../viewmodel/AppStore';
import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBlur,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  subSurfaceBg
} from './Glass';

@Component
export struct ScheduleEditor {
  @ObjectLink store: AppStore;
  existing: ScheduleItem | null = null;
  initialWeekday: number = 1;
  initialPeriod: number = 0;
  onClose: () => void = () => {};

  @State private item: ScheduleItem = new ScheduleItem();
  @State private error: string = '';
  @State private saving: boolean = false;
  @State private confirmDelete: boolean = false;

  aboutToAppear(): void {
    if (this.existing) {
      this.item = ScheduleItem.from(this.existing);
    } else {
      this.item.weekday = this.initialWeekday;
      const limit = this.store.schedule.periods.length > 0
        ? Math.min(this.store.schedule.periods.length, Timetable.MAX_PERIOD) : 1;
      const start = this.initialPeriod > 0 ? this.initialPeriod : 1;
      this.item.startPeriod = Math.min(start, limit);
      this.item.endPeriod = Math.min(this.item.startPeriod + 1, limit);
      const times = Timetable.resolveTime(this.item, this.store.schedule.periods);
      this.item.startTime = times[0];
      this.item.endTime = times[1];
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

  @Builder
  numberField(label: string, value: number, onChange: (value: number) => void) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(11)
        .fontColor(textTertiary(this.dark()))
      TextInput({ text: `${value}` })
        .fontColor(textPrimary(this.dark()))
        .placeholderColor(textTertiary(this.dark()))
        .fontSize(13)
        .height(40)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(16)
        .backgroundColor(this.inputBg())
        .type(InputType.Number)
        .onChange((text: string) => onChange(Number(text) || 0))
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text(this.existing ? '编辑课程' : '添加课程')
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
      .margin({ bottom: 14 })

      Scroll() {
        Column({ space: 12 }) {
          TextInput({ text: this.item.name, placeholder: '课程名' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .fontSize(14)
            .height(44)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(16)
            .backgroundColor(this.inputBg())
            .onChange((value: string) => {
              this.item.name = value;
              this.confirmDelete = false;
            })

          TextInput({ text: this.item.teacher, placeholder: '任课教师（可选）' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .fontSize(13)
            .height(42)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(16)
            .backgroundColor(this.inputBg())
            .onChange((value: string) => this.item.teacher = value)

          TextInput({ text: this.item.location, placeholder: '上课地点（可选）' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .fontSize(13)
            .height(42)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(16)
            .backgroundColor(this.inputBg())
            .onChange((value: string) => this.item.location = value)

          Row({ space: 10 }) {
            Text('星期')
              .fontSize(12)
              .fontColor(textSecondary(this.dark()))
            Select([
              { value: '周一' }, { value: '周二' }, { value: '周三' }, { value: '周四' },
              { value: '周五' }, { value: '周六' }, { value: '周日' }
            ])
              .selected(Math.max(0, Math.min(6, this.item.weekday - 1)))
              .value(['周一', '周二', '周三', '周四', '周五', '周六', '周日'][Math.max(0, Math.min(6, this.item.weekday - 1))])
              .fontColor(textPrimary(this.dark()))
              .selectedOptionFontColor(accentPrimary(this.dark()))
              .optionFontColor(textPrimary(this.dark()))
              .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
              .menuBackgroundBlurStyle(cardBlur(this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(16)
              .backgroundColor(this.inputBg())
              .layoutWeight(1)
              .onSelect((index: number) => this.item.weekday = index + 1)
          }
          .width('100%')

          Row({ space: 8 }) {
            this.numberField('起始节', this.item.startPeriod, (value: number) => {
              this.item.startPeriod = value;
              const period = this.store.schedule.periods.find((slot: PeriodSlot) => slot.period === value);
              if (period) {
                this.item.startTime = period.startTime;
              }
            })
            this.numberField('结束节', this.item.endPeriod, (value: number) => {
              this.item.endPeriod = value;
              const period = this.store.schedule.periods.find((slot: PeriodSlot) => slot.period === value);
              if (period) {
                this.item.endTime = period.endTime;
              }
            })
          }
          .width('100%')

          Row({ space: 8 }) {
            this.numberField('起始周', this.item.startWeek, (value: number) => this.item.startWeek = value)
            this.numberField('结束周', this.item.endWeek, (value: number) => this.item.endWeek = value)
          }
          .width('100%')

          Row() {
            Text('单双周')
              .fontSize(12)
              .fontColor(textSecondary(this.dark()))
            Blank()
            Select([{ value: '每周' }, { value: '单周' }, { value: '双周' }])
              .selected(this.item.weekParity)
              .value(['每周', '单周', '双周'][this.item.weekParity])
              .fontColor(textPrimary(this.dark()))
              .selectedOptionFontColor(accentPrimary(this.dark()))
              .optionFontColor(textPrimary(this.dark()))
              .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
              .menuBackgroundBlurStyle(cardBlur(this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(16)
              .backgroundColor(this.inputBg())
              .onSelect((index: number) => this.item.weekParity = index as WeekParity)
          }
          .width('100%')

          Column({ space: 4 }) {
            Text('上课时间')
              .fontSize(11)
              .fontColor(textTertiary(this.dark()))
              .width('100%')
            Text(Timetable.resolveTime(this.item, this.store.schedule.periods).join(' - '))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
              .width('100%')
            Text('时间由节次时间表推导，可在课表页右上角的“节次时间表”中统一调整。')
              .fontSize(10.5)
              .fontColor(textTertiary(this.dark()))
              .lineHeight(15)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .borderRadius(16)
          .backgroundColor(this.inputBg())
          .alignItems(HorizontalAlign.Start)

          if (this.error.length > 0) {
            Text(this.error)
              .fontSize(12)
              .fontColor(overduePrimary(this.dark()))
              .width('100%')
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)

      Row({ space: 10 }) {
        if (this.existing) {
          Button(this.confirmDelete ? '确认删除？' : '删除', { type: ButtonType.Capsule })
            .enabled(!this.saving)
            .height(42)
            .fontSize(13.5)
            .fontWeight(this.confirmDelete ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(overduePrimary(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(this.confirmDelete
              ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
              : controlBg(this.dark(), this.immersive()))
            .padding({ left: 14, right: 14 })
            .onClick(() => {
              if (!this.confirmDelete) {
                this.confirmDelete = true;
              } else {
                this.remove();
              }
            })
        }
        Blank()
        Button('取消', { type: ButtonType.Capsule })
          .enabled(!this.saving)
          .height(42)
          .fontSize(14)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .padding({ left: 20, right: 20 })
          .onClick(() => this.onClose())
        Button(this.saving ? '保存中…' : '保存', { type: ButtonType.Capsule })
          .enabled(!this.saving)
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.dark()))
          .padding({ left: 24, right: 24 })
          .onClick(() => { this.save(); })
      }
      .width('100%')
      .padding({ top: 14 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 22 })
    .backgroundColor(Color.Transparent)
  }

  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const isEdit = this.existing !== null;
      const message = await this.store.saveScheduleItem(this.item);
      if (message.length > 0) {
        this.error = message;
      } else {
        this.store.showToast(isEdit ? '已更新课程' : '已添加课程');
        this.onClose();
      }
    } catch (err) {
      this.error = `保存失败：${(err as Error).message}`;
    } finally {
      this.saving = false;
    }
  }

  private async remove(): Promise<void> {
    if (this.saving || !this.existing) {
      return;
    }
    this.saving = true;
    try {
      await this.store.deleteScheduleItem(this.existing);
      this.store.showToast('已删除课程');
      this.onClose();
    } catch (err) {
      this.error = `删除失败：${(err as Error).message}`;
    } finally {
      this.saving = false;
    }
  }
}
