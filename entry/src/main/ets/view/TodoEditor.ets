import { AppStore } from '../viewmodel/AppStore';
import { ManualTodoDraft, TodoItem, TodoPriority } from '../model/TodoItem';
import { parseLocalDateTime, toInputDateTime } from '../common/DateUtils';
import { CompactDateTimePicker } from './CompactDateTimePicker';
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
import {
  glassHighlightColor,
  softAccentGlassBg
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
  @State private activePicker: string = '';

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

  private editorCardBg(): string {
    return this.dark() ? '#E6171E2E' : '#FFFFFF';
  }

  private editorInputBg(): string {
    return this.dark() ? '#20293D' : '#F2F4F8';
  }

  private neutralBtnBg(): string {
    return this.dark() ? '#26FFFFFF' : '#E9EDF4';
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
  priorityChip(index: number, label: string) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(13)
        .fontWeight(this.priorityIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.priorityIndex === index
          ? (index === 1
            ? overduePrimary(this.dark())
            : (index === 0 ? accentPrimary(this.dark()) : textPrimary(this.dark())))
          : textSecondary(this.dark()))
    }
    .layoutWeight(1)
    .height(34)
    .borderWidth(this.priorityIndex === index && this.immersive() ? 0.5 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .backgroundColor(this.priorityIndex === index
      ? (index === 1
        ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
        : (index === 0
          ? softAccentGlassBg(this.dark(), this.immersive())
          : this.editorCardBg()))
      : Color.Transparent)
    .shadow(this.priorityIndex === index && index === 2
      ? { radius: 4, color: this.dark() ? '#24000000' : '#0E000000', offsetY: 1 }
      : { radius: 0, color: Color.Transparent })
    .onClick(() => { this.priorityIndex = index; })
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text(this.existing ? '编辑待办' : '新建待办')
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
          // 1. 内容卡：标题 + 备注
          Column({ space: 10 }) {
            this.sectionLabel('标题')
            TextInput({ text: this.title, placeholder: '例如：打印实验报告' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.editorInputBg())
              .borderRadius(TodoRadius.lg)
              .height(44)
              .padding({ left: 14, right: 14 })
              .fontSize(15)
              .maxLength(200)
              .onChange((value: string) => { this.title = value; })

            this.sectionLabel('备注')
            TextArea({ text: this.note, placeholder: '补充说明（可选）' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.editorInputBg())
              .borderRadius(TodoRadius.lg)
              .padding(14)
              .fontSize(13.5)
              .height(84)
              .onChange((value: string) => { this.note = value; })
          }
          .width('100%')
          .padding(14)
          .borderRadius(TodoRadius.xl)
          .backgroundColor(this.editorCardBg())
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .shadow({ radius: 8, offsetY: 2, color: this.dark() ? '#22000000' : '#0A000000' })

          // 2. 时间与提醒卡
          Column({ space: 10 }) {
            CompactDateTimePicker({
              label: '截止时间',
              valueText: this.hasDue ? this.dueText : '',
              defaultHour: 18,
              defaultMinute: 0,
              dark: this.dark(),
              immersive: this.immersive(),
              expanded: this.activePicker === 'due',
              onToggleExpand: () => {
                this.activePicker = this.activePicker === 'due' ? '' : 'due';
              },
              onConfirm: (nextText: string) => {
                const trimmed = nextText.trim();
                this.dueText = trimmed;
                this.hasDue = trimmed.length > 0;
                this.activePicker = '';
                this.error = '';
              }
            })

            CompactDateTimePicker({
              label: '提醒时间',
              valueText: this.hasReminder ? this.remindText : '',
              defaultHour: 9,
              defaultMinute: 0,
              dark: this.dark(),
              immersive: this.immersive(),
              expanded: this.activePicker === 'remind',
              onToggleExpand: () => {
                this.activePicker = this.activePicker === 'remind' ? '' : 'remind';
              },
              onConfirm: (nextText: string) => {
                const trimmed = nextText.trim();
                this.remindText = trimmed;
                this.hasReminder = trimmed.length > 0;
                this.activePicker = '';
                this.error = '';
              }
            })
          }
          .width('100%')
          .padding(14)
          .borderRadius(TodoRadius.xl)
          .backgroundColor(this.editorCardBg())
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .shadow({ radius: 8, offsetY: 2, color: this.dark() ? '#22000000' : '#0A000000' })

          // 3. 优先级与标签卡
          Column({ space: 10 }) {
            this.sectionLabel('优先级')
            Row({ space: 4 }) {
              this.priorityChip(0, '普通')
              this.priorityChip(1, '高')
              this.priorityChip(2, '低')
            }
            .width('100%')
            .padding(4)
            .borderRadius(999)
            .backgroundColor(this.editorInputBg())

            this.sectionLabel('标签')
            TextInput({ text: this.tags, placeholder: '逗号分隔，最多 8 个' })
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.editorInputBg())
              .borderRadius(TodoRadius.lg)
              .height(42)
              .padding({ left: 14, right: 14 })
              .fontSize(13)
              .onChange((value: string) => { this.tags = value; })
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

      Row({ space: 12 }) {
        Button('取消', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .borderWidth(0.5)
          .borderColor(borderHairline(this.dark()))
          .backgroundColor(this.neutralBtnBg())
          .onClick(() => this.onClose())

        Button(this.saving ? '保存中…' : '保存', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .enabled(!this.saving)
          .fontColor(Color.White)
          .backgroundColor(accentFill(this.store.isDark()))
          .shadow({
            radius: 10,
            color: this.dark() ? '#401B5AE0' : '#33084AD4',
            offsetY: 3
          })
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
