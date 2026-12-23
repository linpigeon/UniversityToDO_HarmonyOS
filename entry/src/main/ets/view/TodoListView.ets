import { curves } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { CourseSummary } from '../model/Course';
import { ClassSession } from '../model/Schedule';
import { WaterBill } from '../model/Utility';
import { WaterService } from '../service/WaterService';
import { formatDateTime, remainingText } from '../common/DateUtils';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  accentSoftBg,
  borderHairline,
  overdueFill,
  overduePrimary,
  starColor,
  starFill,
  successFill,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import { TodoRow } from './TodoRow';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

interface SourceFilterOption {
  key: string;
  label: string;
}

const SOURCE_FILTERS: SourceFilterOption[] = [
  { key: 'all', label: '全部' },
  { key: 'urgent', label: '紧急' },
  { key: 'ykt', label: '雨课堂' },
  { key: 'chaoxing', label: '学习通' },
  { key: 'pigai', label: '批改网' },
  { key: 'manual', label: '自建' }
];

@Component
export struct TodoListView {
  @ObjectLink store: AppStore;
  showMenu: boolean = false;
  onMenu: () => void = () => {};
  onEdit: (item: TodoItem | null) => void = () => {};
  onSuppressDrawerGesture: () => void = () => {};
  @State private searchExpanded: boolean = false;
  @State private sourceFilter: string = 'all';
  @State private starredOnly: boolean = false;
  @State private refreshing: boolean = false;
  @State private cloudSyncPopupVisible: boolean = false;

  private cloudSyncIconColor(): string {
    switch (this.store.cloudSyncStateTone) {
      case 'ok':
        return '#16A34A';
      case 'busy':
        return '#2563EB';
      case 'pending':
        return '#D97706';
      case 'error':
        return '#DC2626';
      default:
        return '#9CA3AF';
    }
  }

  private visibleSourceFilters(): SourceFilterOption[] {
    return SOURCE_FILTERS.filter((option: SourceFilterOption): boolean => {
      if (option.key === 'chaoxing' && !this.store.settings.enableChaoxing) {
        return false;
      }
      if (option.key === 'pigai' && !this.store.settings.enablePigai) {
        return false;
      }
      return true;
    });
  }

  private filteredTodos(): TodoItem[] {
    const base = this.store.visibleTodos();
    const now = Date.now();
    const sourceFiltered = this.sourceFilter === 'all'
      ? base
      : base.filter((item: TodoItem): boolean => {
          switch (this.sourceFilter) {
            case 'urgent':
              return item.kind !== TodoKind.Announcement &&
                !this.store.isEffectivelyCompleted(item) &&
                (item.priorityAt(now) >= TodoPriority.High || item.isOverdue(now));
            case 'ykt':
              return item.source() === TodoSource.Ykt;
            case 'chaoxing':
              return item.source() === TodoSource.Chaoxing;
            case 'pigai':
              return item.source() === TodoSource.Pigai;
            case 'manual':
              return item.source() === TodoSource.Manual;
            default:
              return true;
          }
        });
    return this.starredOnly
      ? sourceFiltered.filter((item: TodoItem): boolean => this.store.isStarred(item))
      : sourceFiltered;
  }

  private filteredGroupCount(label: string, items: TodoItem[]): number {
    return items.filter((item: TodoItem): boolean => this.store.groupLabel(item) === label).length;
  }

  private rowKey(item: TodoItem, index: number, items: TodoItem[]): string {
    const showHeader = this.store.shouldShowGroup(index, items) ? 1 : 0;
    const label = this.store.groupLabel(item);
    const count = showHeader > 0 ? this.filteredGroupCount(label, items) : 0;
    const due = item.effectiveDueAt();
    return `${this.sourceFilter}|${this.starredOnly ? 1 : 0}|${index}|${showHeader}|${item.id}|${item.title}|` +
      `${due === null ? 'n' : due}|${item.priority}|${item.subject}|${item.courseName}|${item.status}|` +
      `${item.done === null ? 'n' : item.done}|${item.total === null ? 'n' : item.total}|` +
      `${this.store.isDone(item) ? 1 : 0}|${this.store.isStarred(item) ? 1 : 0}|${this.store.isGlobalSearchMode() ? 1 : 0}|` +
      `${item.kind}|${label}|${count}`;
  }

