import { AppStore } from '../viewmodel/AppStore';
import { ManualTodoDraft, TodoItem, TodoPriority } from '../model/TodoItem';
import { parseLocalDateTime, toInputDateTime } from '../common/DateUtils';
import { TodoColors } from './Theme';
import { dialogMaterial, glassColor, glassMaterial } from './Glass';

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

  aboutToAppear(): void {
    if (this.existing) {
      this.title = this.existing.title;
      this.hasDue = this.existing.dueAt !== null;
      this.dueText = toInputDateTime(this.existing.dueAt);
      this.hasReminder = this.existing.remindAt !== null;
      this.remindText = toInputDateTime(this.existing.remindAt);
      this.priorityIndex = this.existing.priority === TodoPriority.High ? 1 : this.existing.priority === TodoPriority.Low ? 2 : 0;
      this.tags = this.existing.tags.join(', ');
      this.note = this.existing.note;
    } else {
      const tomorrow = new Date();
      tomorrow.setDate(tomorrow.getDate() + 1);
      tomorrow.setHours(18, 0, 0, 0);
      this.dueText = toInputDateTime(tomorrow.getTime());
    }
  }

  @Builder
  label(value: string) {
    Text(value)
      .fontSize(12)
      .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
      .width('100%')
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
          Text(this.existing ? '编辑待办' : '新建待办')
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
        .padding({ bottom: 12 })

        Scroll() {
          Column({ space: 10 }) {
            this.label('标题')
            TextInput({ text: this.title, placeholder: '例如：打印实验报告' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(14)
              .maxLength(200)
              .onChange((value: string) => this.title = value)
            Row({ space: 8 }) {
              Text('截止时间')
                .fontSize(12)
                .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.hasDue })
                .selectedColor(TodoColors.accent)
                .onChange((value: boolean) => this.hasDue = value)
            }
            .width('100%')
            .height(32)
            if (this.hasDue) {
              TextInput({ text: this.dueText, placeholder: 'YYYY-MM-DD HH:mm' })
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
                .fontSize(13)
                .onChange((value: string) => this.dueText = value)
            }
            Row({ space: 8 }) {
              Text('显式提醒时间')
                .fontSize(12)
                .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.hasReminder })
                .selectedColor(TodoColors.accent)
                .onChange((value: boolean) => this.hasReminder = value)
            }
            .width('100%')
            .height(32)
            if (this.hasReminder) {
              TextInput({ text: this.remindText, placeholder: 'YYYY-MM-DD HH:mm' })
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
                .fontSize(13)
                .onChange((value: string) => this.remindText = value)
            }
            this.label('优先级')
            Select([{ value: '普通' }, { value: '高' }, { value: '低' }])
              .value(['普通', '高', '低'][this.priorityIndex])
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
              .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
              .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
              .width('100%')
              .onSelect((index: number) => this.priorityIndex = index)
            this.label('标签（用逗号分隔，最多 8 个）')
            TextInput({ text: this.tags, placeholder: '实验, 本周' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(13)
              .onChange((value: string) => this.tags = value)
            this.label('备注')
            TextArea({ text: this.note, placeholder: '备注（可选）' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(13)
              .height(90)
              .onChange((value: string) => this.note = value)
            if (this.error.length > 0) {
              Text(this.error)
                .fontSize(12)
                .fontColor(TodoColors.overdue)
                .width('100%')
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')

        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .backgroundColor(glassColor(this.store.isDark()))
            .borderRadius(12)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => this.onClose())
          Button('保存')
            .layoutWeight(1)
            .fontColor(Color.White)
            .backgroundColor(TodoColors.accent)
            .borderRadius(12)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => this.save())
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

  private save(): void {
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
    draft.priority = this.priorityIndex === 1 ? TodoPriority.High : this.priorityIndex === 2 ? TodoPriority.Low : TodoPriority.Normal;
    draft.tags = this.tags.split(/[,，;；]/);
    draft.note = this.note;
    this.store.saveManualTodo(draft, this.existing).then((message: string) => {
      if (message.length > 0) {
        this.error = message;
      } else {
        this.onClose();
      }
    });
  }
}
