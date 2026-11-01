import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoStatus } from '../model/TodoItem';
import { formatDateTime, remainingText } from '../common/DateUtils';
import { TodoColors } from './Theme';
import { glassColor, glassMaterial } from './Glass';

@Component
export struct TodoRow {
  @ObjectLink store: AppStore;
  item: TodoItem = new TodoItem();
  selected: boolean = false;
  onOpen: (item: TodoItem) => void = () => {};

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
  }

  private secondaryColor(): string {
    return this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary;
  }

  private isSettled(): boolean {
    return this.item.status === TodoStatus.Completed || this.store.isDone(this.item);
  }

  private isCompleted(): boolean {
    return this.item.kind !== TodoKind.Announcement && this.isSettled();
  }

  build() {
    Row({ space: 11 }) {
      Stack() {
        Circle()
          .width(20)
          .height(20)
          .fill(this.store.isDone(this.item) ? TodoColors.accent : Color.Transparent)
          .stroke(this.store.isDone(this.item) ? TodoColors.accent : TodoColors.tertiary)
          .strokeWidth(1.4)
        if (this.store.isDone(this.item)) {
          Text('✓')
            .fontSize(13)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
        }
      }
      .width(24)
      .height(28)
      .onClick(() => {
        this.store.toggleDone(this.item);
      })

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.item.kind === TodoKind.Custom ? '自建待办' : (this.item.subject || this.item.courseName || this.item.sourceText()))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isSettled() ? TodoColors.tertiary : this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.store.isStarred(this.item)) {
            Text('★')
              .fontSize(13)
              .fontColor(TodoColors.accent)
          }
        }
        .width('100%')

        Text(this.item.title)
          .fontSize(12)
          .fontColor(this.secondaryColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 6 }) {
          Text(this.item.kind === TodoKind.Announcement ? '课程公告' : formatDateTime(this.item.effectiveDueAt()))
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
          if (this.item.kind !== TodoKind.Announcement && !this.isCompleted()) {
            Text('·')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
            Text(remainingText(this.item.effectiveDueAt(), Date.now()))
              .fontSize(11)
              .fontColor(this.item.isOverdue(Date.now())
                ? (this.store.isDark() ? TodoColors.overdueDark : TodoColors.overdue) : TodoColors.tertiary)
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 5 }) {
        if (this.item.progressText().length > 0) {
          Text(this.item.progressText())
            .fontSize(11)
            .fontColor(TodoColors.accent)
            .backgroundColor(this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
            .borderRadius(9)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        }
        if (this.isCompleted()) {
          Text('已完成')
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
        } else if (this.item.isOverdue(Date.now())) {
          Text('已逾期')
            .fontSize(11)
            .fontColor(this.store.isDark() ? TodoColors.overdueDark : TodoColors.overdue)
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.selected
      ? (this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
      : glassColor(this.store.isDark()))
    .borderRadius(14)
    .shadow({ radius: 8, color: this.store.isDark() ? '#16000000' : '#0D000000', offsetY: 2 })
    .systemMaterial(glassMaterial(this.store.isDark()))
    .onClick(() => this.onOpen(this.item))
  }
}
