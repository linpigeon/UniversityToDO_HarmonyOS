import { AppStore } from '../viewmodel/AppStore';
import { ManualTodoDraft, TodoItem, TodoPriority } from '../model/TodoItem';
import { parseLocalDateTime, quickDueTime, toInputDateTime } from '../common/DateUtils';
import {
  TodoColors,
  TodoRadius,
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
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

@Component
export struct TodoEditor {
  @ObjectLink store: AppStore;
  existing: TodoItem | null = null;
  onClose: () => void = () => {};
  @State private title: string = '';
  @State private dueText: string = '';
  @State private remindText: string = '';
  @State private hasDue: boolean = true;
  @State private hasReminder: boolean = false;
  @State private priorityIndex: number = 0;
  @State private tags: string = '';
  @State private note: string = '';
  @State private error: string = '';
  @State private saving: boolean = false;

  aboutToAppear(): void {
    if (this.existing) {
      this.title = this.existing.title;
      this.hasDue = this.existing.dueAt !== null;
      this.dueText = toInputDateTime(this.existing.dueAt);
      this.hasReminder = this.existing.remindAt !== null;
      this.remindText = toInputDateTime(this.existing.remindAt);
      this.priorityIndex = this.existing.priority === TodoPriority.High ? 1
        : this.existing.priority === TodoPriority.Low ? 2 : 0;
      this.tags = this.existing.tags.join(', ');
      this.note = this.existing.note;
    } else {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      tomorrow.setHours(18, 0, 0, 0);
      this.dueText = toInputDateTime(tomorrow.getTime());
    }
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private subSurface(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private pickDate(reminder: boolean): void {
    const current = parseLocalDateTime(reminder ? this.remindText : this.dueText);
    const selected = new Date(current ?? Date.now());
    DatePickerDialog.show({
      selected: selected,
      onAccept: (value: DatePickerResult) => {
        selected.setFullYear(
          value.year ?? selected.getFullYear(),
          value.month ?? selected.getMonth(),
          value.day ?? selected.getDate()
        );
        if (reminder) {
          this.remindText = toInputDateTime(selected.getTime());
        } else {
          this.dueText = toInputDateTime(selected.getTime());
        }
      }
    });
  }

  private pickTime(reminder: boolean): void {
    const current = parseLocalDateTime(reminder ? this.remindText : this.dueText);
    const selected = new Date(current ?? Date.now());
    TimePickerDialog.show({
      selected: selected,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult) => {
        selected.setHours(value.hour, value.minute, 0, 0);
        if (reminder) {
          this.remindText = toInputDateTime(selected.getTime());
        } else {
          this.dueText = toInputDateTime(selected.getTime());
        }
      }
    });
  }

  @Builder
  sectionLabel(value: string) {
    Text(value)
      .fontSize(12.5)
      .fontWeight(FontWeight.Medium)
      .fontColor(textSecondary(this.store.isDark()))
      .width('100%')
  }

  @Builder
  quickChip(label: string, onTap: () => void, accent: boolean = false) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(12.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(accent ? accentPrimary(this.dark()) : textPrimary(this.dark()))
    }
    .layoutWeight(1)
    .height(34)
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .backgroundColor(accent ? softAccentGlassBg(this.dark(), this.immersive()) : this.subSurface())
    .onClick(() => onTap())
  }

  @Builder
  priorityChip(index: number, label: string) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(13)
        .fontWeight(this.priorityIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.priorityIndex === index
          ? (index === 1
            ? overduePrimary(this.dark())
            : accentPrimary(this.dark()))
          : textSecondary(this.dark()))
    }
    .layoutWeight(1)
    .height(36)
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .backgroundColor(this.priorityIndex === index
      ? (index === 1
        ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
        : softAccentGlassBg(this.dark(), this.immersive()))
      : this.subSurface())
    .onClick(() => { this.priorityIndex = index; })
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text(this.existing ? '编辑待办' : '新建待办')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([textSecondary(this.dark())])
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
      .padding({ bottom: 12 })

      Scroll() {
        Column({ space: 12 }) {
          this.sectionLabel('标题')
          TextInput({ text: this.title, placeholder: '例如：打印实验报告' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .backgroundColor(this.subSurface())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(TodoRadius.lg)
            .height(44)
            .padding({ left: 14, right: 14 })
            .fontSize(14)
            .maxLength(200)
            .onChange((value: string) => { this.title = value; })

          Row({ space: 8 }) {
            Text('截止时间')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(textSecondary(this.dark()))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.hasDue })
              .selectedColor(accentPrimary(this.dark()))
              .onChange((value: boolean) => { this.hasDue = value; })
          }
          .width('100%')
          .height(34)

          if (this.hasDue) {
            Row({ space: 8 }) {
              this.quickChip('今天', () => { this.dueText = quickDueTime(new Date(), 0); })
              this.quickChip('明天', () => { this.dueText = quickDueTime(new Date(), 1); })
              this.quickChip('一周后', () => { this.dueText = quickDueTime(new Date(), 7); })
            }
            .width('100%')

            Row({ space: 8 }) {
              this.quickChip('选择日期', () => this.pickDate(false), true)
              this.quickChip('选择时间', () => this.pickTime(false), true)
            }
            .width('100%')

            TextInput({ text: this.dueText, placeholder: 'YYYY-MM-DD HH:mm' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.subSurface())
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(TodoRadius.lg)
              .height(42)
              .padding({ left: 14, right: 14 })
              .fontSize(13)
              .onChange((value: string) => { this.dueText = value; })
          }

          Row({ space: 8 }) {
            Text('显式提醒时间')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(textSecondary(this.dark()))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.hasReminder })
              .selectedColor(accentPrimary(this.dark()))
              .onChange((value: boolean) => { this.hasReminder = value; })
          }
          .width('100%')
          .height(34)

          if (this.hasReminder) {
            Row({ space: 8 }) {
              this.quickChip('选择日期', () => this.pickDate(true), true)
              this.quickChip('选择时间', () => this.pickTime(true), true)
            }
            .width('100%')

            TextInput({ text: this.remindText, placeholder: 'YYYY-MM-DD HH:mm' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.subSurface())
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(TodoRadius.lg)
              .height(42)
              .padding({ left: 14, right: 14 })
              .fontSize(13)
              .onChange((value: string) => { this.remindText = value; })
          }

          this.sectionLabel('优先级')
          Row({ space: 8 }) {
            this.priorityChip(0, '普通')
            this.priorityChip(1, '高优先')
            this.priorityChip(2, '低')
          }
          .width('100%')

          this.sectionLabel('标签（用逗号分隔，最多 8 个）')
          TextInput({ text: this.tags, placeholder: '实验, 本周' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .backgroundColor(this.subSurface())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(TodoRadius.lg)
            .height(42)
            .padding({ left: 14, right: 14 })
            .fontSize(13)
            .onChange((value: string) => { this.tags = value; })

          this.sectionLabel('备注')
          TextArea({ text: this.note, placeholder: '备注（可选）' })
            .fontColor(textPrimary(this.dark()))
            .placeholderColor(textTertiary(this.dark()))
            .backgroundColor(this.subSurface())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(TodoRadius.lg)
            .padding(14)
            .fontSize(13)
            .height(88)
            .onChange((value: string) => { this.note = value; })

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
      .scrollBar(BarState.Off)

      Row({ space: 12 }) {
        Button('取消', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .onClick(() => this.onClose())

        Button(this.saving ? '保存中…' : '保存', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .enabled(!this.saving)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.store.isDark()))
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
    const draft = new ManualTodoDraft();
    draft.title = this.title;
    draft.dueAt = this.hasDue ? parseLocalDateTime(this.dueText) : null;
    draft.remindAt = this.hasReminder ? parseLocalDateTime(this.remindText) : null;
    if (this.hasDue && draft.dueAt === null) {
      this.error = '截止时间格式应为 YYYY-MM-DD HH:mm';
      return;
    }
    if (this.hasReminder && draft.remindAt === null) {
      this.error = '提醒时间格式应为 YYYY-MM-DD HH:mm';
      return;
    }
    draft.priority = this.priorityIndex === 1 ? TodoPriority.High
      : this.priorityIndex === 2 ? TodoPriority.Low : TodoPriority.Normal;
    draft.tags = this.tags.split(/[,，;；]/);
    draft.note = this.note;
    this.saving = true;
    try {
      const isEdit = this.existing !== null;
      const message = await this.store.saveManualTodo(draft, this.existing);
      if (message.length > 0) {
        this.error = message;
      } else {
        this.store.showToast(isEdit ? '已更新待办' : '已创建待办');
        this.onClose();
      }
    } catch (err) {
      this.error = `保存失败：${(err as Error).message}`;
    } finally {
      this.saving = false;
    }
  }
}
