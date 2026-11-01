import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { AppStore } from '../viewmodel/AppStore';
import { TodoItem } from '../model/TodoItem';
import { ScheduleItem } from '../model/Schedule';
import { TodoColors } from '../view/Theme';
import { TodoListView } from '../view/TodoListView';
import { TodoDetailView } from '../view/TodoDetailView';
import { CourseDetailView } from '../view/CourseDetailView';
import { SidebarView } from '../view/SidebarView';
import { TodoEditor } from '../view/TodoEditor';
import { TimetableView } from '../view/TimetableView';
import { ScheduleEditor } from '../view/ScheduleEditor';
import { SettingsView } from '../view/SettingsView';
import { AccountLoginView } from '../view/AccountLoginView';
import { JwImportView } from '../view/JwImportView';
import { PeriodsEditor } from '../view/PeriodsEditor';
import { WidgetNavigation } from '../service/WidgetNavigation';

@Entry
@Component
struct Index {
  @State private store: AppStore = new AppStore();
  @State private drawerOpen: boolean = false;
  @State private isWide: boolean = false;
  @State private editorVisible: boolean = false;
  @State private editorItem: TodoItem | null = null;
  @State private scheduleEditorVisible: boolean = false;
  @State private scheduleEditorItem: ScheduleItem | null = null;
  @State private scheduleWeekday: number = 1;
  @State private schedulePeriod: number = 0;
  @State private jwImportVisible: boolean = false;
  @State private periodsEditorVisible: boolean = false;
  @State private loginSource: string = '';
  private minuteTimer: number = -1;

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.store.setSystemDark(context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    this.store.initialize(context).catch((error: Error) => {
      this.store.statusMessage = error.message;
    });
    WidgetNavigation.register((target: string) => {
      if (target === 'myday' || target === 'planned' || target === 'announcement') {
        this.store.selectNavigation(target);
      }
    });
    this.minuteTimer = setInterval(() => {
      const currentContext = getContext(this) as common.UIAbilityContext;
      this.store.setSystemDark(currentContext.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      this.store.maintain().catch((error: Error) => {
        this.store.statusMessage = `后台维护失败：${error.message}`;
      });
    }, 60000);
  }

  aboutToDisappear(): void {
    WidgetNavigation.register(null);
    if (this.minuteTimer >= 0) {
      clearInterval(this.minuteTimer);
    }
  }

  onBackPress(): boolean {
    if (this.loginSource.length > 0) {
      this.loginSource = '';
      return true;
    }
    if (this.editorVisible) {
      this.editorVisible = false;
      return true;
    }
    if (this.scheduleEditorVisible) {
      this.scheduleEditorVisible = false;
      return true;
    }
    if (this.periodsEditorVisible) {
      this.periodsEditorVisible = false;
      return true;
    }
    if (this.jwImportVisible) {
      this.jwImportVisible = false;
      return true;
    }
    if (this.drawerOpen) {
      this.drawerOpen = false;
      return true;
    }
    if (this.store.settingsOpen) {
      this.store.closeSettings();
      return true;
    }
    if (this.store.selectedItem || this.store.selectedCourse) {
      this.store.selectItem(null);
      this.store.selectCourse(null);
      return true;
    }
    if (this.store.selectedNav === 'timetable') {
      this.store.selectNavigation('myday');
      return true;
    }
    return false;
  }

  @Builder
  detailPlaceholder() {
    Column({ space: 10 }) {
      Text('大学事项')
        .fontSize(24)
        .fontWeight(FontWeight.Medium)
        .fontColor(TodoColors.tertiary)
      Text('选择一条事项查看详情')
        .fontSize(13)
        .fontColor(TodoColors.tertiary)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.store.isDark() ? TodoColors.surfaceDark : TodoColors.surface)
  }

  build() {
    Stack() {
      if (!this.store.initialized) {
        Column({ space: 14 }) {
          Text('大学事项综合待办')
            .fontSize(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
          Text('正在读取本地数据…')
            .fontSize(12)
            .fontColor(TodoColors.tertiary)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
      } else if (this.store.settingsOpen) {
        SettingsView({
          store: this.store,
          onBack: () => this.store.closeSettings(),
          onLogin: (source: string) => this.loginSource = source
        })
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: 16 }))
            .animation({ duration: 200, curve: Curve.Friction }))
      } else if (this.store.selectedNav === 'timetable') {
        TimetableView({
          store: this.store,
          showBack: !this.isWide,
          onBack: () => this.store.selectNavigation('myday'),
          onEdit: (item: ScheduleItem | null, weekday: number, period: number) => {
            this.scheduleEditorItem = item;
            this.scheduleWeekday = weekday;
            this.schedulePeriod = period;
            this.scheduleEditorVisible = true;
          },
          onImport: () => {
            const url = this.store.settings.jwUrl.trim();
            if (url.length === 0) {
              this.store.statusMessage = '请先在设置 → 账号中填写教务系统 https 地址，再导入课表';
              this.store.openSettings();
              return;
            }
            if (!url.startsWith('https://')) {
              this.store.statusMessage = '教务系统地址必须以 https:// 开头，请先在设置中修正';
              this.store.openSettings();
              return;
            }
            this.jwImportVisible = true;
          },
          onPeriods: () => this.periodsEditorVisible = true
        })
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: 16 }))
            .animation({ duration: 200, curve: Curve.Friction }))
      } else if (this.isWide) {
        Row() {
          SidebarView({ store: this.store })
            .width(246)
          TodoListView({
            store: this.store,
            onEdit: (item: TodoItem | null) => {
              this.editorItem = item;
              this.editorVisible = true;
            }
          })
            .width(400)
          if (this.store.selectedItem) {
            TodoDetailView({
              store: this.store,
              item: this.store.selectedItem,
              onEdit: (item: TodoItem) => {
                this.editorItem = item;
                this.editorVisible = true;
              }
            })
              .layoutWeight(1)
          } else if (this.store.selectedCourse) {
            CourseDetailView({ store: this.store, course: this.store.selectedCourse })
              .layoutWeight(1)
          } else {
            this.detailPlaceholder()
          }
        }
        .width('100%')
        .height('100%')
      } else {
        TodoListView({
          store: this.store,
          showMenu: true,
          onMenu: () => this.drawerOpen = true,
          onEdit: (item: TodoItem | null) => {
            this.editorItem = item;
            this.editorVisible = true;
          }
        })
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: 16 }))
            .animation({ duration: 200, curve: Curve.Friction }))
        if (this.store.selectedItem) {
          TodoDetailView({
            store: this.store,
            item: this.store.selectedItem,
            showBack: true,
            onEdit: (item: TodoItem) => {
              this.editorItem = item;
              this.editorVisible = true;
            }
          })
            .transition(TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ x: 28 }))
              .animation({ duration: 200, curve: Curve.Friction }))
        } else if (this.store.selectedCourse) {
          CourseDetailView({ store: this.store, course: this.store.selectedCourse, showBack: true })
            .transition(TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ x: 28 }))
              .animation({ duration: 200, curve: Curve.Friction }))
        }
      }

      if (this.drawerOpen && !this.isWide) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => this.drawerOpen = false)
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 220, curve: Curve.Friction }))
        Row() {
          SidebarView({ store: this.store, onNavigate: () => this.drawerOpen = false })
            .width(290)
            .transition(TransitionEffect.translate({ x: -290 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 220, curve: Curve.Friction }))
          Blank()
            .onClick(() => this.drawerOpen = false)
        }
        .width('100%')
        .height('100%')
      }

      if (this.editorVisible) {
        TodoEditor({
          store: this.store,
          existing: this.editorItem,
          onClose: () => this.editorVisible = false
        })
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 180, curve: Curve.EaseOut }))
      }
      if (this.scheduleEditorVisible) {
        ScheduleEditor({
          store: this.store,
          existing: this.scheduleEditorItem,
          initialWeekday: this.scheduleWeekday,
          initialPeriod: this.schedulePeriod,
          onClose: () => this.scheduleEditorVisible = false
        })
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 180, curve: Curve.EaseOut }))
      }
      if (this.loginSource.length > 0) {
        AccountLoginView({
          store: this.store,
          source: this.loginSource,
          onClose: () => this.loginSource = ''
        })
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 180, curve: Curve.EaseOut }))
      }

      if (this.jwImportVisible) {
        JwImportView({
          store: this.store,
          onClose: () => this.jwImportVisible = false
        })
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: 16 }))
            .animation({ duration: 200, curve: Curve.Friction }))
      }
      if (this.periodsEditorVisible) {
        PeriodsEditor({
          store: this.store,
          onClose: () => this.periodsEditorVisible = false
        })
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 180, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_: Area, area: Area) => {
      this.isWide = Number(area.width) >= 840;
    })
  }
}
