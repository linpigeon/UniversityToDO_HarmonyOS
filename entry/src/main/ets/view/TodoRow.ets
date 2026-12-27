import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { formatDateTime, remainingText } from '../common/DateUtils';
import {
  AnnouncementBadgeColors,
  announcementCategoryColors,
  announcementCategoryToLabel,
  classifyAnnouncement
} from '../service/AnnouncementClassifier';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  overduePrimary,
  starColor,
  successFill,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import { cardBg, cardBlur, cardMaterial, glassBlurOptions, glassHighlightColor, softAccentGlassBg } from './Glass';

@Component
export struct TodoRow {
  @ObjectLink store: AppStore;
  @Prop item: TodoItem = new TodoItem();
  @Prop selected: boolean = false;
  onOpen: (item: TodoItem) => void = () => {};

  private isPlatformLocked(): boolean {
    return this.store.isPlatformCompleted(this.item);
  }

  private isCompleted(): boolean {
    return this.store.isEffectivelyCompleted(this.item);
  }

  private isSettled(): boolean {
    return this.item.kind === TodoKind.Announcement ? this.store.isDone(this.item) : this.isCompleted();
  }

  private badgeLabel(): string {
    switch (this.item.source()) {
      case TodoSource.Chaoxing:
        return '学习通';
      case TodoSource.Pigai:
        return '批改网';
      case TodoSource.Manual:
        return '自建';
      default:
        return '雨课堂';
    }
  }

  private badgeFg(dark: boolean): string {
    switch (this.item.source()) {
      case TodoSource.Chaoxing:
        return dark ? TodoColors.chaoxingFgDark : TodoColors.chaoxingFg;
      case TodoSource.Pigai:
        return dark ? TodoColors.pigaiFgDark : TodoColors.pigaiFg;
      case TodoSource.Manual:
        return dark ? TodoColors.manualFgDark : TodoColors.manualFg;
      default:
        return dark ? TodoColors.yktFgDark : TodoColors.yktFg;
    }
  }

  private badgeBg(dark: boolean): string {
    switch (this.item.source()) {
      case TodoSource.Chaoxing:
        return dark ? TodoColors.chaoxingBgDark : TodoColors.chaoxingBg;
      case TodoSource.Pigai:
        return dark ? TodoColors.pigaiBgDark : TodoColors.pigaiBg;
      case TodoSource.Manual:
        return dark ? TodoColors.manualBgDark : TodoColors.manualBg;
      default:
        return dark ? TodoColors.yktBgDark : TodoColors.yktBg;
    }
  }

  private courseDisplayName(): string {
    if (this.item.kind === TodoKind.Custom) {
      return '';
    }
    return this.item.subject.length > 0 ? this.item.subject : this.item.courseName;
  }

  private announcementCatLabel(): string {
    return announcementCategoryToLabel(classifyAnnouncement(this.item));
  }

  private announcementCatColors(dark: boolean): AnnouncementBadgeColors {
    return announcementCategoryColors(classifyAnnouncement(this.item), dark);
  }

  private timeDisplayText(now: number): string {
    if (this.item.kind === TodoKind.Announcement) {
      return this.item.publishedAt !== null ? `公告 · ${formatDateTime(this.item.publishedAt)}` : '课程公告';
    }
    const due = this.item.effectiveDueAt();
    if (due === null) {
      return this.isCompleted() ? '已完成' : '无期限';
    }
    if (this.isCompleted()) {
      return `${formatDateTime(due)} · 已完成`;
    }
    return `${formatDateTime(due)} · ${remainingText(due, now)}`;
  }

  private timeFontWeight(now: number): FontWeight {
    return this.item.kind !== TodoKind.Announcement && !this.isCompleted() &&
      this.item.isOverdue(now) ? FontWeight.Medium : FontWeight.Normal;
  }

  private timeFontColor(now: number): string {
    if (this.isCompleted()) {
      return successPrimary(this.store.isDark());
    }
    if (this.item.kind !== TodoKind.Announcement && this.item.isOverdue(now)) {
      return overduePrimary(this.store.isDark());
    }
    return textTertiary(this.store.isDark());
  }

  private handleToggleDone(): void {
    const target = this.item;
    const wasDone = this.store.isDone(target);
    const isAnnouncement = target.kind === TodoKind.Announcement;
    this.store.toggleDone(target);
    const message = isAnnouncement
      ? (wasDone ? '已标为未读' : '已标为已读')
      : (wasDone ? '已恢复为未完成' : '已完成事项');
    this.store.showToast(message, '撤销', () => {
      this.store.toggleDone(target);
    });
  }

