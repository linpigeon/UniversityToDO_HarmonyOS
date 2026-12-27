import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { SymbolGlyphModifier, curves, uiMaterial } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { isValidJwUrl } from '../model/AppSettings';
import { TodoItem, TodoKind } from '../model/TodoItem';
import { ClassSession, ScheduleItem } from '../model/Schedule';
import {
  TodoColors,
  TodoRadius,
  accentPrimary,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from '../view/Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  floatingTabMaterial,
  glassBlurOptions,
  glassHighlightColor,
  navBg,
  navBlur,
  pageGradientColors,
  sheetBg,
  sheetBlur,
  toastGlassBg
} from '../view/Glass';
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
import { AcademicView } from '../view/AcademicView';
import { YktPptView } from '../view/YktPptView';
import { UtilityView } from '../view/UtilityView';
import { CampusPortalWebView } from '../view/CampusPortalWebView';
import { WidgetNavigation } from '../service/WidgetNavigation';
import { ScheduleTextImportView } from '../view/ScheduleTextImportView';
import { OnboardingView } from '../view/OnboardingView';
import { applySystemBars, registerColorModeListener, SystemBarInsets } from '../service/SystemBars';
import { registerForegroundListener } from '../service/AppLifecycle';

@Entry
@Component
struct Index {
  @State @Watch('onStoreChanged') private store: AppStore = new AppStore();
  @State private currentTabIndex: number = 0;
  @State private settingsSection: string = '';
  @State private drawerOpen: boolean = false;
  @State private tabOpacities: number[] = [1, 1, 1, 1];
  @State private tabZIndexes: number[] = [1, 0, 0, 0];
  @State private isWide: boolean = false;
  @State private editorVisible: boolean = false;
  @State private editorItem: TodoItem | null = null;
  @State private scheduleEditorVisible: boolean = false;
  @State private scheduleEditorItem: ScheduleItem | null = null;
  @State private scheduleWeekday: number = 1;
  @State private schedulePeriod: number = 0;
  @State private jwImportVisible: boolean = false;
  @State private scheduleTextImportVisible: boolean = false;
  @State private periodsEditorVisible: boolean = false;
  @State private academicWebOpen: boolean = false;
  @State private waterWebOpen: boolean = false;
  @State private portalWebOpen: boolean = false;
  @State private loginSource: string = '';
  @State private onboardingVisible: boolean = false;
  @State private settingsLegalDocVisible: boolean = false;
  @State private onboardingLegalDocVisible: boolean = false;
  @State private safeTop: number = 0;
  @State private safeBottom: number = 0;
  private minuteTimer: number = -1;
  private pendingWidgetTarget: string = '';
  private gestureStartedWithDrawer: boolean = false;
  private gestureStartX: number = -1;
  private drawerSuppressAt: number = 0;
  private gestureSuppressed: boolean = false;
  private areaWidth: number = -1;
  private areaHeight: number = -1;
  private lastStoreTabIndex: number = 0;
  private tabsControllerWithUtility: TabsController = new TabsController();
  private tabsControllerWithoutUtility: TabsController = new TabsController();
  private lastUtilityTabEnabled: boolean = false;
  private tabsMountedWithUtility: boolean = false;
  private tabsMountedWithoutUtility: boolean = false;
  private tabTransitionId: number = 0;
  private disposed: boolean = false;

  private activeTabsController(): TabsController {
    return this.store.settings.enableUtilityModule
      ? this.tabsControllerWithUtility
      : this.tabsControllerWithoutUtility;
  }

