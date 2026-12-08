import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { formatFullDateTime, remainingText } from '../common/DateUtils';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  borderHairline,
  overdueFill,
  overduePrimary,
  starColor,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  sheetBlur,
  sheetMaterial,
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
    return this.item.status === TodoStatus.Completed || this.store.isDone(this.item);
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
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .accessibilityText('返回')
          .onClick(() => this.store.selectItem(null))
        }
        Blank()
        Text('事项详情')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(textTertiary(this.store.isDark()))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          // 标题分层卡片
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text(this.badgeLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.badgeFg(this.store.isDark()))
                .backgroundColor(this.badgeBg(this.store.isDark()))
                .borderRadius(999)
                .padding({ left: 9, right: 9, top: 3, bottom: 3 })

              if (this.isCompleted()) {
                Text(this.item.kind === TodoKind.Announcement ? '已读' : '已完成')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(successPrimary(this.store.isDark()))
                  .backgroundColor(this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft)
                  .borderRadius(999)
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
              } else if (this.item.kind !== TodoKind.Announcement && this.item.isOverdue(Date.now())) {
                Text('已逾期')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(overduePrimary(this.store.isDark()))
                  .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                  .borderRadius(999)
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
              }
              Blank()
              Stack({ alignContent: Alignment.Center }) {
                Text(this.store.isStarred(this.item) ? '★' : '☆')
                  .fontSize(19)
                  .fontColor(this.store.isStarred(this.item)
                    ? starColor(this.store.isDark())
                    : textTertiary(this.store.isDark()))
              }
              .width(34)
              .height(34)
              .borderRadius(17)
              .accessibilityText(this.store.isStarred(this.item) ? '取消星标' : '添加星标')
              .onClick(() => this.store.toggleStar(this.item))
            }
            .width('100%')

            Text(this.item.title)
              .fontSize(21)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .width('100%')
              .lineHeight(29)

            if (this.item.subject.length > 0 || this.item.courseName.length > 0) {
              Text(this.item.subject || this.item.courseName)
                .fontSize(13.5)
                .fontColor(textSecondary(this.store.isDark()))
                .width('100%')
            }
          }
          .width('100%')
          .padding(18)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))

          // 属性明细卡
          Column() {
            if (this.item.kind !== TodoKind.Announcement) {
              this.detailRow(
                '截止时间',
                this.isCompleted()
                  ? `${formatFullDateTime(this.item.effectiveDueAt())} · 已完成`
                  : `${formatFullDateTime(this.item.effectiveDueAt())} · ${remainingText(this.item.effectiveDueAt(), Date.now())}`,
                !this.isCompleted() && this.item.isOverdue(Date.now())
                  ? overduePrimary(this.store.isDark()) : ''
              )
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow('提醒时间', formatFullDateTime(this.item.remindAt))
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                '完成状态',
                this.isCompleted() ? '已完成' : this.item.statusText(),
                this.isCompleted() ? successPrimary(this.store.isDark()) : ''
              )
            } else {
              this.detailRow('发布时间', formatFullDateTime(this.item.publishedAt))
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                '阅读状态',
                this.store.isDone(this.item) ? '已读' : '未读',
                this.store.isDone(this.item) ? successPrimary(this.store.isDark()) : ''
              )
            }

            if (this.item.progressText().length > 0) {
              Divider().strokeWidth(0.5).color(borderHairline(this.store.isDark())).opacity(0.6)
              this.detailRow(
                '作答进度',
                `${this.item.progressText()}${this.item.score !== null ? ` · 得分 ${this.item.score}` : ''}`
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
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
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
            .borderRadius(TodoRadius.xl)
            .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          }

          // 快捷动作条
          Row({ space: 10 }) {
            Button(this.store.isStarred(this.item) ? '取消星标' : '添加星标', { type: ButtonType.Capsule })
              .height(40)
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.isStarred(this.item)
                ? starColor(this.store.isDark())
                : (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft))
              .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
              .backgroundColor(softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
              .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
              .layoutWeight(1)
              .onClick(() => this.store.toggleStar(this.item))

            if (this.item.kind !== TodoKind.Announcement) {
              Button(this.store.isInMyDay(this.item) ? '移出我的一天' : '加入我的一天', { type: ButtonType.Capsule })
                .height(40)
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.isInMyDay(this.item)
                  ? accentPrimary(this.store.isDark())
                  : textPrimary(this.store.isDark()))
                .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
                .backgroundColor(this.store.isInMyDay(this.item)
                  ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
                  : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
                .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
                .layoutWeight(1)
                .onClick(() => this.store.toggleMyDay(this.item))
            }
          }
          .width('100%')

          if (this.item.sourceUrl.length > 0) {
            Button('打开来源页面', { type: ButtonType.Capsule })
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.store.isDark()))
              .onClick(() => this.openSafeUrl(this.item.sourceUrl))
          }

          if (this.item.kind === TodoKind.Custom) {
            Button('编辑待办', { type: ButtonType.Capsule })
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.store.isDark()))
              .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
              .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
              .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
              .onClick(() => this.onEdit(this.item))

            if (this.confirmDeleteId === this.item.id) {
              Row({ space: 10 }) {
                Button('取消', { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.store.isDark()))
                  .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
                  .backgroundColor(subSurfaceBg(this.store.isDark(), this.store.useImmersiveGlass()))
                  .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
                  .onClick(() => { this.confirmDeleteId = ''; })
                Button('确认删除', { type: ButtonType.Capsule })
                  .layoutWeight(1)
                  .height(40)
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
              Button('删除待办', { type: ButtonType.Capsule })
                .width('100%')
                .height(40)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(overduePrimary(this.store.isDark()))
                .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                .onClick(() => { this.confirmDeleteId = this.item.id; })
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
    .backgroundColor(!this.showBack
      ? Color.Transparent
      : (this.store.useImmersiveGlass()
        ? sheetBg(this.store.isDark(), true)
        : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg)))
    .backgroundBlurStyle(this.showBack ? sheetBlur(this.store.useImmersiveGlass()) : BlurStyle.NONE,
      glassBlurOptions(this.store.isDark()))
    .systemMaterial(this.showBack ? sheetMaterial(this.store.isDark(), this.store.useImmersiveGlass()) : undefined)
  }
}