  private parseMinutes(hhmm: string): number {
    const parts = hhmm.split(':');
    if (parts.length < 2) {
      return -1;
    }
    const hour = Number(parts[0]);
    const minute = Number(parts[1]);
    if (isNaN(hour) || isNaN(minute)) {
      return -1;
    }
    return hour * 60 + minute;
  }

  private nowMinutes(): number {
    const now = new Date();
    return now.getHours() * 60 + now.getMinutes();
  }

  private currentOrNextClass(): ClassSession | null {
    const sessions = this.store.todayClasses().slice().sort((a: ClassSession, b: ClassSession): number =>
      this.parseMinutes(a.startTime) - this.parseMinutes(b.startTime));
    const current = this.nowMinutes();
    for (const session of sessions) {
      const end = this.parseMinutes(session.endTime);
      if (end > current) {
        return session;
      }
    }
    return null;
  }

  private isClassOngoing(session: ClassSession): boolean {
    const current = this.nowMinutes();
    const start = this.parseMinutes(session.startTime);
    const end = this.parseMinutes(session.endTime);
    return start >= 0 && start <= current && current < end;
  }

  private classProgressPercent(session: ClassSession): number {
    const current = this.nowMinutes();
    const start = this.parseMinutes(session.startTime);
    const end = this.parseMinutes(session.endTime);
    if (start < 0 || end <= start) {
      return 0;
    }
    return Math.max(4, Math.min(100, Math.round(((current - start) / (end - start)) * 100)));
  }

  private myDayPendingCount(): number {
    return this.store.visibleTodos().filter((item: TodoItem): boolean =>
      item.kind !== TodoKind.Announcement &&
      !this.store.isEffectivelyCompleted(item)
    ).length;
  }

  private nearestDueTodo(): TodoItem | null {
    const items = this.store.visibleTodos();
    for (const item of items) {
      if (item.kind !== TodoKind.Announcement &&
        !this.store.isEffectivelyCompleted(item) &&
        item.effectiveDueAt() !== null) {
        return item;
      }
    }
    return items.length > 0 ? items[0] : null;
  }

  private totalWaterFee(): number {
    return this.store.waterCache.latestBills.reduce((sum: number, bill: WaterBill): number => sum + bill.fee, 0);
  }

  private cycleGroupMode(): void {
    const next = (this.store.settings.listGroupModeIndex + 1) % 4;
    this.store.setListGroupMode(next);
  }

  private toggleSortMode(): void {
    this.store.settings.listSortModeIndex = this.store.settings.listSortModeIndex === 0 ? 1 : 0;
    this.store.updateSettings(false);
  }

  private toggleHideCompleted(): void {
    this.store.settings.hideLocallyDone = !this.store.settings.hideLocallyDone;
    this.store.updateSettings(false);
  }

