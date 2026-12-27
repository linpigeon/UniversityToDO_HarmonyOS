import { AppStore } from '../viewmodel/AppStore';
import { ScheduleItem, WeekParity } from '../model/Schedule';
import { Timetable } from '../service/Timetable';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  borderHairline,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import { softAccentGlassBg } from './Glass';

const WEEKDAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];
const PARITY_LABELS: string[] = ['每周', '单周', '双周'];
const COURSE_COLOR_OPTIONS: string[] = [
  '#2563EB',
  '#0EA5E9',
  '#10B981',
  '#F59E0B',
  '#F97316',
  '#EF4444',
  '#8B5CF6'
];

@Component
export struct ScheduleEditor {
  @ObjectLink store: AppStore;
  existing: ScheduleItem | null = null;
  initialWeekday: number = 1;
  initialPeriod: number = 0;
  onClose: () => void = () => {};

  @State private name: string = '';
  @State private teacher: string = '';
  @State private location: string = '';
  @State private note: string = '';
  @State private weekday: number = 1;
  @State private startPeriod: number = 1;
  @State private endPeriod: number = 2;
  @State private startWeek: number = 1;
  @State private endWeek: number = 20;
  @State private weekParity: WeekParity = WeekParity.Every;
  @State private customColor: string = '';
  @State private error: string = '';
  @State private saving: boolean = false;
  @State private confirmDelete: boolean = false;

