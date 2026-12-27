import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { formatFullDateTime, remainingText } from '../common/DateUtils';
import {
  AnnouncementBadgeColors,
  announcementCategoryColors,
  announcementCategoryToLabel,
  classifyAnnouncement
} from '../service/AnnouncementClassifier';
import { externalAppButtonLabel } from '../service/ExternalAppLauncher';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  borderHairline,
  overdueFill,
  overduePrimary,
  starColor,
  successFill,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  glassBlurOptions,
  glassHighlightColor,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

@Component
export struct TodoDetailView {
  @ObjectLink store: AppStore;
  @Prop item: TodoItem = new TodoItem();
  @Prop showBack: boolean = false;
  onEdit: (item: TodoItem) => void = () => {};
  @State private confirmDeleteId: string = '';

  private openSafeUrl(rawUrl: string): void {
    const trimmed = rawUrl.trim();
    const lower = trimmed.toLowerCase();
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      this.store.openLink(trimmed).catch(() => {});
    }
  }

  private isCompleted(): boolean {
    return this.item.kind === TodoKind.Announcement
      ? this.store.isDone(this.item)
      : this.store.isEffectivelyCompleted(this.item);
  }

  private badgeLabel(): string {
    switch (this.item.source()) {
      case TodoSource.Chaoxing:
        return '学习通';
      case TodoSource.Pigai:
        return '批改网';
      case TodoSource.Manual:
        return '自建待办';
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

  private announcementCatLabel(): string {
    return announcementCategoryToLabel(classifyAnnouncement(this.item));
  }

  private announcementCatColors(dark: boolean): AnnouncementBadgeColors {
    return announcementCategoryColors(classifyAnnouncement(this.item), dark);
  }

  @Builder
  detailRow(label: string, value: string, valueColor: string = '') {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(13)
        .fontColor(textTertiary(this.store.isDark()))
        .width(74)
      Text(value)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(valueColor.length > 0 ? valueColor : textPrimary(this.store.isDark()))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .lineHeight(20)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 10 }) {
        if (this.showBack) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(18)
              .fontColor([textPrimary(this.store.isDark())])
          }
          .width(38)
          .height(38)
          .borderWidth(0.75)
          .borderColor(this.store.useImmersiveGlass()
            ? glassHighlightColor(this.store.isDark(), true)
            : borderHairline(this.store.isDark()))
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .shadow({
            radius: 8,
            color: this.store.isDark() ? '#24000000' : '#0E000000',
            offsetY: 2
          })
          .accessibilityText('返回')
          .onClick(() => this.store.selectItem(null))
        }

        Text('事项详情')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(textPrimary(this.store.isDark()))

        Blank()

        Button({ type: ButtonType.Circle }) {
          Text(this.store.isStarred(this.item) ? '★' : '☆')
            .fontSize(18)
            .fontColor(this.store.isStarred(this.item)
              ? starColor(this.store.isDark())
              : textSecondary(this.store.isDark()))
        }
        .width(38)
        .height(38)
        .borderWidth(0.75)
        .borderColor(this.store.isStarred(this.item)
          ? (this.store.isDark() ? TodoColors.warningBorderDark : TodoColors.warningBorder)
          : (this.store.useImmersiveGlass()
            ? glassHighlightColor(this.store.isDark(), true)
            : borderHairline(this.store.isDark())))
        .backgroundColor(this.store.isStarred(this.item)
          ? (this.store.isDark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
          : cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
        .backgroundBlurStyle(
          this.store.isStarred(this.item) ? BlurStyle.NONE : cardBlur(this.store.useImmersiveGlass()),
          glassBlurOptions(this.store.isDark())
        )
        .shadow({
          radius: 8,
          color: this.store.isDark() ? '#24000000' : '#0E000000',
          offsetY: 2
        })
        .accessibilityText(this.store.isStarred(this.item) ? '取消星标' : '添加星标')
        .onClick(() => this.store.toggleStar(this.item))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          // Hero 概览卡
          Column({ space: 10 }) {
            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              Text(this.badgeLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.badgeFg(this.store.isDark()))
                .backgroundColor(this.badgeBg(this.store.isDark()))
                .borderRadius(999)
                .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                .margin({ right: 6, bottom: 4 })

              if (this.item.kind === TodoKind.Announcement) {
                Text(this.announcementCatLabel())
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.announcementCatColors(this.store.isDark()).fg)
                  .backgroundColor(this.announcementCatColors(this.store.isDark()).bg)
                  .borderRadius(999)
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                  .margin({ right: 6, bottom: 4 })
              }

              if (this.isCompleted()) {
                Text(this.item.kind === TodoKind.Announcement
                  ? '已读'
                  : (this.item.platformStatusText.trim().length > 0 ? this.item.statusText() : '已完成'))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(successPrimary(this.store.isDark()))
                  .backgroundColor(this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft)
                  .borderRadius(999)
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                  .margin({ right: 6, bottom: 4 })
              } else if (this.item.kind !== TodoKind.Announcement && this.item.platformStatusText.trim().length > 0) {
                Text(this.item.statusText())
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.item.status === TodoStatus.InProgress
                    ? overduePrimary(this.store.isDark())
                    : accentPrimary(this.store.isDark()))
                  .backgroundColor(this.item.status === TodoStatus.InProgress
                    ? (this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                    : softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
                  .borderRadius(999)
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                  .margin({ right: 6, bottom: 4 })
              }

              if (!this.isCompleted() && this.item.kind !== TodoKind.Announcement &&
                this.item.effectiveDueAt() !== null) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.clock'))
                    .fontSize(11)
                    .fontColor([this.item.isOverdue(Date.now())
                      ? overduePrimary(this.store.isDark())
                      : accentPrimary(this.store.isDark())])
                  Text(remainingText(this.item.effectiveDueAt(), Date.now()))
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.item.isOverdue(Date.now())
                      ? overduePrimary(this.store.isDark())
                      : accentPrimary(this.store.isDark()))
                }
                .backgroundColor(this.item.isOverdue(Date.now())
                  ? (this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                  : softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
                .borderRadius(999)
                .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                .margin({ right: 6, bottom: 4 })
              }
            }
            .width('100%')

            Text(this.item.title)
              .fontSize(21)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .width('100%')
              .lineHeight(29)

            if (this.item.subject.length > 0 || this.item.courseName.length > 0) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.book_pages'))
                  .fontSize(14)
                  .fontColor([textSecondary(this.store.isDark())])
                Text(this.item.subject || this.item.courseName)
                  .fontSize(13.5)
                  .fontColor(textSecondary(this.store.isDark()))
                  .layoutWeight(1)
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(18)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .borderWidth(0.75)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
          .shadow({
            radius: 10,
            color: this.store.isDark() ? '#24000000' : '#0E000000',
            offsetY: 2
          })
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))

          // 属性明细卡
          Column() {
            if (this.item.kind !== TodoKind.Announcement) {
              this.detailRow(
                '截止时间',
                formatFullDateTime(this.item.effectiveDueAt()),
                !this.isCompleted() && this.item.isOverdue(Date.now())
                  ? overduePrimary(this.store.isDark()) : ''
              )
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                '提醒时间',
                formatFullDateTime(this.item.remindAt),
                this.item.remindAt === null ? textTertiary(this.store.isDark()) : ''
              )
            } else {
              this.detailRow('发布时间', formatFullDateTime(this.item.publishedAt))
            }

            if (this.item.kind !== TodoKind.Announcement &&
              (this.item.platformStatusText.trim().length > 0 || this.item.status !== TodoStatus.Unknown)) {
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow('状态', this.item.statusText())
            }
            if (this.item.progressText().length > 0 && (!this.isCompleted() || this.item.score !== null)) {
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                this.isCompleted() ? '作答成绩' : '作答进度',
                this.isCompleted()
                  ? `得分 ${this.item.score}`
                  : `${this.item.progressText()}${this.item.score !== null ? ` · 得分 ${this.item.score}` : ''}`
              )
            }
            if (this.item.kind === TodoKind.Custom) {
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                '优先级',
                this.item.priority === TodoPriority.High ? '高'
                  : this.item.priority === TodoPriority.Low ? '低' : '普通',
                this.item.priority === TodoPriority.High ? overduePrimary(this.store.isDark()) : ''
              )
            }
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 6, bottom: 6 })
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .borderWidth(0.75)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
          .shadow({
            radius: 10,
            color: this.store.isDark() ? '#24000000' : '#0E000000',
            offsetY: 2
          })
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))

          // 备注与标签卡
          if (this.item.tags.length > 0 || this.item.note.length > 0) {
            Column({ space: 12 }) {
              if (this.item.tags.length > 0) {
                Column({ space: 8 }) {
                  Text('标签')
                    .fontSize(12)
                    .fontColor(textTertiary(this.store.isDark()))
                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(this.item.tags, (tag: string) => {
                      Text(`# ${tag}`)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                        .backgroundColor(softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
                        .borderRadius(999)
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .margin({ right: 6, bottom: 6 })
                    }, (tag: string) => tag)
                  }
                  .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              if (this.item.note.length > 0) {
                Column({ space: 6 }) {
                  Text('备注')
                    .fontSize(12)
                    .fontColor(textTertiary(this.store.isDark()))
                  Text(this.item.note)
                    .fontSize(14)
                    .fontColor(textPrimary(this.store.isDark()))
                    .lineHeight(22)
                    .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }
            }
            .width('100%')
            .padding(18)
            .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .borderWidth(0.75)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .borderRadius(TodoRadius.xl)
            .shadow({
              radius: 10,
              color: this.store.isDark() ? '#24000000' : '#0E000000',
              offsetY: 2
            })
            .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          }

          // 第一行：并排状态与「加入今天」双胶囊
          Row({ space: 10 }) {
            if (this.store.isPlatformCompleted(this.item)) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle'))
                    .fontSize(15)
                    .fontColor([successPrimary(this.store.isDark())])
                  Text('平台已完成')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(successPrimary(this.store.isDark()))
                }
              }
              .layoutWeight(1)
              .height(44)
              .backgroundColor(this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft)
              .opacity(0.9)
              .onClick(() => this.store.showToast('平台已完成'))
            } else {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle'))
                    .fontSize(15)
                    .fontColor([this.isCompleted() ? textPrimary(this.store.isDark()) : Color.White])
                  Text(this.item.kind === TodoKind.Announcement
                    ? (this.store.isDone(this.item) ? '标为未读' : '标为已读')
                    : (this.isCompleted() ? '恢复未完成' : '标为完成'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.isCompleted() ? textPrimary(this.store.isDark()) : Color.White)
                }
              }
              .layoutWeight(1)
              .height(44)
              .borderWidth(this.isCompleted() ? 0.75 : 0)
              .borderColor(borderHairline(this.store.isDark()))
              .backgroundColor(this.isCompleted()
                ? cardBg(this.store.isDark(), this.store.useImmersiveGlass())
                : successFill(this.store.isDark()))
              .backgroundBlurStyle(
                this.isCompleted() ? cardBlur(this.store.useImmersiveGlass()) : BlurStyle.NONE,
                glassBlurOptions(this.store.isDark())
              )
              .shadow({
                radius: 8,
                color: this.store.isDark() ? '#24000000' : '#12000000',
                offsetY: 2
              })
              .onClick(() => {
                const wasCompleted = this.isCompleted();
                const isAnnouncement = this.item.kind === TodoKind.Announcement;
                this.store.toggleDone(this.item);
                const msg = isAnnouncement
                  ? (wasCompleted ? '已标为未读' : '已标为已读')
                  : (wasCompleted ? '已恢复为未完成' : '已完成事项');
                this.store.showToast(msg, '撤销', () => {
                  this.store.toggleDone(this.item);
                });
              })
            }

            if (this.item.kind !== TodoKind.Announcement) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.sun_max'))
                    .fontSize(15)
                    .fontColor([this.store.isInMyDay(this.item)
                      ? accentPrimary(this.store.isDark())
                      : textPrimary(this.store.isDark())])
                  Text(this.store.isInMyDay(this.item) ? '移出今天' : '加入今天')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.isInMyDay(this.item)
                      ? accentPrimary(this.store.isDark())
                      : textPrimary(this.store.isDark()))
                }
              }
              .layoutWeight(1)
              .height(44)
              .borderWidth(0.75)
              .borderColor(this.store.isInMyDay(this.item)
                ? accentPrimary(this.store.isDark())
                : borderHairline(this.store.isDark()))
              .backgroundColor(this.store.isInMyDay(this.item)
                ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
                : cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
              .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
              .shadow({
                radius: 8,
                color: this.store.isDark() ? '#24000000' : '#0E000000',
                offsetY: 2
              })
              .onClick(() => this.store.toggleMyDay(this.item))
            }
          }
          .width('100%')

          // 第二行：主 CTA / 编辑删除
          if (this.item.kind !== TodoKind.Custom &&
            (this.item.sourceUrl.length > 0 ||
              this.item.source() === TodoSource.Chaoxing ||
              this.item.source() === TodoSource.Ykt)) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 6 }) {
                Text(externalAppButtonLabel(this.item.source()))
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
                SymbolGlyph($r('sys.symbol.arrow_up_right'))
                  .fontSize(15)
                  .fontColor([Color.White])
              }
            }
            .width('100%')
            .height(46)
            .backgroundColor(accentFill(this.store.isDark()))
            .shadow({
              radius: 10,
              color: this.store.isDark() ? '#401B5AE0' : '#33084AD4',
              offsetY: 3
            })
            .onClick(() => {
              this.store.openTodoSourceApp(this.item.source(), this.item.sourceUrl).catch(() => {});
            })

            if ((this.item.source() === TodoSource.Chaoxing || this.item.source() === TodoSource.Ykt) &&
              this.item.sourceUrl.trim().length > 0) {
              Button('在浏览器中打开原页面', { type: ButtonType.Capsule })
                .width('100%')
                .height(38)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(textSecondary(this.store.isDark()))
                .borderWidth(0.75)
                .borderColor(borderHairline(this.store.isDark()))
                .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
                .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
                .onClick(() => this.openSafeUrl(this.item.sourceUrl))
            }
          }

          if (this.item.kind === TodoKind.Custom) {
            if (this.confirmDeleteId === this.item.id) {
              Row({ space: 10 }) {
                Button('取消', { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.store.isDark()))
                  .borderWidth(0.75)
                  .borderColor(borderHairline(this.store.isDark()))
                  .backgroundColor(subSurfaceBg(this.store.isDark(), this.store.useImmersiveGlass()))
                  .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
                  .onClick(() => { this.confirmDeleteId = ''; })
                Button('确认删除', { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
                  .backgroundColor(overdueFill(this.store.isDark()))
                  .onClick(() => {
                    const target = this.item;
                    this.confirmDeleteId = '';
                    this.store.deleteManualTodo(target);
                    this.store.showToast('已删除待办');
                  })
              }
              .width('100%')
            } else {
              Row({ space: 10 }) {
                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.square_and_pencil'))
                      .fontSize(15)
                      .fontColor([textPrimary(this.store.isDark())])
                    Text('编辑待办')
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(textPrimary(this.store.isDark()))
                  }
                }
                .layoutWeight(1)
                .height(44)
                .borderWidth(0.75)
                .borderColor(borderHairline(this.store.isDark()))
                .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
                .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
                .shadow({
                  radius: 8,
                  color: this.store.isDark() ? '#24000000' : '#0E000000',
                  offsetY: 2
                })
                .onClick(() => this.onEdit(this.item))

                Button('删除待办', { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(overduePrimary(this.store.isDark()))
                  .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                  .onClick(() => { this.confirmDeleteId = this.item.id; })
              }
              .width('100%')
            }
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 32 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
