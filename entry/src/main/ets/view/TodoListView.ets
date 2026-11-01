import { AppStore } from '../viewmodel/AppStore';
import { TodoItem } from '../model/TodoItem';
import { CourseSummary } from '../model/Course';
import { ClassSession } from '../model/Schedule';
import { TodoColors } from './Theme';
import { TodoRow } from './TodoRow';
import { glassColor, glassMaterial } from './Glass';

@Component
export struct TodoListView {
  @ObjectLink store: AppStore;
  showMenu: boolean = false;
  onMenu: () => void = () => {};
  onEdit: (item: TodoItem | null) => void = () => {};

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
  }

  private secondaryColor(): string {
    return this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary;
  }

  private rowKey(item: TodoItem): string {
    const due = item.effectiveDueAt();
    return `${item.id}|${item.title}|${due === null ? 'n' : due}|${item.priority}|${item.subject}|` +
      `${item.courseName}|${item.status}|${item.done === null ? 'n' : item.done}|` +
      `${item.total === null ? 'n' : item.total}|${item.kind}|` +
      `${this.store.groupLabel(item)}|${this.store.groupCount(item)}`;
  }

  @Builder
  todayClass(session: ClassSession) {
    Row({ space: 12 }) {
      Column() {
        Text(session.startTime)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(TodoColors.accent)
        Text(session.endTime)
          .fontSize(10)
          .fontColor(TodoColors.tertiary)
      }
      .width(45)
      Column({ space: 3 }) {
        Text(session.name)
          .fontSize(13)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(session.location || '地点未设置')
          .fontSize(11)
          .fontColor(TodoColors.tertiary)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(glassColor(this.store.isDark()))
    .borderRadius(14)
    .systemMaterial(glassMaterial(this.store.isDark()))
  }

  @Builder
  courseRow(course: CourseSummary) {
    Row({ space: 12 }) {
      Column({ space: 5 }) {
        Text(course.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(course.className)
          .fontSize(11)
          .fontColor(TodoColors.tertiary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(course.pendingCount > 0 ? `${course.pendingCount} 个待完成` : '已全部完成')
        .fontSize(11)
        .fontColor(course.pendingCount > 0 ? TodoColors.accent : TodoColors.tertiary)
        .backgroundColor(course.pendingCount > 0
          ? (this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft) : Color.Transparent)
        .borderRadius(9)
        .padding({ left: 7, right: 7, top: 3, bottom: 3 })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.store.selectedCourse?.courseId === course.courseId && this.store.selectedCourse?.clazzId === course.clazzId
      ? (this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
      : glassColor(this.store.isDark()))
    .borderRadius(14)
    .shadow({ radius: 8, color: this.store.isDark() ? '#16000000' : '#0D000000', offsetY: 2 })
    .systemMaterial(glassMaterial(this.store.isDark()))
    .onClick(() => this.store.selectCourse(course))
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        if (this.showMenu) {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.line_3_horizontal'))
              .fontSize(19)
              .fontColor([this.textColor()])
          }
          .width(36)
          .height(36)
          .backgroundColor(Color.Transparent)
          .borderRadius(8)
          .accessibilityText('菜单')
          .accessibilityDescription('菜单')
          .onClick(() => this.onMenu())
        }
        Column({ space: 3 }) {
          Text(this.store.currentNavigation().label)
            .fontSize(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(this.store.listSubtitle())
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button({ type: ButtonType.Normal }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(14)
              .fontColor([this.store.isBusy ? TodoColors.tertiary : TodoColors.accent])
            Text(this.store.isBusy ? '同步中' : '同步')
              .fontSize(12)
              .fontColor(this.store.isBusy ? TodoColors.tertiary : TodoColors.accent)
          }
          .padding({ left: 8, right: 8 })
          .height(32)
        }
        .backgroundColor(glassColor(this.store.isDark()))
        .borderRadius(12)
        .systemMaterial(glassMaterial(this.store.isDark()))
        .enabled(!this.store.isBusy)
        .accessibilityText(this.store.isBusy ? '正在同步' : '同步')
        .onClick(() => this.store.synchronize())
        Button({ type: ButtonType.Normal }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(14)
              .fontColor([Color.White])
            Text('新建')
              .fontSize(12)
              .fontColor(Color.White)
          }
          .padding({ left: 12, right: 14 })
          .height(34)
        }
        .backgroundColor(TodoColors.accent)
        .borderRadius(12)
        .systemMaterial(glassMaterial(this.store.isDark()))
        .accessibilityText('新建待办')
        .onClick(() => this.onEdit(null))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 10 })

      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(14)
          .fontColor([TodoColors.tertiary])
        TextInput({ placeholder: '搜索标题、课程、备注或标签', text: this.store.searchText })
          .layoutWeight(1)
          .height(38)
          .fontSize(12)
          .fontColor(this.textColor())
          .placeholderColor(TodoColors.tertiary)
          .backgroundColor(Color.Transparent)
          .padding({ left: 0 })
          .onChange((value: string) => this.store.setSearchText(value))
      }
      .width('100%')
      .padding({ left: 14, right: 14 })
      .backgroundColor(glassColor(this.store.isDark()))
      .borderRadius(12)
      .systemMaterial(glassMaterial(this.store.isDark()))
      .margin({ left: 16, right: 16, bottom: 10 })
      .constraintSize({ maxWidth: '100%' })

      if (this.store.supportsGrouping()) {
        Row({ space: 8 }) {
          Text('分类')
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
          Select([{ value: '不分组' }, { value: '按来源' }, { value: '按课程' }, { value: '按优先程度' }])
            .selected(this.store.settings.listGroupModeIndex)
            .value(['不分组', '按来源', '按课程', '按优先程度'][this.store.settings.listGroupModeIndex])
            .font({ size: 11 })
            .selectedOptionFont({ size: 11 })
            .optionFont({ size: 11 })
            .fontColor(this.textColor())
            .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
            .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
            .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
            .height(32)
            .backgroundColor(glassColor(this.store.isDark()))
            .borderRadius(10)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onSelect((index: number) => this.store.setListGroupMode(index))
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })
      }

      if (this.store.isBusy) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(TodoColors.accent)
          Text(this.store.syncStage.length > 0 ? this.store.syncStage : '正在同步…')
            .fontSize(11)
            .fontColor(TodoColors.accent)
            .layoutWeight(1)
        }
        .width('92%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor(this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)
        .borderRadius(6)
        .margin({ bottom: 8 })
      } else if (this.store.statusMessage.length > 0) {
        Text(this.store.statusMessage)
          .fontSize(11)
          .fontColor(this.store.statusIsError() ? TodoColors.overdue : TodoColors.accent)
          .width('92%')
          .margin({ bottom: 8 })
      }
      if (this.store.syncWarning.length > 0) {
        Text(this.store.syncWarning)
          .fontSize(11)
          .fontColor(this.store.isDark() ? TodoColors.overdueDark : TodoColors.overdue)
          .backgroundColor(this.store.isDark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
          .padding(10)
          .width('92%')
          .borderRadius(6)
          .margin({ bottom: 8 })
      }

      Scroll() {
        Column({ space: 7 }) {
          if (this.store.selectedNav === 'myday' && this.store.todayClasses().length > 0) {
            Column({ space: 7 }) {
              Text('今日课程')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textColor())
                .width('100%')
              ForEach(this.store.todayClasses(), (session: ClassSession) => {
                this.todayClass(session)
              }, (session: ClassSession) => session.id)
            }
            .width('100%')
            .margin({ bottom: 8 })
          }

          if (this.store.selectedNav === 'course') {
            if (this.store.courses.length === 0) {
              this.emptyState('还没有学习通课程，请到设置 → 账号登录后同步')
            } else {
              ForEach(this.store.courses, (course: CourseSummary) => {
                this.courseRow(course)
              }, (course: CourseSummary) => `${course.courseId}-${course.clazzId}`)
            }
          } else if (this.store.selectedNav === 'timetable') {
            this.emptyState('课表页面')
          } else if (this.store.visibleTodos().length === 0) {
            this.todoEmptyState()
          } else {
            ForEach(this.store.visibleTodos(), (item: TodoItem, index: number) => {
              Column({ space: 6 }) {
                if (this.store.shouldShowGroup(index, this.store.visibleTodos())) {
                  Text(`${this.store.groupLabel(item)} · ${this.store.groupCount(item)} 项`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.secondaryColor())
                    .width('100%')
                    .margin({ top: 6 })
                }
                TodoRow({
                  store: this.store,
                  item: item,
                  selected: this.store.selectedItem?.id === item.id,
                  onOpen: (selected: TodoItem) => this.store.selectItem(selected)
                })
              }
              .width('100%')
            }, (item: TodoItem) => this.rowKey(item))
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 24 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)

      if (this.store.selectedNav === 'announcement' && this.store.unreadAnnouncementCount() > 0) {
        Button('全部标为已读')
          .fontSize(12)
          .fontColor(TodoColors.accent)
          .backgroundColor(Color.Transparent)
          .margin({ bottom: 8 })
          .onClick(() => this.store.markAllRead())
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 145,
      colors: this.store.isDark()
        ? [['#172033', 0], ['#232323', 0.55], ['#241E2D', 1]]
        : [['#EAF3FF', 0], ['#FAF9F8', 0.55], ['#F6F1FC', 1]]
    })
  }

  @Builder
  todoEmptyState() {
    Column({ space: 12 }) {
      Text('✓')
        .fontSize(38)
        .fontColor(TodoColors.tertiary)
      Text(this.store.todoEmptyMessage())
        .fontSize(13)
        .fontColor(TodoColors.tertiary)
        .textAlign(TextAlign.Center)
        .lineHeight(21)
    }
    .width('100%')
    .padding({ top: 70, left: 28, right: 28 })
  }

  @Builder
  emptyState(message: string) {
    Column({ space: 12 }) {
      Text('✓')
        .fontSize(38)
        .fontColor(TodoColors.tertiary)
      Text(message)
        .fontSize(13)
        .fontColor(TodoColors.tertiary)
        .textAlign(TextAlign.Center)
        .lineHeight(21)
    }
    .width('100%')
    .padding({ top: 70, left: 28, right: 28 })
  }
}
