import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoPriority, TodoStatus } from '../model/TodoItem';
import { formatFullDateTime, remainingText } from '../common/DateUtils';
import { TodoColors } from './Theme';

@Component
export struct TodoDetailView {
  @ObjectLink store: AppStore;
  item: TodoItem = new TodoItem();
  showBack: boolean = false;
  onEdit: (item: TodoItem) => void = () => {};

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
  }

  private isCompleted(): boolean {
    return this.item.status === TodoStatus.Completed || this.store.isDone(this.item);
  }

  @Builder
  field(label: string, value: string) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(11)
        .fontColor(TodoColors.tertiary)
      Text(value)
        .fontSize(14)
        .fontColor(this.textColor())
        .width('100%')
        .lineHeight(21)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        if (this.showBack) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(16)
                .fontColor([this.textColor()])
              Text('返回')
                .fontSize(12)
                .fontColor(this.textColor())
            }
            .padding({ left: 4, right: 8 })
            .height(32)
          }
          .backgroundColor(Color.Transparent)
          .borderRadius(8)
          .accessibilityText('返回')
          .onClick(() => this.store.selectItem(null))
        }
        Blank()
        Text('事项详情')
          .fontSize(12)
          .fontColor(TodoColors.tertiary)
      }
      .width('100%')
      .padding(10)

      Scroll() {
        Column({ space: 20 }) {
          Column({ space: 8 }) {
            Text(this.item.kind === TodoKind.Custom ? '自建待办' : this.item.sourceText())
              .fontSize(12)
              .fontColor(TodoColors.accent)
            Text(this.item.title)
              .fontSize(22)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
              .width('100%')
              .lineHeight(30)
            if (this.item.subject.length > 0 || this.item.courseName.length > 0) {
              Text(this.item.subject || this.item.courseName)
                .fontSize(13)
                .fontColor(TodoColors.tertiary)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          if (this.item.kind !== TodoKind.Announcement) {
            this.field('截止时间', this.isCompleted()
              ? `${formatFullDateTime(this.item.effectiveDueAt())} · 已完成`
              : `${formatFullDateTime(this.item.effectiveDueAt())} · ${remainingText(this.item.effectiveDueAt(), Date.now())}`)
            this.field('提醒时间', formatFullDateTime(this.item.remindAt))
            this.field('完成状态', this.isCompleted() ? '已完成' : this.item.statusText())
          } else {
            this.field('发布时间', formatFullDateTime(this.item.publishedAt))
            this.field('阅读状态', this.store.isDone(this.item) ? '已读' : '未读')
          }

          if (this.item.progressText().length > 0) {
            this.field('作答进度', `${this.item.progressText()}${this.item.score !== null ? ` · 得分 ${this.item.score}` : ''}`)
          }
          if (this.item.kind === TodoKind.Custom) {
            this.field('优先级', this.item.priority === TodoPriority.High ? '高' : this.item.priority === TodoPriority.Low ? '低' : '普通')
          }
          if (this.item.tags.length > 0) {
            this.field('标签', this.item.tags.join(' · '))
          }
          if (this.item.note.length > 0) {
            this.field('备注', this.item.note)
          }

          Row({ space: 10 }) {
            Button(this.store.isStarred(this.item) ? '取消星标' : '添加星标')
              .fontSize(12)
              .fontColor(TodoColors.accent)
              .backgroundColor(this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
              .borderRadius(6)
              .layoutWeight(1)
              .onClick(() => this.store.toggleStar(this.item))
            if (this.item.kind !== TodoKind.Announcement) {
              Button(this.store.isInMyDay(this.item) ? '移出我的一天' : '加入我的一天')
                .fontSize(12)
                .fontColor(this.textColor())
                .backgroundColor(this.store.isDark() ? TodoColors.surfaceDark : TodoColors.surface)
                .border({ width: 1, color: this.store.isDark() ? TodoColors.borderDark : TodoColors.border })
                .borderRadius(6)
                .layoutWeight(1)
                .onClick(() => this.store.toggleMyDay(this.item))
            }
          }
          .width('100%')

          if (this.item.sourceUrl.length > 0) {
            Button('打开来源页面')
              .width('100%')
              .fontColor(Color.White)
              .backgroundColor(TodoColors.accent)
              .borderRadius(6)
              .onClick(() => this.store.openLink(this.item.sourceUrl))
          }
          if (this.item.kind === TodoKind.Custom) {
            Button('编辑待办')
              .width('100%')
              .fontColor(this.textColor())
              .backgroundColor(this.store.isDark() ? TodoColors.surfaceDark : TodoColors.surface)
              .border({ width: 1, color: this.store.isDark() ? TodoColors.borderDark : TodoColors.border })
              .onClick(() => this.onEdit(this.item))
            Button('删除待办')
              .width('100%')
              .fontColor(this.store.isDark() ? TodoColors.overdueDark : TodoColors.overdue)
              .backgroundColor(Color.Transparent)
              .onClick(() => this.store.deleteManualTodo(this.item))
          }
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 12, bottom: 32 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.store.isDark() ? TodoColors.surfaceDark : TodoColors.surface)
  }
}