  build() {
    Row({ space: 6 }) {
      if (this.selected) {
        Column()
          .width(3)
          .height(28)
          .borderRadius(2)
          .backgroundColor(accentPrimary(this.store.isDark()))
      }

      // 44x44vp 大勾选热区
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(20)
          .height(20)
          .fill(this.isSettled()
            ? (this.item.kind === TodoKind.Announcement ? accentFill(this.store.isDark()) : successFill(this.store.isDark()))
            : Color.Transparent)
          .stroke(this.isSettled()
            ? (this.item.kind === TodoKind.Announcement ? accentFill(this.store.isDark()) : successFill(this.store.isDark()))
            : textTertiary(this.store.isDark()))
          .strokeWidth(1.6)
        if (this.isSettled()) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor([Color.White])
        }
      }
      .width(44)
      .height(44)
      .opacity(this.isPlatformLocked() ? 0.92 : 1)
      .accessibilityText(this.isPlatformLocked()
        ? '平台已完成（已锁定）'
        : (this.isSettled() ? '取消完成' : '标记完成'))
      .onClick(() => {
        if (this.isPlatformLocked()) {
          this.store.showToast('平台已提交完成，无法取消勾选');
          return;
        }
        this.handleToggleDone();
      })

      // 中间内容区：第 1 行真实标题；有课程名时第 2 行徽标+课程名、第 3 行时间；无课程名时第 2 行徽标+时间
      Column({ space: 6 }) {
        Text(this.item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isSettled()
            ? textTertiary(this.store.isDark())
            : textPrimary(this.store.isDark()))
          .decoration({
            type: this.isSettled() ? TextDecorationType.LineThrough : TextDecorationType.None,
            color: textTertiary(this.store.isDark())
          })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .lineHeight(21)
          .width('100%')

        Row({ space: 6 }) {
          Text(this.badgeLabel())
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.badgeFg(this.store.isDark()))
            .backgroundColor(this.badgeBg(this.store.isDark()))
            .borderRadius(999)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .flexShrink(0)

          if (this.item.kind === TodoKind.Announcement) {
            Text(this.announcementCatLabel())
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.announcementCatColors(this.store.isDark()).fg)
              .backgroundColor(this.announcementCatColors(this.store.isDark()).bg)
              .borderRadius(999)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .flexShrink(0)
          }

          if (this.courseDisplayName().length > 0) {
            Text(this.courseDisplayName())
              .fontSize(11.5)
              .fontColor(textSecondary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          } else {
            Text(this.timeDisplayText(Date.now()))
              .fontSize(11.5)
              .fontWeight(this.timeFontWeight(Date.now()))
              .fontColor(this.timeFontColor(Date.now()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.courseDisplayName().length > 0) {
          Text(this.timeDisplayText(Date.now()))
            .fontSize(11.5)
            .fontWeight(this.timeFontWeight(Date.now()))
            .fontColor(this.timeFontColor(Date.now()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ top: 2, bottom: 2 })

      // 右侧区：已完成 / 高优微胶囊 + 星标热区
      Row({ space: 4 }) {
        if (this.isCompleted()) {
          Text(this.item.platformStatusText.trim().length > 0
            ? this.item.statusText()
            : (this.isPlatformLocked() ? '平台已完成' : '已完成'))
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(successPrimary(this.store.isDark()))
            .backgroundColor(this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft)
            .borderRadius(999)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        } else if (!this.isSettled() && this.item.kind !== TodoKind.Announcement &&
          this.item.platformStatusText.trim().length > 0) {
          Text(this.item.statusText())
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.item.status === TodoStatus.InProgress || this.item.priorityAt() >= TodoPriority.High
              ? overduePrimary(this.store.isDark())
              : (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft))
            .backgroundColor(this.item.status === TodoStatus.InProgress || this.item.priorityAt() >= TodoPriority.High
              ? (this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
              : softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .borderRadius(999)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        } else if (!this.isSettled() && this.item.kind !== TodoKind.Announcement &&
          this.item.priorityAt() >= TodoPriority.High) {
          Text('高优')
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(overduePrimary(this.store.isDark()))
            .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
            .borderRadius(999)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        } else if (!this.isSettled() && this.item.progressText().length > 0) {
          Text(this.item.progressText())
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
            .backgroundColor(softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .borderRadius(999)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        }

        Stack({ alignContent: Alignment.Center }) {
          Text(this.store.isStarred(this.item) ? '★' : '☆')
            .fontSize(17)
            .fontColor(this.store.isStarred(this.item)
              ? starColor(this.store.isDark())
              : textTertiary(this.store.isDark()))
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .accessibilityText(this.store.isStarred(this.item) ? '取消星标' : '添加星标')
        .onClick(() => {
          this.store.toggleStar(this.item);
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 6, right: 10, top: 10, bottom: 10 })
    .backgroundColor(this.selected
      ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
      : cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
    .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
    .borderRadius(TodoRadius.xl)
    .shadow({
      radius: this.store.useImmersiveGlass() ? 8 : 6,
      color: this.store.isDark() ? '#1A000000' : '#0B000000',
      offsetY: 2
    })
    .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
    .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
    .onClick(() => this.onOpen(this.item))
  }
}