  private isActiveTabsMounted(): boolean {
    return this.store.settings.enableUtilityModule
      ? this.tabsMountedWithUtility
      : this.tabsMountedWithoutUtility;
  }

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.store.setSystemDark(context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    this.updateSystemBars();
    this.store.initialize(context)
      .then(() => {
        this.lastUtilityTabEnabled = this.store.settings.enableUtilityModule;
        this.flushPendingWidgetTarget();
        const initialTab = this.bottomTabIndex();
        this.currentTabIndex = initialTab;
        this.lastStoreTabIndex = initialTab;
        this.tabOpacities = [1, 1, 1, 1];
        this.tabZIndexes = [
          initialTab === 0 ? 1 : 0,
          initialTab === 1 ? 1 : 0,
          initialTab === 2 ? 1 : 0,
          initialTab === 3 ? 1 : 0
        ];
        this.onboardingVisible = this.store.needsOnboarding;
        if (this.store.settings.autoCheckUpdates) {
          this.store.checkUpdates().then((source: string) => {
            if (this.disposed || source.length === 0) {
              return;
            }
            AlertDialog.show({
              title: '发现新版本',
              message: source === 'market'
                ? '应用市场发现新版本，是否前往更新？'
                : `${this.store.updateMessage}。是否在后台下载并打开系统安装界面？`,
              primaryButton: { value: '稍后', action: () => {} },
              secondaryButton: { value: '更新', action: () => { this.store.installUpdate(); } }
            });
          }).catch(() => {});
        }
      })
      .catch((error: Error) => {
        this.store.statusMessage = error.message;
      });
    WidgetNavigation.register((target: string) => this.openWidgetTarget(target));
    registerColorModeListener((dark: boolean) => this.store.setSystemDark(dark));
    registerForegroundListener(() => {
      this.store.onAppForeground().catch(() => {});
    });
    this.minuteTimer = setInterval(() => {
      if (this.store.settings.themeModeIndex === 2) {
        const currentContext = getContext(this) as common.UIAbilityContext;
        this.store.setSystemDark(currentContext.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      }
      this.store.maintain().catch((error: Error) => {
        this.store.statusMessage = `后台维护失败：${error.message}`;
      });
    }, 60000);
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.store.dispose();
    WidgetNavigation.register(null);
    registerColorModeListener(null);
    registerForegroundListener(null);
    if (this.minuteTimer >= 0) {
      clearInterval(this.minuteTimer);
    }
  }

  private updateSystemBars(): void {
    const context = getContext(this) as common.UIAbilityContext;
    applySystemBars(context, this.store.isDark()).then((insets: SystemBarInsets) => {
      this.safeTop = insets.top;
      this.safeBottom = insets.bottom;
    }).catch(() => {});
  }

  private openWidgetTarget(target: string): void {
    if (target.length === 0) {
      return;
    }
    this.pendingWidgetTarget = target;
    if (!this.store.initialized) {
      return;
    }
    this.pendingWidgetTarget = '';
    this.drawerOpen = false;
    this.editorVisible = false;
    this.scheduleEditorVisible = false;
    this.jwImportVisible = false;
    this.scheduleTextImportVisible = false;
    this.periodsEditorVisible = false;
    this.academicWebOpen = false;
    this.waterWebOpen = false;
    this.portalWebOpen = false;
    this.loginSource = '';
    this.settingsSection = '';
    try {
      if (this.store.settingsOpen) {
        this.store.closeSettings();
      }
      if (target.startsWith('todo:')) {
        const id = target.substring(5);
        const item = this.store.todos.find((todo: TodoItem) => todo.id === id);
        if (item === undefined) {
          return;
        }
        this.store.selectNavigation(item.kind === TodoKind.Announcement ? 'announcement' : 'planned');
        this.store.selectItem(item);
        return;
      }
      if (target.startsWith('schedule:')) {
        const id = target.substring(9);
        this.store.selectNavigation('timetable');
        const item = this.store.schedule.items.find((entry: ScheduleItem) => entry.id === id);
        if (item === undefined) {
          return;
        }
        this.scheduleEditorItem = item;
        this.scheduleWeekday = item.weekday;
        this.schedulePeriod = item.startPeriod;
        this.scheduleEditorVisible = true;
        return;
      }
      if (target === 'myday' || target === 'planned' || target === 'announcement' || target === 'timetable') {
        this.store.selectNavigation(target);
      }
    } finally {
      this.syncTabIndexFromStore();
    }
  }

  private flushPendingWidgetTarget(): void {
    if (this.pendingWidgetTarget.length > 0) {
      this.openWidgetTarget(this.pendingWidgetTarget);
    }
  }

  private isTodoNav(nav: string): boolean {
    return nav !== 'timetable' && nav !== 'ppt' && nav !== 'utility' && nav !== 'exams';
  }

  private hasMobileFullPageOverlay(): boolean {
    return !this.isWide && !this.store.settingsOpen &&
      (this.store.selectedItem !== null || this.store.selectedNav === 'ppt' || this.store.selectedNav === 'exams');
  }

  private settingsTabIndex(): number {
    return this.store.settings.enableUtilityModule ? 3 : 2;
  }

  private bottomTabIndex(): number {
    if (this.store.isGlobalSearchMode()) {
      return 0;
    }
    if (this.store.settingsOpen) {
      return this.settingsTabIndex();
    }
    if (this.store.selectedNav === 'timetable') {
      return 1;
    }
    if (this.store.settings.enableUtilityModule && this.store.selectedNav === 'utility') {
      return 2;
    }
    return 0;
  }

  private onStoreChanged(): void {
    this.syncTabIndexFromStore();
  }

  private syncTabIndexFromStore(): void {
    const utilityEnabled = this.store.settings.enableUtilityModule;
    if (utilityEnabled !== this.lastUtilityTabEnabled) {
      this.lastUtilityTabEnabled = utilityEnabled;
      this.tabTransitionId++;
      const target = this.bottomTabIndex();
      this.currentTabIndex = target;
      this.lastStoreTabIndex = target;
      this.tabOpacities = [1, 1, 1, 1];
      this.tabZIndexes = [
        target === 0 ? 1 : 0,
        target === 1 ? 1 : 0,
        target === 2 ? 1 : 0,
        target === 3 ? 1 : 0
      ];
      return;
    }
    const target = this.bottomTabIndex();
    if (target !== this.lastStoreTabIndex) {
      this.lastStoreTabIndex = target;
      if (this.currentTabIndex !== target) {
        if (this.isActiveTabsMounted()) {
          this.activeTabsController().changeIndex(target);
        } else {
          this.currentTabIndex = target;
          this.tabOpacities = [1, 1, 1, 1];
        }
      }
    }
  }

  private shouldHideMobileTabBar(): boolean {
    if (this.isWide || !this.store.initialized || this.drawerOpen) {
      return true;
    }
    if (!this.store.settingsOpen && (this.store.selectedNav === 'exams' || this.store.selectedNav === 'ppt' ||
      this.store.selectedItem !== null || this.store.selectedCourse !== null)) {
      return true;
    }
    if (this.academicWebOpen || this.waterWebOpen || this.portalWebOpen || this.jwImportVisible ||
      this.scheduleTextImportVisible || this.onboardingVisible || this.loginSource.length > 0) {
      return true;
    }
    return false;
  }

  private shouldShowBottomNav(): boolean {
    if (this.shouldHideMobileTabBar()) {
      return false;
    }
    if (this.editorVisible || this.scheduleEditorVisible || this.periodsEditorVisible) {
      return false;
    }
    return true;
  }

  private applyBottomTabNavigation(index: number): void {
    this.drawerOpen = false;
    const settingsIdx = this.settingsTabIndex();
    if (index !== settingsIdx) {
      this.settingsSection = '';
      this.settingsLegalDocVisible = false;
    }
    this.lastStoreTabIndex = index;
    if (index === 0) {
      if (this.store.settingsOpen) {
        if (this.isTodoNav(this.store.selectedNav)) {
          this.store.closeSettings();
        } else {
          this.store.selectNavigation('myday');
        }
        return;
      }
      if (!this.isTodoNav(this.store.selectedNav) && this.store.selectedNav !== 'exams') {
        this.store.selectNavigation('myday');
      }
      return;
    }
    if (index === 1) {
      if (this.store.settingsOpen || this.store.selectedNav !== 'timetable') {
        this.store.selectNavigation('timetable');
      }
      return;
    }
    if (this.store.settings.enableUtilityModule && index === 2) {
      if (this.store.settingsOpen || this.store.selectedNav !== 'utility') {
        this.store.selectNavigation('utility');
      }
      return;
    }
    if (index === settingsIdx) {
      if (!this.store.settingsOpen) {
        this.store.openSettings();
      }
    }
  }

  private handleTabCustomTransition(from: number, to: number): TabContentAnimatedTransition | undefined {
    const maxIdx = this.store.settings.enableUtilityModule ? 3 : 2;
    if (from === to || from < 0 || to < 0 || from > maxIdx || to > maxIdx) {
      return undefined;
    }
    return {
      timeout: 600,
      transition: (proxy: TabContentTransitionProxy) => {
        const txId = ++this.tabTransitionId;
        const startOpacities = this.tabOpacities.slice();
        startOpacities[proxy.from] = 1;
        startOpacities[proxy.to] = 0;
        this.tabOpacities = startOpacities;

        const nextZ = [0, 0, 0, 0];
        nextZ[proxy.from] = 1;
        nextZ[proxy.to] = 2;
        this.tabZIndexes = nextZ;

        this.getUIContext().animateTo({
          curve: curves.springMotion(0.35, 0.88),
          onFinish: () => {
            proxy.finishTransition();
            if (txId === this.tabTransitionId) {
              this.tabOpacities = [1, 1, 1, 1];
              const settledZ = [0, 0, 0, 0];
              settledZ[proxy.to] = 1;
              this.tabZIndexes = settledZ;
            }
          }
        }, () => {
          const endOpacities = this.tabOpacities.slice();
          endOpacities[proxy.from] = 0;
          endOpacities[proxy.to] = 1;
          this.tabOpacities = endOpacities;
        });
      }
    };
  }

  pageTransition() {
    PageTransitionEnter({ curve: curves.springMotion(0.36, 0.88) })
      .opacity(0)
    PageTransitionExit({ curve: curves.springMotion(0.36, 0.88) })
      .opacity(0)
  }

  private openJwImport(): void {
    const url = this.store.settings.jwUrl.trim();
    if (url.length > 0 && !isValidJwUrl(url)) {
      this.store.statusMessage = '教务系统地址格式无效，请在导入页重新选校或修正地址';
    }
    this.jwImportVisible = true;
  }

  private makeTabBarStyle(icon: Resource, title: string): BottomTabBarStyle {
    const dark = this.store.isDark();
    const activeColor = accentPrimary(dark);
    const normalColor = textSecondary(dark);
    const symbol: TabBarSymbol = {
      normal: new SymbolGlyphModifier(icon)
        .fontSize(22)
        .fontColor([normalColor]),
      selected: new SymbolGlyphModifier(icon)
        .fontSize(22)
        .fontColor([activeColor])
    };
    return BottomTabBarStyle.of(symbol, title)
      .labelStyle({
        selectedColor: activeColor,
        unselectedColor: normalColor,
        font: { size: 10.5, weight: FontWeight.Medium }
      });
  }

  private floatingBarStyle(): FloatingTabBarStyle | undefined {
    if (this.shouldHideMobileTabBar()) {
      return undefined;
    }
    if (this.store.useImmersiveGlass()) {
      return {
        barSideMargin: 16,
        barBottomMargin: 10,
        maskColor: Color.Transparent,
        maskHeight: 0,
        systemMaterial: floatingTabMaterial(this.store.isDark()) as uiMaterial.ImmersiveMaterial
      };
    }
    return {
      barSideMargin: 16,
      barBottomMargin: 10,
      maskColor: Color.Transparent,
      maskHeight: 0
    };
  }

  private hasVisibleWallpaper(): boolean {
    return this.store.wallpaperUri().length > 0 && this.store.settings.wallpaperTransparency > 0;
  }

  onBackPress(): boolean {
    if (this.portalWebOpen) {
      this.portalWebOpen = false;
      return true;
    }
    if (this.loginSource.length > 0) {
      this.loginSource = '';
      return true;
    }
    if (this.onboardingVisible) {
      if (this.onboardingLegalDocVisible) {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
          this.onboardingLegalDocVisible = false;
        });
        return true;
      }
      this.closeOnboarding();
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
    if (this.scheduleTextImportVisible) {
      this.scheduleTextImportVisible = false;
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
      if (this.settingsLegalDocVisible) {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
          this.settingsLegalDocVisible = false;
        });
        return true;
      }
      if (this.settingsSection.length > 0) {
        this.settingsSection = '';
        return true;
      }
      this.store.closeSettings();
      this.syncTabIndexFromStore();
      return true;
    }
    if (this.store.selectedItem || this.store.selectedCourse) {
      this.store.selectItem(null);
      this.store.selectCourse(null);
      return true;
    }
    if (this.store.isGlobalSearchMode()) {
      this.store.exitGlobalSearch(true);
      this.syncTabIndexFromStore();
      return true;
    }
    if (this.store.selectedNav === 'exams' && this.academicWebOpen) {
      this.academicWebOpen = false;
      return true;
    }
    if (this.store.selectedNav === 'utility' && this.waterWebOpen) {
      this.waterWebOpen = false;
      return true;
    }
    if (this.store.selectedNav === 'timetable' || this.store.selectedNav === 'ppt' ||
      this.store.selectedNav === 'exams' || this.store.selectedNav === 'utility') {
      this.store.selectNavigation('myday');
      this.syncTabIndexFromStore();
      return true;
    }
    return false;
  }

  private closeOnboarding(): void {
    this.onboardingLegalDocVisible = false;
    this.store.finishOnboarding().then(() => {
      this.onboardingVisible = false;
    }).catch((error: Error) => {
      this.store.statusMessage = `无法保存引导状态：${error.message}`;
    });
  }

  private handleOnboardingAction(target: string): void {
    this.closeOnboarding();
    switch (target) {
      case 'accounts':
        this.store.openSettings();
        this.settingsSection = 'accounts';
        break;
      case 'timetable':
        this.store.selectNavigation('timetable');
        break;
      case 'portal':
        this.portalWebOpen = true;
        break;
      case 'cloudsync':
        this.store.openSettings();
        this.settingsSection = 'about';
        break;
      default:
        break;
    }
    this.syncTabIndexFromStore();
  }

  private nextTodayClassSummary(): string {
    const classes = this.store.todayClasses();
    if (classes.length === 0) {
      return '今日无课程';
    }
    const now = new Date();
    const nowText = `${now.getHours().toString().padStart(2, '0')}:${now.getMinutes().toString().padStart(2, '0')}`;
    const next = classes.find((session: ClassSession): boolean => session.endTime >= nowText);
    if (next !== undefined) {
      return `下节：${next.name} ${next.startTime}`;
    }
    return `今日共 ${classes.length} 节课程已结束`;
  }

  @Builder
  detailPlaceholder() {
    Column() {
      Column({ space: 12 }) {
        Text('UniversityToDo')
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.store.isDark()))
        Text('从左侧选择一条待办或课程查看详情')
          .fontSize(13)
          .fontColor(textSecondary(this.store.isDark()))

        Row({ space: 8 }) {
          Text(`今日待办 ${this.store.navCount('myday')}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(accentPrimary(this.store.isDark()))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(999)
            .backgroundColor(this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft)

          if (this.store.overdueCount() > 0) {
            Text(`已逾期 ${this.store.overdueCount()}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(overduePrimary(this.store.isDark()))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(999)
              .backgroundColor(this.store.isDark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
          }
        }
        .margin({ top: 4 })

        Text(this.nextTodayClassSummary())
          .fontSize(12)
          .fontColor(textTertiary(this.store.isDark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.store.settings.enableJwAcademic && this.store.upcomingExam() !== null) {
          Text(`近期考试：${this.store.upcomingExam()!.courseName}`)
            .fontSize(12)
            .fontColor(textSecondary(this.store.isDark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width(340)
      .padding({ left: 24, right: 24, top: 28, bottom: 28 })
      .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
      .borderRadius(TodoRadius.xl)
      .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
      .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
      .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
      .shadow({
        radius: this.store.useImmersiveGlass() ? 10 : 8,
        color: this.store.isDark() ? '#24000000' : '#0A000000',
        offsetY: 2
      })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(Color.Transparent)
    .transition(TransitionEffect.OPACITY
      .animation({ curve: curves.springMotion(0.36, 0.88) }))
  }

  @Builder
  todoEditorSheetBuilder() {
    TodoEditor({
      store: this.store,
      existing: this.editorItem,
      onClose: () => {
        this.editorVisible = false;
      }
    })
  }

  @Builder
  scheduleEditorSheetBuilder() {
    ScheduleEditor({
      store: this.store,
      existing: this.scheduleEditorItem,
      initialWeekday: this.scheduleWeekday,
      initialPeriod: this.schedulePeriod,
      onClose: () => {
        this.scheduleEditorVisible = false;
      }
    })
  }

  @Builder
  periodsEditorSheetBuilder() {
    PeriodsEditor({
      store: this.store,
      onClose: () => {
        this.periodsEditorVisible = false;
      }
    })
  }

  @Builder
  todoTabBody() {
    TodoListView({
      store: this.store,
      showMenu: true,
      onMenu: () => this.drawerOpen = true,
      onSuppressDrawerGesture: () => {
        this.drawerSuppressAt = Date.now();
      },
      onEdit: (item: TodoItem | null) => {
        this.editorItem = item;
        this.editorVisible = true;
      }
    })
  }

  @Builder
  timetableTabBody() {
    TimetableView({
      store: this.store,
      showBack: false,
      bottomPadding: 88,
      onBack: () => {
        this.store.selectNavigation('myday');
        this.syncTabIndexFromStore();
      },
      onEdit: (item: ScheduleItem | null, weekday: number, period: number) => {
        this.scheduleEditorItem = item;
        this.scheduleWeekday = weekday;
        this.schedulePeriod = period;
        this.scheduleEditorVisible = true;
      },
      onImport: () => this.openJwImport(),
      onImportText: () => this.scheduleTextImportVisible = true,
      onPeriods: () => this.periodsEditorVisible = true
    })
      .width('100%')
      .height('100%')
  }

  @Builder
  utilityTabBody() {
    UtilityView({
      store: this.store,
      bottomPadding: this.waterWebOpen ? 0 : 88,
      waterWebOpen: $waterWebOpen,
      onBack: () => {
        this.store.selectNavigation('myday');
        this.syncTabIndexFromStore();
      }
    })
  }

  @Builder
  settingsTabBody() {
    SettingsView({
      store: this.store,
      activeSection: $settingsSection,
      legalDocVisible: $settingsLegalDocVisible,
      onBack: () => {
        this.store.closeSettings();
        this.syncTabIndexFromStore();
      },
      onLogin: (source: string) => this.loginSource = source,
      onOpenPortal: () => this.portalWebOpen = true,
      onTutorial: () => this.onboardingVisible = true
    })
  }

  @Builder
  mobileTabsContent() {
    if (this.store.settings.enableUtilityModule) {
      Tabs({
        barPosition: BarPosition.End,
        index: $$this.currentTabIndex,
        controller: this.tabsControllerWithUtility
      }) {
        TabContent() {
          this.todoTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.list_bullet'), '事项'))
        .opacity(this.tabOpacities[0])
        .zIndex(this.tabZIndexes[0])

        TabContent() {
          this.timetableTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.square_grid_2x2'), '课表'))
        .opacity(this.tabOpacities[1])
        .zIndex(this.tabZIndexes[1])

        TabContent() {
          this.utilityTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.bolt'), '水电费'))
        .opacity(this.tabOpacities[2])
        .zIndex(this.tabZIndexes[2])

        TabContent() {
          this.settingsTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.gearshape'), '设置'))
        .opacity(this.tabOpacities[3])
        .zIndex(this.tabZIndexes[3])
      }
      .width('100%')
      .height('100%')
      .vertical(false)
      .scrollable(false)
      .barOverlap(true)
      .barHeight(this.shouldHideMobileTabBar() ? 0 : 58)
      .barBackgroundColor(this.store.useImmersiveGlass()
        ? Color.Transparent
        : navBg(this.store.isDark(), false))
      .barBackgroundBlurStyle(BlurStyle.NONE)
      .barFloatingStyle(this.floatingBarStyle())
      .customContentTransition((from: number, to: number) => this.handleTabCustomTransition(from, to))
      .onAppear(() => {
        this.tabsMountedWithUtility = true;
        this.tabOpacities = [1, 1, 1, 1];
      })
      .onDisAppear(() => {
        this.tabsMountedWithUtility = false;
      })
      .onTabBarClick((index: number) => {
        if (!this.store.settings.enableUtilityModule) {
          return;
        }
        this.applyBottomTabNavigation(index);
      })
      .onChange((index: number) => {
        if (!this.store.settings.enableUtilityModule) {
          return;
        }
        this.currentTabIndex = index;
        this.applyBottomTabNavigation(index);
      })
      .visibility(this.hasMobileFullPageOverlay() ? Visibility.Hidden : Visibility.Visible)
    } else {
      Tabs({
        barPosition: BarPosition.End,
        index: $$this.currentTabIndex,
        controller: this.tabsControllerWithoutUtility
      }) {
        TabContent() {
          this.todoTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.list_bullet'), '事项'))
        .opacity(this.tabOpacities[0])
        .zIndex(this.tabZIndexes[0])

        TabContent() {
          this.timetableTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.square_grid_2x2'), '课表'))
        .opacity(this.tabOpacities[1])
        .zIndex(this.tabZIndexes[1])

        TabContent() {
          this.settingsTabBody()
        }
        .tabBar(this.makeTabBarStyle($r('sys.symbol.gearshape'), '设置'))
        .opacity(this.tabOpacities[2])
        .zIndex(this.tabZIndexes[2])
      }
      .width('100%')
      .height('100%')
      .vertical(false)
      .scrollable(false)
      .barOverlap(true)
      .barHeight(this.shouldHideMobileTabBar() ? 0 : 58)
      .barBackgroundColor(this.store.useImmersiveGlass()
        ? Color.Transparent
        : navBg(this.store.isDark(), false))
      .barBackgroundBlurStyle(BlurStyle.NONE)
      .barFloatingStyle(this.floatingBarStyle())
      .customContentTransition((from: number, to: number) => this.handleTabCustomTransition(from, to))
      .onAppear(() => {
        this.tabsMountedWithoutUtility = true;
        this.tabOpacities = [1, 1, 1, 1];
      })
      .onDisAppear(() => {
        this.tabsMountedWithoutUtility = false;
      })
      .onTabBarClick((index: number) => {
        if (this.store.settings.enableUtilityModule) {
          return;
        }
        this.applyBottomTabNavigation(index);
      })
      .onChange((index: number) => {
        if (this.store.settings.enableUtilityModule) {
          return;
        }
        this.currentTabIndex = index;
        this.applyBottomTabNavigation(index);
      })
      .visibility(this.hasMobileFullPageOverlay() ? Visibility.Hidden : Visibility.Visible)
    }
  }

  build() {
    Stack() {
      if (this.hasVisibleWallpaper()) {
        Image(this.store.wallpaperUri())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(Math.max(0, Math.min(100, this.store.settings.wallpaperTransparency)) / 100)
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.store.isDark() ? '#38000000' : '#18F1F3F5')
      }

      if (this.store.useImmersiveGlass() && !this.hasVisibleWallpaper()) {
        Stack() {
          Column()
            .width(280)
            .height(280)
            .borderRadius(140)
            .backgroundColor(this.store.isDark() ? '#521E54B8' : '#6870AEFF')
            .blur(60)
            .position({ x: -60, y: -40 })
          Column()
            .width(260)
            .height(260)
            .borderRadius(130)
            .backgroundColor(this.store.isDark() ? '#4D482678' : '#62B394FF')
            .blur(60)
            .position({ x: '45%', y: '34%' })
          Column()
            .width(300)
            .height(300)
            .borderRadius(150)
            .backgroundColor(this.store.isDark() ? '#4A124E5C' : '#686CE2D2')
            .blur(60)
            .position({ x: -40, y: '68%' })
        }
        .width('100%')
        .height('100%')
        .clip(true)
        .hitTestBehavior(HitTestMode.None)
      }

      Stack() {
        if (!this.store.initialized) {
          Column({ space: 14 }) {
            Text('UniversityToDo')
              .fontSize(24)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.store.isDark()))
            Text('正在读取本地数据…')
              .fontSize(12)
              .fontColor(textTertiary(this.store.isDark()))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor(Color.Transparent)
          .transition(TransitionEffect.OPACITY
            .animation({ curve: curves.springMotion(0.36, 0.88) }))
        } else if (this.isWide) {
          Row() {
            SidebarView({
              store: this.store,
              onOpenPortal: () => this.portalWebOpen = true,
              onTutorial: () => this.onboardingVisible = true
            })
              .width(246)
            if (this.store.settingsOpen && !this.store.isGlobalSearchMode()) {
              SettingsView({
                store: this.store,
                activeSection: $settingsSection,
                legalDocVisible: $settingsLegalDocVisible,
                onBack: () => this.store.closeSettings(),
                onLogin: (source: string) => this.loginSource = source,
                onOpenPortal: () => this.portalWebOpen = true,
                onTutorial: () => this.onboardingVisible = true
              })
                .layoutWeight(1)
                .transition(TransitionEffect.OPACITY
                  .animation({ curve: curves.springMotion(0.36, 0.88) }))
            } else if (this.store.selectedNav === 'ppt' && !this.store.isGlobalSearchMode()) {
              YktPptView({
                store: this.store,
                bottomPadding: 0,
                onBack: () => this.store.selectNavigation('myday'),
                onLoginYkt: () => {
                  this.loginSource = 'ykt';
                }
              })
                .layoutWeight(1)
                .transition(TransitionEffect.OPACITY
                  .animation({ curve: curves.springMotion(0.36, 0.88) }))
            } else if (this.store.settings.enableJwAcademic && this.store.selectedNav === 'exams' &&
              !this.store.isGlobalSearchMode()) {
              AcademicView({
                store: this.store,
                bottomPadding: 0,
                webOpen: $academicWebOpen,
                onBack: () => this.store.selectNavigation('myday')
              })
                .layoutWeight(1)
                .transition(TransitionEffect.OPACITY
                  .animation({ curve: curves.springMotion(0.36, 0.88) }))
            } else if (this.store.settings.enableUtilityModule && this.store.selectedNav === 'utility' &&
              !this.store.isGlobalSearchMode()) {
              UtilityView({
                store: this.store,
                bottomPadding: 0,
                waterWebOpen: $waterWebOpen,
                onBack: () => this.store.selectNavigation('myday')
              })
                .layoutWeight(1)
                .transition(TransitionEffect.OPACITY
                  .animation({ curve: curves.springMotion(0.36, 0.88) }))
            } else if (this.store.selectedNav === 'timetable' && !this.store.isGlobalSearchMode()) {
              TimetableView({
                store: this.store,
                showBack: false,
                bottomPadding: 0,
                onBack: () => this.store.selectNavigation('myday'),
                onEdit: (item: ScheduleItem | null, weekday: number, period: number) => {
                  this.scheduleEditorItem = item;
                  this.scheduleWeekday = weekday;
                  this.schedulePeriod = period;
                  this.scheduleEditorVisible = true;
                },
                onImport: () => this.openJwImport(),
                onImportText: () => this.scheduleTextImportVisible = true,
                onPeriods: () => this.periodsEditorVisible = true
              })
                .layoutWeight(1)
                .transition(TransitionEffect.OPACITY
                  .animation({ curve: curves.springMotion(0.36, 0.88) }))
            } else {
              Row() {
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
                    .transition(TransitionEffect.OPACITY
                      .animation({ curve: curves.springMotion(0.36, 0.88) }))
                } else if (this.store.selectedCourse) {
                  CourseDetailView({ store: this.store, course: this.store.selectedCourse })
                    .layoutWeight(1)
                    .transition(TransitionEffect.OPACITY
                      .animation({ curve: curves.springMotion(0.36, 0.88) }))
                } else {
                  this.detailPlaceholder()
                }
              }
              .layoutWeight(1)
              .height('100%')
              .transition(TransitionEffect.OPACITY
                .animation({ curve: curves.springMotion(0.36, 0.88) }))
            }
          }
          .width('100%')
          .height('100%')
        } else {
          this.mobileTabsContent()

          if (!this.store.settingsOpen && this.store.selectedNav === 'ppt') {
            YktPptView({
              store: this.store,
              bottomPadding: 0,
              onBack: () => {
                this.store.selectNavigation('myday');
                this.syncTabIndexFromStore();
              },
              onLoginYkt: () => {
                this.loginSource = 'ykt';
              }
            })
              .width('100%')
              .height('100%')
              .transition(TransitionEffect.OPACITY
                .animation({ curve: curves.springMotion(0.36, 0.88) }))
          } else if (!this.store.settingsOpen && this.store.settings.enableJwAcademic && this.store.selectedNav === 'exams') {
            AcademicView({
              store: this.store,
              bottomPadding: 0,
              webOpen: $academicWebOpen,
              onBack: () => {
                this.store.selectNavigation('myday');
                this.syncTabIndexFromStore();
              }
            })
              .width('100%')
              .height('100%')
              .transition(TransitionEffect.OPACITY
                .animation({ curve: curves.springMotion(0.36, 0.88) }))
          } else if (!this.store.settingsOpen && this.store.selectedItem) {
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
                .animation({ curve: curves.springMotion(0.36, 0.88) }))
              .padding({ bottom: 0 })
          } else if (!this.store.settingsOpen && this.store.selectedCourse) {
            CourseDetailView({ store: this.store, course: this.store.selectedCourse, showBack: true })
              .transition(TransitionEffect.OPACITY
                .animation({ curve: curves.springMotion(0.36, 0.88) }))
              .padding({ bottom: 0 })
          }
        }

        if (this.onboardingVisible) {
          OnboardingView({
            store: this.store,
            legalDocVisible: $onboardingLegalDocVisible,
            onClose: () => this.closeOnboarding(),
            onLogin: (source: string) => this.loginSource = source,
            onJumpAction: (target: string) => this.handleOnboardingAction(target)
          })
            .transition(TransitionEffect.OPACITY
              .animation({ curve: curves.springMotion(0.36, 0.88) }))
        }
        if (this.loginSource.length > 0) {
          AccountLoginView({
            store: this.store,
            source: this.loginSource,
            onClose: () => this.loginSource = ''
          })
            .transition(TransitionEffect.OPACITY
              .animation({ curve: curves.springMotion(0.36, 0.88) }))
        }
        if (this.portalWebOpen) {
          CampusPortalWebView({
            store: this.store,
            onClose: () => this.portalWebOpen = false
          })
            .transition(TransitionEffect.OPACITY
              .animation({ curve: curves.springMotion(0.36, 0.88) }))
        }
        if (this.scheduleTextImportVisible) {
          ScheduleTextImportView({
            store: this.store,
            onClose: () => this.scheduleTextImportVisible = false
          })
            .transition(TransitionEffect.OPACITY
              .animation({ curve: curves.springMotion(0.36, 0.88) }))
        }

        Stack() {
          Column()
            .width(0)
            .height(0)
            .bindSheet($$this.editorVisible, this.todoEditorSheetBuilder(), {
              detents: [SheetSize.LARGE, SheetSize.MEDIUM],
              dragBar: true,
              showClose: false,
              backgroundColor: this.store.useImmersiveGlass()
                ? (this.store.isDark() ? '#F0101522' : '#F4F2F4F8')
                : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg),
              blurStyle: sheetBlur(this.store.useImmersiveGlass()),
              onDisappear: () => {
                this.editorVisible = false;
              }
            })

          Column()
            .width(0)
            .height(0)
            .bindSheet($$this.scheduleEditorVisible, this.scheduleEditorSheetBuilder(), {
              detents: [SheetSize.LARGE, SheetSize.MEDIUM],
              dragBar: true,
              showClose: false,
              backgroundColor: this.store.useImmersiveGlass()
                ? (this.store.isDark() ? '#F0101522' : '#F4F2F4F8')
                : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg),
              blurStyle: sheetBlur(this.store.useImmersiveGlass()),
              onDisappear: () => {
                this.scheduleEditorVisible = false;
              }
            })

          Column()
            .width(0)
            .height(0)
            .bindSheet($$this.periodsEditorVisible, this.periodsEditorSheetBuilder(), {
              detents: [SheetSize.LARGE, SheetSize.MEDIUM],
              dragBar: true,
              showClose: false,
              backgroundColor: this.store.useImmersiveGlass()
                ? (this.store.isDark() ? '#F0101522' : '#F4F2F4F8')
                : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg),
              blurStyle: sheetBlur(this.store.useImmersiveGlass()),
              onDisappear: () => {
                this.periodsEditorVisible = false;
              }
            })
        }
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.safeTop, bottom: this.safeBottom })

      if (this.jwImportVisible) {
        JwImportView({
          store: this.store,
          safeTop: this.safeTop,
          safeBottom: this.safeBottom,
          onClose: () => this.jwImportVisible = false
        })
          .transition(TransitionEffect.OPACITY
            .animation({ curve: curves.springMotion(0.36, 0.88) }))
      }

      if (this.drawerOpen && !this.isWide) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => this.drawerOpen = false)
          .transition(TransitionEffect.OPACITY
            .animation({ curve: curves.springMotion(0.36, 0.88) }))
        Row() {
          SidebarView({
            store: this.store,
            showMovedItems: false,
            safeTop: this.safeTop,
            safeBottom: this.safeBottom,
            onNavigate: () => {
              this.drawerOpen = false;
              this.syncTabIndexFromStore();
            },
            onOpenPortal: () => this.portalWebOpen = true,
            onTutorial: () => this.onboardingVisible = true
          })
            .width(290)
          Blank()
            .onClick(() => this.drawerOpen = false)
        }
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.OPACITY
          .animation({ curve: curves.springMotion(0.36, 0.88) }))
        .parallelGesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
            .onActionEnd((event: GestureEvent) => {
              if (this.drawerOpen && event.offsetX < -60) {
                this.drawerOpen = false;
              }
            })
        )
      }

      if (this.store.toastMessage.length > 0) {
        Column() {
          Row({ space: 12 }) {
            Text(this.store.toastMessage)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(TodoColors.toastFg)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.store.toastUndoLabel.length > 0) {
              Text(this.store.toastUndoLabel)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(TodoColors.onAccentSoftDark)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius(999)
                .backgroundColor('#22FFFFFF')
                .onClick(() => this.store.triggerToastUndo())
            }
          }
          .constraintSize({ maxWidth: 420 })
          .padding({ left: 16, right: 16, top: 11, bottom: 11 })
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(this.store.useImmersiveGlass() ? '#38FFFFFF' : '#00000000')
          .borderRadius(TodoRadius.xl)
          .backgroundColor(toastGlassBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(navBlur(this.store.useImmersiveGlass()), glassBlurOptions(true))
          .shadow({ radius: 14, color: '#30000000', offsetY: 4 })
          .hitTestBehavior(HitTestMode.Default)
        }
        .width('100%')
        .height('100%')
        .padding({
          left: 16,
          right: 16,
          bottom: this.safeBottom + (this.shouldShowBottomNav() ? 86 : 18)
        })
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
        .hitTestBehavior(HitTestMode.Transparent)
        .transition(TransitionEffect.OPACITY
          .animation({ curve: curves.springMotion(0.32, 0.88) }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.hasVisibleWallpaper()
      ? (this.store.isDark() ? '#000000' : '#FAFAFA')
      : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg))
    .linearGradient({
      angle: 160,
      colors: pageGradientColors(
        this.store.isDark(),
        this.store.useImmersiveGlass(),
        this.hasVisibleWallpaper()
      )
    })
    .onAreaChange((_: Area, area: Area) => {
      const nextWidth = Math.round(Number(area.width));
      const nextHeight = Math.round(Number(area.height));
      this.isWide = Number(area.width) >= 840;
      if (nextWidth !== this.areaWidth || nextHeight !== this.areaHeight) {
        this.areaWidth = nextWidth;
        this.areaHeight = nextHeight;
        this.updateSystemBars();
      }
    })
    .parallelGesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
        .onActionStart((event: GestureEvent) => {
          this.gestureStartedWithDrawer = this.drawerOpen;
          this.gestureSuppressed = (Date.now() - this.drawerSuppressAt) < 400;
          this.gestureStartX = event.fingerList.length > 0
            ? event.fingerList[0].globalX - event.offsetX
            : -1;
        })
        .onActionCancel(() => {
          this.gestureStartedWithDrawer = false;
          this.gestureSuppressed = false;
          this.gestureStartX = -1;
        })
        .onActionEnd((event: GestureEvent) => {
          const startedWithDrawer = this.gestureStartedWithDrawer;
          const suppressed = this.gestureSuppressed || (Date.now() - this.drawerSuppressAt) < 400;
          const startX = this.gestureStartX;
          this.gestureStartedWithDrawer = false;
          this.gestureSuppressed = false;
          this.gestureStartX = -1;
          if (suppressed || this.isWide || !this.store.initialized || this.drawerOpen || startedWithDrawer ||
            this.store.settingsOpen || this.store.isGlobalSearchMode() || this.store.selectedNav === 'timetable' ||
            this.store.selectedNav === 'ppt' || this.store.selectedNav === 'exams' ||
            this.store.selectedNav === 'utility' ||
            this.editorVisible || this.scheduleEditorVisible || this.jwImportVisible || this.portalWebOpen ||
            this.scheduleTextImportVisible || this.periodsEditorVisible || this.onboardingVisible ||
            this.loginSource.length > 0 || this.store.selectedItem !== null || this.store.selectedCourse !== null) {
            return;
          }
          if (startX > 18 && startX <= 56 && event.offsetX > 60 &&
            Math.abs(event.offsetX) > Math.abs(event.offsetY) * 1.5) {
            this.drawerOpen = true;
          }
        })
    )
  }
}