  private confirmSwipeDelete(item: TodoItem): void {
    AlertDialog.show({
      title: '删除待办',
      message: `确定删除“${item.title}”吗？此操作无法撤销。`,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        action: () => {
          this.store.deleteManualTodo(item);
          this.store.showToast('已删除待办');
        }
      }
    });
  }

  @Builder
  swipeEndActions(item: TodoItem) {
    Row({ space: 4 }) {
      if (!this.store.isPlatformCompleted(item)) {
        Button({ type: ButtonType.Capsule }) {
          Column({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.checkmark_circle'))
              .fontSize(16)
              .fontColor([Color.White])
            Text(item.kind === TodoKind.Announcement
              ? (this.store.isDone(item) ? '未读' : '已读')
              : (this.store.isDone(item) ? '未完成' : '完成'))
              .fontSize(10.5)
              .fontColor(Color.White)
          }
          .justifyContent(FlexAlign.Center)
        }
        .width(62)
        .height('100%')
        .backgroundColor(successFill(this.store.isDark()))
        .onClick(() => {
          const wasDone = this.store.isDone(item);
          const isAnnouncement = item.kind === TodoKind.Announcement;
          this.store.toggleDone(item);
          const msg = isAnnouncement
            ? (wasDone ? '已标为未读' : '已标为已读')
            : (wasDone ? '已恢复为未完成' : '已完成事项');
          this.store.showToast(msg, '撤销', () => {
            this.store.toggleDone(item);
          });
        })
      }

      if (item.kind !== TodoKind.Announcement) {
        Button({ type: ButtonType.Capsule }) {
          Column({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.sun_max'))
              .fontSize(16)
              .fontColor([Color.White])
            Text(this.store.isInMyDay(item) ? '移出今天' : '加入今天')
              .fontSize(10.5)
              .fontColor(Color.White)
          }
          .justifyContent(FlexAlign.Center)
        }
        .width(62)
        .height('100%')
        .backgroundColor(accentFill(this.store.isDark()))
        .onClick(() => {
          const added = !this.store.isInMyDay(item);
          this.store.toggleMyDay(item);
          this.store.showToast(added ? '已加入我的一天' : '已移出我的一天');
        })
      }

      Button({ type: ButtonType.Capsule }) {
        Column({ space: 3 }) {
          Text(this.store.isStarred(item) ? '★' : '☆')
            .fontSize(16)
            .fontColor(Color.White)
          Text(this.store.isStarred(item) ? '取消星' : '星标')
            .fontSize(10.5)
            .fontColor(Color.White)
        }
        .justifyContent(FlexAlign.Center)
      }
      .width(58)
      .height('100%')
      .backgroundColor(starFill(this.store.isDark()))
      .onClick(() => {
        this.store.toggleStar(item);
      })

      if (item.kind === TodoKind.Custom) {
        Button({ type: ButtonType.Capsule }) {
          Column({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([Color.White])
            Text('删除')
              .fontSize(10.5)
              .fontColor(Color.White)
          }
          .justifyContent(FlexAlign.Center)
        }
        .width(56)
        .height('100%')
        .backgroundColor(overdueFill(this.store.isDark()))
        .onClick(() => {
          this.confirmSwipeDelete(item);
        })
      }
    }
    .height('100%')
    .padding({ left: 6 })
  }

  @Builder
  bentoOverviewStrip() {
    Scroll() {
      Row({ space: 10 }) {
        // 1. 待办进度卡
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Text('待办进度')
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textSecondary(this.store.isDark()))
            Blank()
            if (this.store.overdueCount() > 0) {
              Text(`${this.store.overdueCount()} 逾期`)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(overduePrimary(this.store.isDark()))
                .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                .borderRadius(999)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            }
          }
          .width('100%')

          Row({ space: 6 }) {
            Text(`${this.myDayPendingCount()}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
            Text('项待处理')
              .fontSize(12)
              .fontColor(textTertiary(this.store.isDark()))
              .margin({ bottom: 2 })
          }
          .alignItems(VerticalAlign.Bottom)

          Text(this.nearestDueTodo() !== null
            ? `最近：${this.nearestDueTodo()!.title}`
            : '今日已清空')
            .fontSize(11.5)
            .fontColor(textTertiary(this.store.isDark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .width(218)
        .height(114)
        .padding(14)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.SpaceBetween)
        .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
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

        // 2. 当前/下节课卡
        Column({ space: 8 }) {
          if (this.currentOrNextClass() !== null) {
            Row({ space: 6 }) {
              Text(this.isClassOngoing(this.currentOrNextClass()!) ? '进行中' : '下节课')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isClassOngoing(this.currentOrNextClass()!)
                  ? successPrimary(this.store.isDark())
                  : (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft))
                .backgroundColor(this.isClassOngoing(this.currentOrNextClass()!)
                  ? (this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft)
                  : accentSoftBg(this.store.isDark()))
                .borderRadius(999)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              Blank()
              Text(this.currentOrNextClass()!.startTime)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(accentPrimary(this.store.isDark()))
            }
            .width('100%')

            Text(this.currentOrNextClass()!.name)
              .fontSize(14.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')

            if (this.isClassOngoing(this.currentOrNextClass()!)) {
              Column({ space: 4 }) {
                Progress({
                  value: this.classProgressPercent(this.currentOrNextClass()!),
                  total: 100,
                  type: ProgressType.Linear
                })
                  .width('100%')
                  .height(4)
                  .color(successPrimary(this.store.isDark()))
                  .backgroundColor(borderHairline(this.store.isDark()))
                Text(`${this.currentOrNextClass()!.endTime} 下课 · ${this.currentOrNextClass()!.location || '地点未设'}`)
                  .fontSize(11)
                  .fontColor(textTertiary(this.store.isDark()))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .width('100%')
            } else {
              Text(`${this.currentOrNextClass()!.startTime}-${this.currentOrNextClass()!.endTime} · ${this.currentOrNextClass()!.location || '地点未设'}`)
                .fontSize(11.5)
                .fontColor(textTertiary(this.store.isDark()))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          } else {
            Row() {
              Text('今日课程')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(textSecondary(this.store.isDark()))
              Blank()
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([textTertiary(this.store.isDark())])
            }
            .width('100%')

            Text(this.store.todayClasses().length > 0 ? '今日课程已结束' : '今天暂无排课')
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.store.isDark()))
              .maxLines(1)

            Text(this.store.todayClasses().length > 0
              ? `今日 ${this.store.todayClasses().length} 节课`
              : '今日无课')
              .fontSize(11.5)
              .fontColor(textTertiary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width(220)
        .height(114)
        .padding(14)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.SpaceBetween)
        .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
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
        .onClick(() => this.store.selectNavigation('timetable'))

        // 3. 宿舍水电合并卡
        if (this.store.settings.enableUtilityModule) {
          Column({ space: 8 }) {
            Row() {
              Text('宿舍水电')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(textSecondary(this.store.isDark()))
              Blank()
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([textTertiary(this.store.isDark())])
            }
            .width('100%')

            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text('剩余电量')
                  .fontSize(11)
                  .fontColor(textTertiary(this.store.isDark()))
                Text(this.store.electricityCache.rooms.length > 0
                  ? `${this.store.electricityCache.rooms[0].odd.toFixed(1)} 度`
                  : '待查询')
                  .fontSize(16.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.electricityCache.rooms.length > 0 &&
                    this.store.electricityCache.rooms[0].odd < this.store.settings.electricityLowBalanceThreshold
                    ? overduePrimary(this.store.isDark())
                    : accentPrimary(this.store.isDark()))
                  .maxLines(1)
                if (this.store.electricityCache.rooms.length > 0) {
                  Text(this.store.electricityCache.rooms[0].roomName)
                    .fontSize(10.5)
                    .fontColor(textTertiary(this.store.isDark()))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Column()
                .width(1)
                .height(38)
                .backgroundColor(borderHairline(this.store.isDark()))

              Column({ space: 3 }) {
                Text('水费')
                  .fontSize(11)
                  .fontColor(textTertiary(this.store.isDark()))
                Text(this.store.waterCache.latestBills.length > 0
                  ? `¥${this.totalWaterFee().toFixed(2)}`
                  : '待查询')
                  .fontSize(16.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.isDark() ? TodoColors.waterDark : TodoColors.water)
                  .maxLines(1)
                if (this.store.waterCache.latestBills.length > 0) {
                  Text(`人均 ¥${WaterService.perPersonFee(this.totalWaterFee()).toFixed(2)}`)
                    .fontSize(10.5)
                    .fontColor(textTertiary(this.store.isDark()))
                    .maxLines(1)
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width(224)
          .height(114)
          .padding(14)
          .alignItems(HorizontalAlign.Start)
          .justifyContent(FlexAlign.SpaceBetween)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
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
          .onClick(() => this.store.openUtility(0))
        }

        // 4. 近期考试卡（隐藏水电卡时自动前移为第 3 位）
        if (this.store.settings.enableJwAcademic) {
          Column({ space: 8 }) {
            Row({ space: 6 }) {
              Text('近期考试')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(textSecondary(this.store.isDark()))
              Blank()
              if (this.store.upcomingExam() !== null) {
                Text(remainingText(this.store.upcomingExam()!.startAt, Date.now()))
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                  .backgroundColor(accentSoftBg(this.store.isDark()))
                  .borderRadius(999)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              }
            }
            .width('100%')

            Text(this.store.upcomingExam() !== null
              ? this.store.upcomingExam()!.courseName
              : '暂无近期考试')
              .fontSize(14.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')

            Text(this.store.upcomingExam() !== null
              ? `${formatDateTime(this.store.upcomingExam()!.startAt)}${this.store.upcomingExam()!.location.length > 0 ? ' · ' + this.store.upcomingExam()!.location : ''}`
              : '暂无安排')
              .fontSize(11.5)
              .fontColor(textTertiary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .width(216)
          .height(114)
          .padding(14)
          .alignItems(HorizontalAlign.Start)
          .justifyContent(FlexAlign.SpaceBetween)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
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
          .onClick(() => this.store.selectNavigation('exams'))
        }
      }
      .padding({ left: 12, right: 12, top: 2, bottom: 4 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down || event.type === TouchType.Move) {
        this.onSuppressDrawerGesture();
      }
    })
  }

  @Builder
  filterAndControlStrip() {
    Column({ space: 8 }) {
      // 横向来源筛选胶囊（活跃态纯实色不叠毛玻璃）
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.visibleSourceFilters(), (option: SourceFilterOption) => {
            Button({ type: ButtonType.Capsule }) {
              Text(option.label)
                .fontSize(12.5)
                .fontWeight(this.sourceFilter === option.key ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.sourceFilter === option.key
                  ? Color.White
                  : textSecondary(this.store.isDark()))
            }
            .height(32)
            .padding({ left: 14, right: 14 })
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(this.sourceFilter === option.key
              ? '#4DFFFFFF'
              : glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(this.sourceFilter === option.key
              ? accentPrimary(this.store.isDark())
              : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(this.sourceFilter === option.key
              ? BlurStyle.NONE
              : cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .systemMaterial(this.sourceFilter === option.key
              ? undefined
              : cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
            .onClick(() => {
              this.sourceFilter = option.key;
            })
          }, (option: SourceFilterOption) => option.key)
        }
        .padding({ left: 12, right: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down || event.type === TouchType.Move) {
          this.onSuppressDrawerGesture();
        }
      })

      // 简洁分组/排序/仅看标星/隐藏已完成控制胶囊条
      Scroll() {
        Row({ space: 8 }) {
          if (this.store.supportsGrouping()) {
            Button({ type: ButtonType.Capsule }) {
              Text(`分组：${['不分组', '按来源', '按课程', '按优先级'][Math.max(0, Math.min(3, this.store.settings.listGroupModeIndex))]}`)
                .fontSize(11.5)
                .fontColor(this.store.settings.listGroupModeIndex > 0
                  ? (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                  : textSecondary(this.store.isDark()))
            }
            .height(28)
            .padding({ left: 11, right: 11 })
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(this.store.settings.listGroupModeIndex > 0
              ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
              : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .onClick(() => this.cycleGroupMode())
          }

          Button({ type: ButtonType.Capsule }) {
            Text(`排序：${this.store.settings.listSortModeIndex === 1 ? '按优先级' : '按时间'}`)
              .fontSize(11.5)
              .fontColor(this.store.settings.listSortModeIndex === 1
                ? (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                : textSecondary(this.store.isDark()))
          }
          .height(28)
          .padding({ left: 11, right: 11 })
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(this.store.settings.listSortModeIndex === 1
            ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
            : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .onClick(() => this.toggleSortMode())

          Button({ type: ButtonType.Capsule }) {
            Text('★ 仅看标星')
              .fontSize(11.5)
              .fontWeight(this.starredOnly ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.starredOnly
                ? starColor(this.store.isDark())
                : textSecondary(this.store.isDark()))
          }
          .height(28)
          .padding({ left: 11, right: 11 })
          .borderWidth(this.starredOnly || this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(this.starredOnly
            ? (this.store.isDark() ? TodoColors.warningBorderDark : TodoColors.warningBorder)
            : glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(this.starredOnly
            ? (this.store.isDark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
            : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(
            this.starredOnly ? BlurStyle.NONE : cardBlur(this.store.useImmersiveGlass()),
            glassBlurOptions(this.store.isDark())
          )
          .onClick(() => {
            this.starredOnly = !this.starredOnly;
          })

          if (!this.store.isGlobalSearchMode() &&
            this.store.selectedNav !== 'completed' && this.store.selectedNav !== 'announcement') {
            Button({ type: ButtonType.Capsule }) {
              Text(this.store.settings.hideLocallyDone ? '隐藏已完成' : '显示已完成')
                .fontSize(11.5)
                .fontColor(this.store.settings.hideLocallyDone
                  ? textSecondary(this.store.isDark())
                  : (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft))
            }
            .height(28)
            .padding({ left: 11, right: 11 })
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(this.store.settings.hideLocallyDone
              ? controlBg(this.store.isDark(), this.store.useImmersiveGlass())
              : softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .onClick(() => this.toggleHideCompleted())
          }

          if (this.store.selectedNav === 'announcement' && this.store.unreadAnnouncementCount() > 0) {
            Button({ type: ButtonType.Capsule }) {
              Text('全部已读')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(accentPrimary(this.store.isDark()))
            }
            .height(28)
            .padding({ left: 11, right: 11 })
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .onClick(() => {
              this.store.markAllRead();
              this.store.showToast('已全部标为已读');
            })
          }
        }
        .padding({ left: 12, right: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down || event.type === TouchType.Move) {
          this.onSuppressDrawerGesture();
        }
      })
    }
    .width('100%')
    .padding({ top: 2, bottom: 4 })
  }

  @Builder
  courseRow(course: CourseSummary) {
    Row({ space: 12 }) {
      Column({ space: 5 }) {
        Text(course.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.store.isDark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(course.className.length > 0 ? course.className : '学习通课程')
          .fontSize(12)
          .fontColor(textTertiary(this.store.isDark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(course.pendingCount > 0 ? `${course.pendingCount} 个待完成` : '已全部完成')
        .fontSize(11.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(course.pendingCount > 0
          ? accentPrimary(this.store.isDark())
          : successPrimary(this.store.isDark()))
        .backgroundColor(course.pendingCount > 0
          ? accentSoftBg(this.store.isDark())
          : (this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft))
        .borderRadius(999)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    }
    .width('100%')
    .padding(14)
      .backgroundColor(this.store.selectedCourse?.courseId === course.courseId &&
        this.store.selectedCourse?.clazzId === course.clazzId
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
    .onClick(() => this.store.selectCourse(course))
  }

  @Builder
  todoEmptyState() {
    Column({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(68)
          .height(68)
          .fill(accentSoftBg(this.store.isDark()))
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(34)
          .fontColor([accentPrimary(this.store.isDark())])
      }

      Text(this.sourceFilter !== 'all' || this.starredOnly
        ? '当前筛选条件下没有事项'
        : this.store.todoEmptyMessage())
        .fontSize(14)
        .fontColor(textSecondary(this.store.isDark()))
        .textAlign(TextAlign.Center)
        .lineHeight(22)

      Row({ space: 10 }) {
        if (this.sourceFilter !== 'all' || this.starredOnly || this.store.isGlobalSearchMode()) {
          Button('重置筛选', { type: ButtonType.Capsule })
            .height(38)
            .padding({ left: 18, right: 18 })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.store.isDark()))
            .onClick(() => {
              this.sourceFilter = 'all';
              this.starredOnly = false;
              this.store.exitGlobalSearch(true);
              this.searchExpanded = false;
            })
        } else {
          Button('新建待办', { type: ButtonType.Capsule })
            .height(38)
            .padding({ left: 18, right: 18 })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.store.isDark()))
            .onClick(() => this.onEdit(null))
        }
      }
    }
    .width('100%')
    .padding({ top: 56, bottom: 40, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  courseEmptyState() {
    Column({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(68)
          .height(68)
          .fill(accentSoftBg(this.store.isDark()))
        SymbolGlyph($r('sys.symbol.book_pages'))
          .fontSize(32)
          .fontColor([accentPrimary(this.store.isDark())])
      }
      Text('暂无课程，请登录后同步')
        .fontSize(14)
        .fontColor(textSecondary(this.store.isDark()))
        .textAlign(TextAlign.Center)
        .lineHeight(22)
    }
    .width('100%')
    .padding({ top: 64, bottom: 40, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // 精简顶栏
        Row({ space: 10 }) {
          if (this.showMenu) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.line_3_horizontal'))
                .fontSize(19)
                .fontColor([textPrimary(this.store.isDark())])
            }
            .width(38)
            .height(38)
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
            .accessibilityText('菜单')
            .accessibilityDescription('菜单')
            .onClick(() => this.onMenu())
          }

          Column({ space: 2 }) {
            Text(this.store.isGlobalSearchMode()
              ? '全站搜索'
              : (this.store.selectedNav === 'myday' ? '我的一天' : this.store.currentNavigation().label))
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .maxLines(1)
            Text(this.store.isBusy
              ? (this.store.syncStage.length > 0 ? this.store.syncStage : '正在同步…')
              : this.store.listSubtitle())
              .fontSize(11.5)
              .fontColor(this.store.isBusy ? accentPrimary(this.store.isDark()) : textTertiary(this.store.isDark()))
              .maxLines(1)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (!this.store.isGlobalSearchMode()) {
            // 折叠式搜索放大镜按钮
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(16)
                .fontColor([this.searchExpanded
                  ? accentPrimary(this.store.isDark())
                  : textPrimary(this.store.isDark())])
            }
            .width(38)
            .height(38)
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(this.searchExpanded
              ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
              : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
            .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
            .accessibilityText('搜索')
            .onClick(() => {
              this.store.beginGlobalSearch('');
              this.searchExpanded = true;
            })
          }

          // 实时绿点同步胶囊
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              Circle()
                .width(8)
                .height(8)
                .fill(this.store.isBusy
                  ? accentPrimary(this.store.isDark())
                  : successPrimary(this.store.isDark()))
              SymbolGlyph(this.store.isBusy ? $r('sys.symbol.xmark') : $r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([this.store.isBusy
                  ? textSecondary(this.store.isDark())
                  : accentPrimary(this.store.isDark())])
              Text(this.store.isBusy ? '同步中' : '同步')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.store.isDark()))
            }
            .padding({ left: 12, right: 14 })
            .height(38)
          }
          .height(38)
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(this.store.isBusy
            ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
            : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .accessibilityText(this.store.isBusy ? '取消同步' : '同步')
          .onClick(() => this.store.isBusy ? this.store.cancelSynchronize() : this.store.synchronize())

          // 云同步状态云朵按钮（悬停/长按显示最近同步时间与状态，点击触发云同步）
          Button({ type: ButtonType.Circle }) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              SymbolGlyph($r('sys.symbol.cloud'))
                .fontSize(17)
                .fontColor([this.cloudSyncIconColor()])
                .opacity(this.store.cloudSyncStateTone === 'idle' ? 0.55 : 1)
              if (this.store.cloudSyncStateTone !== 'idle') {
                Circle({ width: 7, height: 7 })
                  .fill(this.cloudSyncIconColor())
                  .stroke(this.store.isDark() ? '#1C1C1E' : '#FFFFFF')
                  .strokeWidth(1.2)
              }
            }
            .width(22)
            .height(20)
          }
          .width(38)
          .height(38)
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(this.store.cloudSyncBusy
            ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
            : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .accessibilityText(this.store.cloudSyncTooltipText)
          .onHover((isHover: boolean) => {
            this.cloudSyncPopupVisible = isHover;
          })
          .bindPopup(this.cloudSyncPopupVisible, {
            message: this.store.cloudSyncTooltipText,
            placement: Placement.Bottom,
            enableArrow: true,
            autoCancel: true,
            onStateChange: (event) => {
              if (!event.isVisible) {
                this.cloudSyncPopupVisible = false;
              }
            }
          })
          .onClick(() => {
            if (this.store.settings.cloudSyncEnabled && this.store.cloudSyncToken.trim().length >= 32) {
              this.store.syncCloud(false).catch(() => {});
            } else {
              this.cloudSyncPopupVisible = !this.cloudSyncPopupVisible;
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })

        // 折叠式圆角搜索胶囊
        if (this.searchExpanded || this.store.isGlobalSearchMode()) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(15)
              .fontColor([textTertiary(this.store.isDark())])
            TextInput({ placeholder: '搜索待办、作业、公告…', text: this.store.searchText })
              .layoutWeight(1)
              .height(40)
              .fontSize(13)
              .fontColor(textPrimary(this.store.isDark()))
              .placeholderColor(textTertiary(this.store.isDark()))
              .backgroundColor(Color.Transparent)
              .padding({ left: 0 })
              .onChange((value: string) => this.store.setSearchText(value))
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(13)
                .fontColor([textTertiary(this.store.isDark())])
            }
            .width(28)
            .height(28)
            .backgroundColor(Color.Transparent)
            .accessibilityText('清除搜索')
            .onClick(() => {
              this.store.exitGlobalSearch(true);
              this.searchExpanded = false;
            })
          }
          .alignSelf(ItemAlign.Stretch)
          .padding({ left: 14, right: 8 })
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(20)
          .backgroundColor(subSurfaceBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .margin({ left: 16, right: 16, bottom: 8 })
        }

        // 同步与告警提示栏
        if (!this.store.isBusy &&
          this.store.statusMessage.length > 0 &&
          (this.store.syncWarning.length === 0 ||
            (this.store.statusMessage !== this.store.syncWarning && this.store.statusMessage !== '同步完成'))) {
          Text(this.store.statusMessage)
            .fontSize(12)
            .fontColor(this.store.statusIsError()
              ? overduePrimary(this.store.isDark())
              : accentPrimary(this.store.isDark()))
            .alignSelf(ItemAlign.Stretch)
            .margin({ left: 16, right: 16, bottom: 6 })
        }

        if (this.store.dataReadOnlyWarning.length > 0) {
          Text(this.store.dataReadOnlyWarning)
            .fontSize(12)
            .fontColor(overduePrimary(this.store.isDark()))
            .alignSelf(ItemAlign.Stretch)
            .padding(10)
            .margin({ left: 16, right: 16, bottom: 6 })
        }

        if (this.store.syncWarning.length > 0) {
          Text(this.store.syncWarning)
            .fontSize(11.5)
            .fontColor(this.store.isDark() ? TodoColors.warningTextDark : TodoColors.warningText)
            .backgroundColor(this.store.isDark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
            .padding(10)
            .alignSelf(ItemAlign.Stretch)
            .borderRadius(10)
            .margin({ left: 16, right: 16, bottom: 8 })
        }

        // Refresh + 虚拟化 List
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 8 }) {
            if (this.store.selectedNav === 'myday' && !this.store.isGlobalSearchMode()) {
              ListItem() {
                this.bentoOverviewStrip()
              }
            }

            if ((this.store.selectedNav !== 'course' && this.store.selectedNav !== 'timetable') ||
              this.store.isGlobalSearchMode()) {
              ListItem() {
                this.filterAndControlStrip()
              }
            }

            if (this.store.selectedNav === 'course' && !this.store.isGlobalSearchMode()) {
              if (this.store.courses.length === 0) {
                ListItem() {
                  this.courseEmptyState()
                }
              } else {
                ForEach(this.store.courses, (course: CourseSummary) => {
                  ListItem() {
                    this.courseRow(course)
                  }
                  .padding({ left: 12, right: 12 })
                }, (course: CourseSummary) => `${course.courseId}-${course.clazzId}-${course.pendingCount}`)
              }
            } else if (this.filteredTodos().length === 0) {
              ListItem() {
                this.todoEmptyState()
              }
            } else {
              ForEach(this.filteredTodos(), (item: TodoItem, index: number) => {
                ListItem() {
                  Column({ space: 6 }) {
                    if (this.store.shouldShowGroup(index, this.filteredTodos())) {
                      Text(`${this.store.groupLabel(item)} · ${this.filteredGroupCount(this.store.groupLabel(item), this.filteredTodos())} 项`)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(textSecondary(this.store.isDark()))
                        .width('100%')
                        .padding({ left: 4, top: 6 })
                    }
                    TodoRow({
                      store: this.store,
                      item: item,
                      selected: this.store.selectedItem?.id === item.id,
                      onOpen: (selected: TodoItem) => this.store.selectItem(selected)
                    })
                  }
                  .width('100%')
                  .padding({ left: 12, right: 12 })
                }
                .swipeAction({
                  end: {
                    builder: () => { this.swipeEndActions(item); }
                  },
                  edgeEffect: SwipeEdgeEffect.Spring
                })
              }, (item: TodoItem, index: number) => this.rowKey(item, index, this.filteredTodos()))
            }

            ListItem() {
              Column().width('100%').height(104)
            }
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .layoutWeight(1)
        .width('100%')
        .onRefreshing(() => {
          this.refreshing = true;
          this.store.synchronize().then(() => {
            this.refreshing = false;
          }, () => {
            this.refreshing = false;
          });
        })
      }
      .width('100%')
      .height('100%')

      // 右下角单手可达实心圆形 FAB（不叠毛玻璃）
      if (this.store.selectedNav !== 'timetable' && !this.store.isGlobalSearchMode() &&
        (!this.showMenu || (!this.store.selectedItem && !this.store.selectedCourse))) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(24)
            .fontColor([Color.White])
        }
        .width(56)
        .height(56)
        .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
        .borderColor(this.store.useImmersiveGlass() ? '#4DFFFFFF' : '#00000000')
        .backgroundColor(accentFill(this.store.isDark()))
        .shadow({
          radius: 14,
          color: this.store.isDark() ? '#45000000' : '#300A59F7',
          offsetY: 6
        })
        .margin({ right: 18, bottom: this.showMenu ? 94 : 24 })
        .accessibilityText('新建待办')
        .onClick(() => this.onEdit(null))
        .transition(TransitionEffect.OPACITY
          .animation({ curve: curves.springMotion(0.32, 0.88) }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
