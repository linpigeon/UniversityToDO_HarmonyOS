import { AppStore } from '../viewmodel/AppStore';
import { PeriodSlot, ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import { TodoColors } from './Theme';
import { dialogMaterial, glassColor, glassMaterial } from './Glass';

@Component
export struct ScheduleEditor {
  @ObjectLink store: AppStore;
  existing: ScheduleItem | null = null;
  initialWeekday: number = 1;
  initialPeriod: number = 0;
  onClose: () => void = () => {};
  @State private item: ScheduleItem = new ScheduleItem();
  @State private error: string = '';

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

  @Builder
  numberField(label: string, value: number, onChange: (value: number) => void) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(11)
        .fontColor(TodoColors.tertiary)
      TextInput({ text: `${value}` })
        .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
        .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
        .fontSize(13)
        .type(InputType.Number)
        .onChange((text: string) => onChange(Number(text) || 0))
    }
    .layoutWeight(1)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => this.onClose())
      Column() {
        Text(this.existing ? '编辑课程' : '添加课程')
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
          .width('100%')
          .margin({ bottom: 16 })
        Scroll() {
          Column({ space: 12 }) {
            TextInput({ text: this.item.name, placeholder: '课程名' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(14)
              .onChange((value: string) => this.item.name = value)
            TextInput({ text: this.item.teacher, placeholder: '任课教师（可选）' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(13)
              .onChange((value: string) => this.item.teacher = value)
            TextInput({ text: this.item.location, placeholder: '上课地点（可选）' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(13)
              .onChange((value: string) => this.item.location = value)
            Row({ space: 10 }) {
              Text('星期')
                .fontSize(12)
                .fontColor(TodoColors.tertiary)
              Select([
                { value: '周一' }, { value: '周二' }, { value: '周三' }, { value: '周四' },
                { value: '周五' }, { value: '周六' }, { value: '周日' }
              ])
                .value(['周一', '周二', '周三', '周四', '周五', '周六', '周日'][this.item.weekday - 1])
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
                .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
                .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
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
                .fontColor(TodoColors.tertiary)
              Blank()
              Select([{ value: '每周' }, { value: '单周' }, { value: '双周' }])
                .value(['每周', '单周', '双周'][this.item.weekParity])
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
                .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
                .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
                .onSelect((index: number) => this.item.weekParity = index as WeekParity)
            }
            .width('100%')
            Column({ space: 3 }) {
              Text('上课时间')
                .fontSize(11)
                .fontColor(TodoColors.tertiary)
                .width('100%')
              Text(Timetable.resolveTime(this.item, this.store.schedule.periods).join(' - '))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .width('100%')
              Text('时间由节次时间表推导，可在课表页右上角的“节次时间表”中统一调整。')
                .fontSize(10)
                .fontColor(TodoColors.tertiary)
                .lineHeight(15)
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            if (this.error.length > 0) {
              Text(this.error)
                .fontSize(12)
                .fontColor(TodoColors.overdue)
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        Row({ space: 10 }) {
          if (this.existing) {
            Button('删除')
              .fontColor(TodoColors.overdue)
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                if (this.existing) {
                  this.store.deleteScheduleItem(this.existing);
                }
                this.onClose();
              })
          }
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
            .onClick(() => {
              this.store.saveScheduleItem(this.item).then((message: string) => {
                if (message.length > 0) {
                  this.error = message;
                } else {
                  this.onClose();
                }
              });
            })
        }
        .width('100%')
        .padding({ top: 14 })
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