  aboutToAppear(): void {
    if (this.existing) {
      this.name = this.existing.name;
      this.teacher = this.existing.teacher;
      this.location = this.existing.location;
      this.note = this.existing.note;
      this.weekday = Math.max(1, Math.min(7, this.existing.weekday));
      this.startPeriod = this.existing.startPeriod;
      this.endPeriod = this.existing.endPeriod;
      this.startWeek = this.existing.startWeek;
      this.endWeek = this.existing.endWeek;
      this.weekParity = this.existing.weekParity;
      this.customColor = this.existing.customColor;
    } else {
      this.weekday = Math.max(1, Math.min(7, this.initialWeekday));
      const limit = this.store.schedule.periods.length > 0
        ? Math.min(this.store.schedule.periods.length, Timetable.MAX_PERIOD) : 1;
      const start = this.initialPeriod > 0 ? this.initialPeriod : 1;
      this.startPeriod = Math.min(start, limit);
      this.endPeriod = Math.min(this.startPeriod + 1, limit);
    }
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private editorCardBg(): string {
    return this.dark() ? '#E6171E2E' : '#FFFFFF';
  }

  private editorInputBg(): string {
    return this.dark() ? '#20293D' : '#F2F4F8';
  }

  private neutralBtnBg(): string {
    return this.dark() ? '#26FFFFFF' : '#E9EDF4';
  }

  private buildScheduleDraft(): ScheduleItem {
    const draft = this.existing ? ScheduleItem.from(this.existing) : new ScheduleItem();
    draft.name = this.name;
    draft.teacher = this.teacher;
    draft.location = this.location;
    draft.note = this.note;
    draft.weekday = this.weekday;
    draft.startPeriod = this.startPeriod;
    draft.endPeriod = this.endPeriod;
    draft.startWeek = this.startWeek;
    draft.endWeek = this.endWeek;
    draft.weekParity = this.weekParity;
    draft.customColor = this.customColor;
    const times = Timetable.resolveTime(draft, this.store.schedule.periods);
    draft.startTime = times[0];
    draft.endTime = times[1];
    return draft;
  }

  private resolvedTimeRange(): string {
    const times = Timetable.resolveTime(this.buildScheduleDraft(), this.store.schedule.periods);
    return `${times[0]} - ${times[1]}`;
  }

  private isSelectedColor(color: string): boolean {
    return this.customColor.trim().toUpperCase() === color;
  }

  private periodLabel(): string {
    if (this.startPeriod <= 0 || this.endPeriod <= 0) {
      return '请填写节次';
    }
    return this.startPeriod === this.endPeriod
      ? `第 ${this.startPeriod} 节`
      : `第 ${this.startPeriod}–${this.endPeriod} 节`;
  }

  @Builder
  sectionLabel(value: string) {
    Text(value)
      .fontSize(12.5)
      .fontWeight(FontWeight.Medium)
      .fontColor(textSecondary(this.dark()))
      .width('100%')
  }

  @Builder
  numberField(label: string, value: number, onChange: (value: number) => void) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(11.5)
        .fontColor(textSecondary(this.dark()))
      TextInput({ text: value > 0 ? `${value}` : '', placeholder: '1' })
        .fontColor(textPrimary(this.dark()))
        .placeholderColor(textTertiary(this.dark()))
        .fontSize(14)
        .height(40)
        .padding({ left: 12, right: 12 })
        .borderWidth(0.5)
        .borderColor(borderHairline(this.dark()))
        .borderRadius(TodoRadius.lg)
        .backgroundColor(this.editorInputBg())
        .type(InputType.Number)
        .onChange((text: string) => {
          const parsed = parseInt(text.trim(), 10);
          onChange(Number.isFinite(parsed) && parsed > 0 ? parsed : 0);
          this.error = '';
        })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text(this.existing ? '编辑课程' : '添加课程')
          .fontSize(19.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([textPrimary(this.dark())])
        }
        .width(34)
        .height(34)
        .borderWidth(0.5)
        .borderColor(borderHairline(this.dark()))
        .backgroundColor(this.neutralBtnBg())
        .accessibilityText('关闭')
        .accessibilityDescription('关闭')
        .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ bottom: 12 })

      Scroll() {
        Column({ space: 12 }) {
          // 卡片 1：课程信息
          Column({ space: 10 }) {
            this.sectionLabel('课程信息')
            TextInput({ text: this.name, placeholder: '课程名（必填）' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.editorInputBg())
              .borderRadius(TodoRadius.lg)
              .height(44)
              .padding({ left: 14, right: 14 })
              .fontSize(15)
              .onChange((value: string) => {
                this.name = value;
                this.confirmDelete = false;
                this.error = '';
              })

            Row({ space: 8 }) {
              TextInput({ text: this.teacher, placeholder: '教师（可选）' })
                .layoutWeight(1)
                .fontColor(textPrimary(this.dark()))
                .placeholderColor(textTertiary(this.dark()))
                .backgroundColor(this.editorInputBg())
                .borderRadius(TodoRadius.lg)
                .height(42)
                .padding({ left: 14, right: 14 })
                .fontSize(13.5)
                .onChange((value: string) => {
                  this.teacher = value;
                })

              TextInput({ text: this.location, placeholder: '地点（可选）' })
                .layoutWeight(1)
                .fontColor(textPrimary(this.dark()))
                .placeholderColor(textTertiary(this.dark()))
                .backgroundColor(this.editorInputBg())
                .borderRadius(TodoRadius.lg)
                .height(42)
                .padding({ left: 14, right: 14 })
                .fontSize(13.5)
                .onChange((value: string) => {
                  this.location = value;
                })
            }
            .width('100%')

            TextInput({ text: this.note, placeholder: '备注（可选）' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.editorInputBg())
              .borderRadius(TodoRadius.lg)
              .height(40)
              .padding({ left: 14, right: 14 })
              .fontSize(13)
              .onChange((value: string) => {
                this.note = value;
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius(TodoRadius.xl)
          .backgroundColor(this.editorCardBg())
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .shadow({ radius: 8, offsetY: 2, color: this.dark() ? '#22000000' : '#0A000000' })

          // 卡片 2：上课时间与周次
          Column({ space: 10 }) {
            this.sectionLabel('星期')
            Row({ space: 4 }) {
              ForEach(WEEKDAY_LABELS, (label: string, index: number) => {
                Button({ type: ButtonType.Capsule }) {
                  Text(label)
                    .fontSize(13)
                    .fontWeight(this.weekday === index + 1 ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.weekday === index + 1
                      ? Color.White
                      : textSecondary(this.dark()))
                }
                .layoutWeight(1)
                .height(34)
                .padding({ left: 0, right: 0 })
                .backgroundColor(this.weekday === index + 1
                  ? accentFill(this.dark())
                  : Color.Transparent)
                .onClick(() => {
                  this.weekday = index + 1;
                  this.error = '';
                })
              }, (label: string, index: number) => `weekday-${index}-${label}`)
            }
            .width('100%')
            .padding(4)
            .borderRadius(999)
            .backgroundColor(this.editorInputBg())

            Row({ space: 8 }) {
              this.numberField('起始节', this.startPeriod, (value: number) => {
                this.startPeriod = value;
              })
              this.numberField('结束节', this.endPeriod, (value: number) => {
                this.endPeriod = value;
              })
            }
            .width('100%')

            Row({ space: 8 }) {
              this.numberField('起始周', this.startWeek, (value: number) => {
                this.startWeek = value;
              })
              this.numberField('结束周', this.endWeek, (value: number) => {
                this.endWeek = value;
              })
            }
            .width('100%')

            this.sectionLabel('单双周')
            Row({ space: 4 }) {
              ForEach(PARITY_LABELS, (label: string, index: number) => {
                Button({ type: ButtonType.Capsule }) {
                  Text(label)
                    .fontSize(13)
                    .fontWeight(this.weekParity === index ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.weekParity === index
                      ? Color.White
                      : textSecondary(this.dark()))
                }
                .layoutWeight(1)
                .height(34)
                .padding({ left: 4, right: 4 })
                .backgroundColor(this.weekParity === index
                  ? accentFill(this.dark())
                  : Color.Transparent)
                .onClick(() => {
                  this.weekParity = index as WeekParity;
                })
              }, (label: string, index: number) => `parity-${index}-${label}`)
            }
            .width('100%')
            .padding(4)
            .borderRadius(999)
            .backgroundColor(this.editorInputBg())

            // 上课时间预览条
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.clock'))
                .fontSize(15)
                .fontColor([accentPrimary(this.dark())])
              Text(this.periodLabel())
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(textSecondary(this.dark()))
              Blank()
              Text(this.resolvedTimeRange())
                .fontSize(13.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(accentPrimary(this.dark()))
            }
            .width('100%')
            .height(40)
            .padding({ left: 14, right: 14 })
            .borderRadius(999)
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          }
          .width('100%')
          .padding(14)
          .borderRadius(TodoRadius.xl)
          .backgroundColor(this.editorCardBg())
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .shadow({ radius: 8, offsetY: 2, color: this.dark() ? '#22000000' : '#0A000000' })

          // 卡片 3：课程配色（可选）
          Column({ space: 10 }) {
            this.sectionLabel('课程配色（可选）')
            Row({ space: 6 }) {
              Button({ type: ButtonType.Capsule }) {
                Text('自动')
                  .fontSize(12)
                  .fontWeight(this.customColor.length === 0 ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.customColor.length === 0
                    ? Color.White
                    : textSecondary(this.dark()))
              }
              .height(28)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.customColor.length === 0
                ? accentFill(this.dark())
                : this.editorInputBg())
              .onClick(() => {
                this.customColor = '';
              })

              Row({ space: 6 }) {
                ForEach(COURSE_COLOR_OPTIONS, (color: string) => {
                  Stack({ alignContent: Alignment.Center }) {
                    Stack({ alignContent: Alignment.Center }) {
                      if (this.isSelectedColor(color)) {
                        SymbolGlyph($r('sys.symbol.checkmark'))
                          .fontSize(11)
                          .fontWeight(FontWeight.Bold)
                          .fontColor([Color.White])
                      }
                    }
                    .width(22)
                    .height(22)
                    .borderRadius(11)
                    .backgroundColor(color)
                  }
                  .width(28)
                  .height(28)
                  .borderRadius(14)
                  .borderWidth(this.isSelectedColor(color) ? 1.5 : 0)
                  .borderColor(this.isSelectedColor(color)
                    ? (this.dark() ? Color.White : accentPrimary(false))
                    : Color.Transparent)
                  .onClick(() => {
                    this.customColor = color;
                  })
                }, (color: string) => color)
              }
              .layoutWeight(1)
              .justifyContent(FlexAlign.SpaceBetween)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(14)
          .borderRadius(TodoRadius.xl)
          .backgroundColor(this.editorCardBg())
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .shadow({ radius: 8, offsetY: 2, color: this.dark() ? '#22000000' : '#0A000000' })

          if (this.error.length > 0) {
            Text(this.error)
              .fontSize(12)
              .fontColor(overduePrimary(this.dark()))
              .width('100%')
          }
        }
        .width('100%')
        .padding({ bottom: 8 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)

      Divider()
        .strokeWidth(0.5)
        .color(borderHairline(this.dark()))
        .opacity(0.6)

      Row({ space: 10 }) {
        if (this.existing) {
          Button(this.confirmDelete ? '确认删除' : '删除', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(overduePrimary(this.dark()))
            .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
            .padding({ left: 8, right: 8 })
            .enabled(!this.saving)
            .onClick(() => {
              if (!this.confirmDelete) {
                this.confirmDelete = true;
              } else {
                this.remove();
              }
            })
        }

        Button('取消', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .backgroundColor(this.neutralBtnBg())
          .enabled(!this.saving)
          .onClick(() => this.onClose())

        Button(this.saving ? '保存中…' : '保存', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.dark()))
          .shadow({
            radius: 10,
            color: this.dark() ? '#401B5AE0' : '#33084AD4',
            offsetY: 3
          })
          .enabled(!this.saving)
          .onClick(() => { this.save(); })
      }
      .width('100%')
      .padding({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 20 })
    .backgroundColor(Color.Transparent)
  }

  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const isEdit = this.existing !== null;
      const draft = this.buildScheduleDraft();
      const message = await this.store.saveScheduleItem(draft);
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
