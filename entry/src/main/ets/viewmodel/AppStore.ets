import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { AppDatabase, SyncCache } from '../data/AppDatabase';
import { AppSettings, contains, LocalState, setMarker } from '../model/AppSettings';
import { ClassSession, defaultPeriods, PeriodSlot, ScheduleFile, ScheduleItem } from '../model/Schedule';
import { CourseSummary } from '../model/Course';
import { AcademicStats, ExamCacheFile, ExamInfo, GradeCacheFile, GradeInfo } from '../model/Academic';
import {
  ElectricityCacheFile,
  ElectricityRoom,
  WaterBill,
  WaterCacheFile
} from '../model/Utility';
import { ElectricityService } from '../service/ElectricityService';
import { recordElectricitySnapshots } from '../service/ElectricityUsage';
import { WaterService } from '../service/WaterService';
import { cookieForUrl } from '../service/CookieJar';
import { ManualTodoDraft, normalizeTags, TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { computeWeekNumber, createId, dateKey, parseLocalDateTime, startOfDay } from '../common/DateUtils';
import { Timetable } from '../service/Timetable';
import { SyncService } from '../service/SyncService';
import { parseSnapshot } from '../service/ZhengfangParser';
import { ScheduleTextParser } from '../service/ScheduleTextParser';
import { ScheduleMerge, ScheduleMergeOutcome } from '../service/ScheduleMerge';
import { TodoGrouping } from '../service/TodoGrouping';
import { BackgroundSyncService } from '../service/BackgroundSyncService';
import { BackupService } from '../service/BackupService';
import { SyncLockService } from '../service/SyncLockService';
import { pushTokenHub } from '../service/PushTokenHub';
import { maskPushToken, PushTokenState, PushTokenStatus } from '../service/PushTokenState';
import { CloudPushRegistration, CloudPushService, hasCloudPushSource, normalizeCloudPushUrl } from '../service/CloudPushService';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { isWallpaperPath } from '../service/Wallpaper';
import { VisibleListCache } from '../service/VisibleListCache';
import { DirectLoginService } from '../service/DirectLoginService';
import { PlatformCredential } from '../service/CredentialStore';
import { selectIdentityName } from '../service/IdentitySelection';
import { finishRestore } from '../service/RestoreCompletion';
import { checkAppUpdate, downloadGitCodeUpdate, openDownloadedUpdate, showMarketUpdate, UpdateChoice } from '../service/UpdateService';
import { GITCODE_RELEASE_PAGE } from '../service/UpdateMetadata';
import { applyAppColorMode, applySystemBars } from '../service/SystemBars';
import { CourseLiveViewService } from '../service/CourseLiveViewService';
import { buildCourseTimeline } from '../service/CourseTimeline';
import {
  WatchBridge,
  WatchClassPayload,
  WatchSnapshot,
  WatchTodoPayload,
  watchSyncService,
  watchText
} from '../service/WatchSyncService';

const GITHUB_REPO_PAGE: string = 'https://github.com/linpigeon/UniversityToDO_HarmonyOS';
const SYNC_TIMEOUT_MS: number = 120000;
const SYNC_TIMEOUT_SECONDS: number = 120;
let cachedWallpaperKey: string = '';
let cachedWallpaperUriValue: string = '';

class AppWatchBridge implements WatchBridge {
  private store: AppStore;

  constructor(store: AppStore) {
    this.store = store;
  }

  createSnapshot(): WatchSnapshot {
    return this.store.createWatchSnapshot();
  }

  async setDone(id: string): Promise<void> {
    const item = this.store.todos.find((todo: TodoItem) => todo.id === id);
    if (!item) {
      throw new Error('待办已不存在，请重新同步');
    }
    if (!this.store.isDone(item)) {
      await this.store.toggleDone(item);
      if (!this.store.isDone(item)) {
        throw new Error('完成状态保存失败，请重试');
      }
    }
  }

  setStatus(message: string): void {
    this.store.applyWatchStatus(message);
  }
}

export class NavigationItem {
  key: string = '';
  label: string = '';
  description: string = '';

  constructor(key: string, label: string, description: string) {
    this.key = key;
    this.label = label;
    this.description = description;
  }
}

@Observed
export class AppStore {
  readonly navigation: NavigationItem[] = [
    new NavigationItem('myday', '我的一天', '今天到期、已逾期和手动加入的事项'),
    new NavigationItem('planned', '计划内', '所有带截止时间的事项'),
    new NavigationItem('homework', '作业', '三个平台与自建的作业'),
    new NavigationItem('course', '学习通网课', '按课程查看未完成任务点'),
    new NavigationItem('timetable', '课表', '本周课程与今日安排'),
    new NavigationItem('exams', '考试与成绩', '教务考试安排、成绩与学分'),
    new NavigationItem('utility', '宿舍水电费', '电费查询与水费账单'),
    new NavigationItem('announcement', '公告', '雨课堂课程公告'),
    new NavigationItem('completed', '已完成', '服务端完成与本地勾选项'),
    new NavigationItem('all', '全部', '全部待办与公告')
  ];

  private database: AppDatabase = new AppDatabase();
  private syncService: SyncService = new SyncService();
  private directLoginService: DirectLoginService = new DirectLoginService();
  private courseLiveViewService: CourseLiveViewService = new CourseLiveViewService();
  private allowLiveView: boolean = true;
  private liveViewBusy: boolean = false;
  private coursePreviewUntil: number = 0;
  liveViewStatus: string = '';
  private context: common.UIAbilityContext | null = null;
  private appContext: common.Context | null = null;
  private cache: SyncCache = new SyncCache();
  private manualTodos: TodoItem[] = [];
  private remoteTodos: TodoItem[] = [];
  private visibleListCache: VisibleListCache<TodoItem> = new VisibleListCache<TodoItem>();
  private lastSyncAttemptAt: number = 0;
  private reminderDay: string = dateKey(new Date());
  private localStateChain: Promise<void> = Promise.resolve();

  settings: AppSettings = new AppSettings();
  localState: LocalState = new LocalState();
  schedule: ScheduleFile = new ScheduleFile();
  examCache: ExamCacheFile = new ExamCacheFile();
  gradeCache: GradeCacheFile = new GradeCacheFile();
  electricityCache: ElectricityCacheFile = new ElectricityCacheFile();
  waterCache: WaterCacheFile = new WaterCacheFile();
  academicYear: number = 2026;
  academicSemester: number = 1;
  electricityBusy: boolean = false;
  electricityStatus: string = '输入学号后查询宿舍电费';
  utilityTab: number = 0;
  todos: TodoItem[] = [];
  courses: CourseSummary[] = [];
  selectedNav: string = 'myday';
  selectedItem: TodoItem | null = null;
  selectedCourse: CourseSummary | null = null;
  settingsOpen: boolean = false;
  initialized: boolean = false;
  needsOnboarding: boolean = false;
  identityNames: Record<string, string> = {};
  credentialSources: Record<string, boolean> = {};
  isBusy: boolean = false;
  searchText: string = '';
  statusMessage: string = '';
  dataReadOnlyWarning: string = '';
  syncWarning: string = '';
  syncStage: string = '';
  revision: number = 0;
  lastSyncedAt: number = 0;
  currentWeek: number = 1;
  weekAnchor: Date = new Date();
  systemDark: boolean = false;
  notificationEnabled: boolean = false;
  notificationStatusChecked: boolean = false;
  backgroundSyncStatus: string = '';
  pushTokenStatus: number = PushTokenStatus.IDLE;
  pushTokenMasked: string = '';
  pushTokenMessage: string = '';
  cloudPushApiKey: string = '';
  cloudPushStatus: string = '云推送未启用';
  cloudPushBusy: boolean = false;
  watchStatus: string = '尚未同步';
  watchBusy: boolean = false;
  currentVersion: string = '';
  updateMessage: string = '';
  updateBusy: boolean = false;
  private updateChoice: UpdateChoice = new UpdateChoice();
  private pushTokenFull: string = '';
  private cloudPushRegisteredUrl: string = '';
  private cloudPushPending: boolean = false;
  private syncRunId: number = 0;
  private syncLock: SyncLockService | null = null;
  toastMessage: string = '';
  toastUndoLabel: string = '';
  private toastTimer: number = -1;
  private toastUndoAction: (() => void) | null = null;

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    await this.initializeInternal(context, false);
  }

  async initializeBackground(context: common.Context): Promise<void> {
    await this.initializeInternal(context, true);
  }

  private async initializeInternal(context: common.Context, background: boolean): Promise<void> {
    this.appContext = context;
    if (this.initialized) {
      return;
    }
    this.allowLiveView = true;
    try {
      this.currentVersion = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
    } catch (_) {
      this.currentVersion = '';
    }
    await this.database.initialize(context);
    this.dataReadOnlyWarning = this.database.readOnlyWarning();
    if (!background && this.dataReadOnlyWarning.length === 0) {
      this.needsOnboarding = await this.database.prepareOnboarding();
    }
    this.settings = this.database.loadSettings();
    if (!background && this.context) {
      applyAppColorMode(this.context, this.settings.themeModeIndex);
      applySystemBars(this.context, this.isDark()).catch(() => {});
    }
    this.cloudPushRegisteredUrl = this.settings.cloudPushEnabled ? this.settings.cloudPushUrl : '';
    for (const source of ['jw', 'ykt', 'chaoxing', 'pigai']) {
      this.identityNames[source] = this.database.loadIdentity(source);
    }
    for (const source of ['ykt', 'chaoxing', 'pigai', 'jw', 'water']) {
      try {
        this.credentialSources[source] = await this.database.readCredential(source) !== null;
      } catch (_) {
        this.credentialSources[source] = false;
      }
    }
    this.localState = this.database.loadLocalState();
    this.manualTodos = this.database.loadManualTodos();
    this.cache = this.database.loadCache();
    this.remoteTodos = this.cache.items;
    this.courses = this.cache.courses;
    this.lastSyncedAt = this.cache.syncedAt;
    this.schedule = this.database.loadSchedule();
    if (this.schedule.periods.length === 0) {
      this.schedule.periods = defaultPeriods();
    }
    this.examCache = this.database.loadExamCache();
    this.gradeCache = this.database.loadGradeCache();
    this.electricityCache = this.database.loadElectricityCache();
    if (this.electricityCache.rooms.length > 0) {
      this.electricityStatus = '本地缓存，点击刷新更新';
    }
    this.reclassifyWaterCache(this.database.loadWaterCache());
    this.academicYear = this.examCache.lastAcademicYear > 0
      ? this.examCache.lastAcademicYear : Math.floor(this.settings.term / 100);
    this.academicSemester = this.examCache.lastSemester > 0
      ? this.examCache.lastSemester : Math.max(1, Math.min(3, this.settings.term % 100));
    this.currentWeek = Math.max(1, Math.min(30, computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1));
    this.rebuildTodos();
    if (!background) {
      this.backgroundSyncStatus = await BackgroundSyncService.configure(this.settings.normalizedAutoRefreshMinutes());
      pushTokenHub.attach((state: PushTokenState) => this.applyPushTokenState(state));
      const storedPushToken = await this.database.loadPushToken();
      if (storedPushToken.length > 0 && this.pushTokenFull.length === 0) {
        this.pushTokenFull = storedPushToken;
        this.pushTokenMasked = maskPushToken(storedPushToken);
        this.pushTokenStatus = PushTokenStatus.READY;
      }
      this.cloudPushApiKey = await this.database.loadCloudPushApiKey();
      this.cloudPushStatus = this.settings.cloudPushEnabled ? '云推送已启用，正在同步配置…' : '云推送未启用';
      pushTokenHub.requestToken();
    } else if (this.settings.cloudPushEnabled) {
      const storedPushToken = await this.database.loadPushToken();
      if (storedPushToken.length > 0 && this.pushTokenFull.length === 0) {
        this.pushTokenFull = storedPushToken;
        this.pushTokenMasked = maskPushToken(storedPushToken);
        this.pushTokenStatus = PushTokenStatus.READY;
      }
      this.cloudPushApiKey = await this.database.loadCloudPushApiKey();
    }
    this.initialized = true;
    if (!background && this.context !== null) {
      watchSyncService.trySilentRegister(this.context, this.settings.watchBundleName,
        this.settings.watchFingerprint, new AppWatchBridge(this)).catch(() => {});
    }
    await this.refreshReminders();
    const sessionWarning = this.database.takeSessionWarning();
    this.notify();
    if (this.hasAnySession()) {
      await this.synchronize();
    }
    if (sessionWarning.length > 0) {
      this.statusMessage = sessionWarning;
      this.notify();
    }
    if (this.settings.cloudPushEnabled) {
      if (!background || (this.pushTokenFull.length > 0 && this.cloudPushApiKey.length > 0 &&
        this.settings.cloudPushDeviceId.length > 0)) {
        await this.syncCloudPushRegistration();
      }
    }
  }

  private notify(): void {
    this.revision++;
  }

  async refreshCourseLiveView(): Promise<void> {
    if (!this.allowLiveView || this.liveViewBusy) return;
    if (Date.now() < this.coursePreviewUntil && this.settings.courseLiveViewEnabled) return;
    this.coursePreviewUntil = 0;
    this.liveViewBusy = true;
    try {
      const timeline = this.settings.courseLiveViewEnabled ? buildCourseTimeline(this.todayClasses(), Date.now()) : null;
      this.liveViewStatus = await this.courseLiveViewService.synchronize(timeline);
    } catch (error) {
      this.liveViewStatus = `课程实况窗更新失败：${this.errorMessage(error)}`;
    } finally {
      this.liveViewBusy = false;
      this.notify();
    }
  }

  isCourseLiveViewPreviewActive(): boolean {
    return Date.now() < this.coursePreviewUntil;
  }

  async previewCourseLiveView(mode: 'current' | 'upcoming' = 'current'): Promise<string> {
    if (!this.settings.courseLiveViewEnabled) return '请先开启课程实况窗';
    if (!this.allowLiveView || this.liveViewBusy) return '课程实况窗正在更新，请稍后重试';
    const now = Date.now();
    const start = mode === 'upcoming' ? new Date(now + 15 * 60000) : new Date(now - 12 * 60000);
    const end = mode === 'upcoming' ? new Date(now + 115 * 60000) : new Date(now + 38 * 60000);
    const session = new ClassSession();
    session.id = 'course-live-view-preview';
    session.scheduleItemId = 'course-live-view-preview';
    session.name = '信号与系统';
    session.teacher = '邱杨';
    session.location = '六教 M206';
    session.date = dateKey(start);
    session.startTime = start.toTimeString().substring(0, 5);
    session.endTime = end.toTimeString().substring(0, 5);
    const timeline = buildCourseTimeline([session], now);
    if (timeline === null) return '预览创建失败，请稍后重试';
    timeline.aliveSeconds = 300;
    this.coursePreviewUntil = now + 300000;
    this.liveViewBusy = true;
    try {
      this.liveViewStatus = await this.courseLiveViewService.synchronize(timeline, true);
      if (this.liveViewStatus.length > 0) {
        this.coursePreviewUntil = 0;
        return this.liveViewStatus;
      }
      return mode === 'upcoming'
        ? '课前样式预览已显示，可查看状态栏胶囊、通知中心和锁屏；约 5 分钟后恢复真实课程状态'
        : '课中样式预览已显示，可查看状态栏胶囊、通知中心和锁屏；约 5 分钟后恢复真实课程状态';
    } catch (error) {
      this.coursePreviewUntil = 0;
      this.liveViewStatus = `课程实况窗预览失败：${this.errorMessage(error)}`;
      return this.liveViewStatus;
    } finally {
      this.liveViewBusy = false;
      this.notify();
    }
  }

  async stopCourseLiveViewPreview(): Promise<string> {
    this.coursePreviewUntil = 0;
    if (this.liveViewBusy) return '课程实况窗正在更新，请稍后重试';
    this.liveViewBusy = true;
    try {
      const stopError = await this.courseLiveViewService.forceStop();
      if (stopError.length > 0) {
        this.liveViewStatus = stopError;
        return stopError;
      }
      if (this.settings.courseLiveViewEnabled) {
        const timeline = buildCourseTimeline(this.todayClasses(), Date.now());
        if (timeline !== null) {
          this.liveViewStatus = await this.courseLiveViewService.synchronize(timeline);
          if (this.liveViewStatus.length > 0) {
            return this.liveViewStatus;
          }
        } else {
          this.liveViewStatus = '';
        }
      } else {
        this.liveViewStatus = '';
      }
      return '已结束实况窗预览';
    } catch (error) {
      this.liveViewStatus = `结束实况窗预览失败：${this.errorMessage(error)}`;
      return this.liveViewStatus;
    } finally {
      this.liveViewBusy = false;
      this.notify();
    }
  }

  async finishOnboarding(): Promise<void> {
    if (this.needsOnboarding) {
      await this.database.finishOnboarding();
    }
    this.needsOnboarding = false;
    this.notify();
  }

  hasAvailableUpdate(): boolean {
    return this.updateChoice.source.length > 0;
  }

  availableUpdateVersion(): string {
    return this.updateChoice.version.trim();
  }

  async checkUpdates(): Promise<string> {
    if (!this.context || this.updateBusy) return '';
    this.updateBusy = true;
    this.updateMessage = '正在检查更新…';
    this.notify();
    try {
      this.updateChoice = await checkAppUpdate(this.context);
      if (this.updateChoice.source === 'market') {
        this.updateMessage = this.updateChoice.version ? `应用市场有新版本 ${this.updateChoice.version}` : '应用市场有新版本';
      } else if (this.updateChoice.source === 'gitcode') {
        this.updateMessage = `GitCode 有新版本 ${this.updateChoice.version}`;
      } else {
        this.updateMessage = this.updateChoice.note || '没有发现可用的新版本';
      }
      return this.updateChoice.source;
    } catch (error) {
      this.updateMessage = `检查更新失败：${(error as Error).message}`;
      return '';
    } finally {
      this.updateBusy = false;
      this.notify();
    }
  }

  async installUpdate(): Promise<void> {
    if (!this.context || this.updateBusy) return;
    this.updateBusy = true;
    this.notify();
    try {
      if (this.updateChoice.source === 'market') {
        await showMarketUpdate(this.context);
        this.updateMessage = '请按应用市场提示完成更新';
      } else if (this.updateChoice.source === 'gitcode') {
        this.updateMessage = '正在后台下载更新，您可以继续使用应用';
        this.notify();
        const path = await downloadGitCodeUpdate(this.context, this.updateChoice.url);
        this.updateMessage = '下载完成，正在打开系统安装界面';
        this.notify();
        try {
          await openDownloadedUpdate(this.context, path);
          this.updateMessage = '请在系统安装界面确认覆盖更新';
        } catch (_) {
          this.updateMessage = '更新已下载，但无法打开安装界面；可前往 GitCode 下载页面安装';
        }
      }
    } catch (error) {
      this.updateMessage = `更新失败：${(error as Error).message}`;
    } finally {
      this.updateBusy = false;
      this.notify();
    }
  }

  async openUpdateReleasePage(): Promise<void> {
    await this.openLink(GITCODE_RELEASE_PAGE);
  }

  async openGitHubRepoPage(): Promise<void> {
    await this.openLink(GITHUB_REPO_PAGE);
  }

  isDark(): boolean {
    return this.settings.themeModeIndex === 1 || (this.settings.themeModeIndex === 2 && this.systemDark);
  }

  useImmersiveGlass(): boolean {
    return this.settings.immersiveGlassEnabled;
  }

  async setImmersiveGlass(enabled: boolean): Promise<string> {
    const next = AppSettings.from(this.settings);
    next.immersiveGlassEnabled = enabled;
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      this.notify();
      return '';
    } catch (error) {
      return `保存设置失败：${this.errorMessage(error)}`;
    }
  }

  showToast(message: string, undoLabel: string = '', onUndo: (() => void) | null = null): void {
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    this.toastMessage = message;
    this.toastUndoLabel = undoLabel;
    this.toastUndoAction = onUndo;
    if (message.trim().length > 0) {
      this.toastTimer = setTimeout(() => {
        this.clearToast();
      }, 2500);
    }
    this.notify();
  }

  clearToast(): void {
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    if (this.toastMessage.length > 0 || this.toastUndoLabel.length > 0 || this.toastUndoAction !== null) {
      this.toastMessage = '';
      this.toastUndoLabel = '';
      this.toastUndoAction = null;
      this.notify();
    }
  }

  triggerToastUndo(): void {
    const action = this.toastUndoAction;
    this.clearToast();
    if (action !== null) {
      action();
    }
  }

  connectedPlatformCount(): number {
    let count = 0;
    for (const source of ['ykt', 'chaoxing', 'pigai', 'jw', 'water']) {
      if (this.hasSession(source)) {
        count++;
      }
    }
    return count;
  }

  overdueCount(): number {
    const now = Date.now();
    return this.todos.filter((item: TodoItem): boolean =>
      item.kind !== TodoKind.Announcement &&
      item.status !== TodoStatus.Completed &&
      !this.isDone(item) &&
      item.isOverdue(now)
    ).length;
  }

  upcomingExam(): ExamInfo | null {
    const now = Date.now();
    let nearest: ExamInfo | null = null;
    for (const exam of this.examCache.items) {
      if (exam.startAt > now && (nearest === null || exam.startAt < nearest.startAt)) {
        nearest = exam;
      }
    }
    return nearest;
  }

  statusIsError(): boolean {
    return this.statusMessage.indexOf('失败') >= 0 || this.statusMessage.indexOf('超时') >= 0 ||
      this.statusMessage.indexOf('未完成') >= 0;
  }

  setSystemDark(value: boolean): void {
    if (this.initialized && this.settings.themeModeIndex !== 2) {
      return;
    }
    if (this.systemDark !== value) {
      this.systemDark = value;
      if (this.context) {
        applySystemBars(this.context, this.isDark()).catch(() => {});
      }
      this.notify();
    }
  }

  currentNavigation(): NavigationItem {
    return this.navigation.find((item: NavigationItem) => item.key === this.selectedNav) ?? this.navigation[0];
  }

  selectNavigation(key: string): void {
    this.selectedNav = key;
    if (key === 'utility') this.utilityTab = 0;
    this.selectedItem = null;
    this.selectedCourse = null;
    this.settingsOpen = false;
    this.searchText = '';
    this.notify();
  }

  openUtility(tab: number): void {
    this.selectNavigation('utility');
    this.utilityTab = tab > 0 ? 1 : 0;
    this.notify();
  }

  openSettings(): void {
    this.settingsOpen = true;
    this.selectedItem = null;
    this.selectedCourse = null;
    this.notify();
  }

  closeSettings(): void {
    this.settingsOpen = false;
    this.notify();
  }

  selectItem(item: TodoItem | null): void {
    this.selectedItem = item;
    this.selectedCourse = null;
    this.notify();
  }

  selectCourse(course: CourseSummary | null): void {
    this.selectedCourse = course;
    this.selectedItem = null;
    this.notify();
  }

  setSearchText(value: string): void {
    this.searchText = value;
    this.notify();
  }

  isDone(item: TodoItem): boolean {
    return item.kind === TodoKind.Announcement
      ? contains(this.localState.readAnnouncements, item.id)
      : contains(this.localState.done, item.id);
  }

  isStarred(item: TodoItem): boolean {
    return contains(this.localState.starred, item.id);
  }

  isInMyDay(item: TodoItem): boolean {
    return contains(this.localState.inMyDay, item.id);
  }

  private matches(item: TodoItem, keyword: string): boolean {
    if (keyword.length === 0) {
      return true;
    }
    const lower = keyword.toLowerCase();
    return item.title.toLowerCase().includes(lower) || item.courseName.toLowerCase().includes(lower) ||
      item.subject.toLowerCase().includes(lower) || item.note.toLowerCase().includes(lower) ||
      item.tags.some((tag: string) => tag.toLowerCase().includes(lower));
  }

  visibleTodos(): TodoItem[] {
    return this.visibleListCache.items(this.revision,
      (): TodoItem[] => TodoGrouping.regroup(this.collectVisible(this.selectedNav, this.searchText.trim()), this.groupMode()),
      (item: TodoItem): string => this.groupLabel(item));
  }

  private collectVisible(nav: string, keyword: string): TodoItem[] {
    const now = Date.now();
    const today = startOfDay(now);
    let items = this.todos.filter((item: TodoItem) => this.matches(item, keyword));
    switch (nav) {
      case 'myday':
        items = items.filter((item: TodoItem) => item.kind !== TodoKind.Announcement &&
          item.status !== TodoStatus.Completed && !(item.kind === TodoKind.Custom && this.isDone(item)) &&
          (this.isInMyDay(item) ||
          (item.effectiveDueAt() !== null && startOfDay(item.effectiveDueAt() as number) <= today)));
        items.sort((left: TodoItem, right: TodoItem) => this.compareDue(left, right));
        break;
      case 'planned':
        items = items.filter((item: TodoItem) => item.effectiveDueAt() !== null &&
          item.status !== TodoStatus.Completed && !(item.kind === TodoKind.Custom && this.isDone(item)));
        items = this.orderItems(items);
        break;
      case 'homework':
        items = items.filter((item: TodoItem) => item.kind === TodoKind.Homework);
        items.sort((left: TodoItem, right: TodoItem) => {
          const status = Number(left.status === TodoStatus.Completed) - Number(right.status === TodoStatus.Completed);
          return status !== 0 ? status : this.compareByPreference(left, right);
        });
        break;
      case 'announcement':
        items = items.filter((item: TodoItem) => item.kind === TodoKind.Announcement);
        items.sort((left: TodoItem, right: TodoItem) => {
          const read = Number(this.isDone(left)) - Number(this.isDone(right));
          return read !== 0 ? read : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
        });
        break;
      case 'completed':
        items = items.filter((item: TodoItem) =>
          (item.kind === TodoKind.Homework && item.status === TodoStatus.Completed) ||
          (item.kind === TodoKind.Custom && this.isDone(item)));
        items.sort((left: TodoItem, right: TodoItem) =>
          (right.effectiveDueAt() ?? 0) - (left.effectiveDueAt() ?? 0));
        break;
      case 'all':
        items = items.filter((item: TodoItem) => !(item.kind === TodoKind.Homework && item.status === TodoStatus.Completed));
        items.sort((left: TodoItem, right: TodoItem) => this.compareDue(left, right));
        break;
      default:
        return [];
    }
    if (this.settings.hideLocallyDone && nav !== 'completed' && nav !== 'announcement') {
      items = items.filter((item: TodoItem) => item.kind !== TodoKind.Homework || !this.isDone(item));
    }
    return items;
  }

  private orderItems(items: TodoItem[]): TodoItem[] {
    items.sort((left: TodoItem, right: TodoItem) => this.compareByPreference(left, right));
    return items;
  }

  private compareByPreference(left: TodoItem, right: TodoItem): number {
    if (this.settings.listSortModeIndex === 1) {
      const priority = right.priorityAt() - left.priorityAt();
      return priority !== 0 ? priority : this.compareDue(left, right);
    }
    const due = this.compareDue(left, right);
    return due !== 0 ? due : right.priorityAt() - left.priorityAt();
  }

  private compareDue(left: TodoItem, right: TodoItem): number {
    return (left.effectiveDueAt() ?? Number.MAX_SAFE_INTEGER) - (right.effectiveDueAt() ?? Number.MAX_SAFE_INTEGER);
  }

  private groupMode(): number {
    return TodoGrouping.supports(this.selectedNav)
      ? TodoGrouping.normalize(this.settings.listGroupModeIndex) : 0;
  }

  supportsGrouping(): boolean {
    return TodoGrouping.supports(this.selectedNav);
  }

  setListGroupMode(index: number): void {
    const mode = TodoGrouping.normalize(index);
    if (this.settings.listGroupModeIndex === mode) {
      return;
    }
    this.settings.listGroupModeIndex = mode;
    this.notify();
    this.updateSettings(false).then((message: string) => {
      if (message.length > 0) {
        this.statusMessage = message;
        this.notify();
      }
    });
  }

  groupLabel(item: TodoItem): string {
    return TodoGrouping.label(item, this.groupMode());
  }

  shouldShowGroup(index: number, items: TodoItem[]): boolean {
    if (index < 0 || index >= items.length) {
      return false;
    }
    const label = this.groupLabel(items[index]);
    return label.length > 0 && (index === 0 || this.groupLabel(items[index - 1]) !== label);
  }

  groupCount(item: TodoItem): number {
    this.visibleTodos();
    return this.visibleListCache.count(this.groupLabel(item));
  }

  navCount(key: string): number {
    if (key === 'course') {
      return this.courses.filter((course: CourseSummary) => course.pendingCount > 0).length;
    }
    if (key === 'timetable' || key === 'exams' || key === 'utility') {
      return 0;
    }
    return this.collectVisible(key, '').length;
  }

  unreadAnnouncementCount(): number {
    return this.todos.filter((item: TodoItem) =>
      item.kind === TodoKind.Announcement && !this.isDone(item)).length;
  }

  todoEmptyMessage(): string {
    const keyword = this.searchText.trim();
    return keyword.length > 0 ? `没有匹配“${keyword}”的事项` : '暂无事项，点击 + 新建';
  }

  listSubtitle(): string {
    if (this.selectedNav === 'course') {
      const pending = this.courses.filter((course: CourseSummary) => course.pendingCount > 0).length;
      return `${this.courses.length} 门课程 · ${pending} 门有待完成任务点`;
    }
    const count = this.visibleTodos().length;
    const overdue = this.visibleTodos().filter((item: TodoItem) => item.isOverdue(Date.now()) && !this.isDone(item)).length;
    return overdue > 0 ? `${count} 项 · ${overdue} 项已逾期` : `${count} 项`;
  }

  todayClasses(): ClassSession[] {
    return Timetable.sessionsForDate(this.schedule.items, this.schedule.periods, new Date(),
      this.settings.termStartDate, this.settings.term);
  }

  weekClasses(weekday: number): ScheduleItem[] {
    return Timetable.forWeek(this.schedule.items, this.currentWeek, this.settings.term)
      .filter((item: ScheduleItem) => item.weekday === weekday)
      .sort((left: ScheduleItem, right: ScheduleItem) => left.startPeriod - right.startPeriod);
  }

  shiftWeek(delta: number): void {
    const nextWeek = Math.max(1, Math.min(30, this.currentWeek + delta));
    const actualDelta = nextWeek - this.currentWeek;
    this.currentWeek = nextWeek;
    this.weekAnchor.setDate(this.weekAnchor.getDate() + actualDelta * 7);
    this.notify();
  }

  goCurrentWeek(): void {
    this.currentWeek = Math.max(1, Math.min(30, computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1));
    this.weekAnchor = new Date();
    this.notify();
  }

  private enqueueLocalState(mutate: (next: LocalState) => boolean, refreshReminders: boolean = false): Promise<void> {
    const task = this.localStateChain.catch((): void => {}).then(async (): Promise<void> => {
      const next = LocalState.from(this.localState);
      const changed = mutate(next);
      if (!changed) {
        return;
      }
      try {
        await this.database.saveLocalState(next);
        this.localState = next;
        if (refreshReminders) {
          await this.refreshReminders();
        }
      } catch (error) {
        this.statusMessage = `保存失败：${this.errorMessage(error)}`;
      }
      this.notify();
    });
    this.localStateChain = task.catch((): void => {});
    return task;
  }

  toggleDone(item: TodoItem): Promise<void> {
    return this.enqueueLocalState((next: LocalState): boolean => {
      const enabled = !this.isDone(item);
      if (item.kind === TodoKind.Announcement) {
        next.readAnnouncements = setMarker(next.readAnnouncements, item.id, enabled);
      } else {
        next.done = setMarker(next.done, item.id, enabled);
      }
      return true;
    }, true);
  }

  toggleStar(item: TodoItem): Promise<void> {
    return this.enqueueLocalState((next: LocalState): boolean => {
      next.starred = setMarker(next.starred, item.id, !this.isStarred(item));
      return true;
    }, false);
  }

  toggleMyDay(item: TodoItem): Promise<void> {
    return this.enqueueLocalState((next: LocalState): boolean => {
      next.inMyDay = setMarker(next.inMyDay, item.id, !this.isInMyDay(item));
      return true;
    }, false);
  }

  markAllRead(): Promise<void> {
    return this.enqueueLocalState((next: LocalState): boolean => {
      const unread = this.todos.filter((item: TodoItem) => item.kind === TodoKind.Announcement && !this.isDone(item));
      if (unread.length === 0) {
        return false;
      }
      for (const item of unread) {
        next.readAnnouncements = setMarker(next.readAnnouncements, item.id, true);
      }
      return true;
    }, false);
  }

  async saveManualTodo(draft: ManualTodoDraft, existing: TodoItem | null): Promise<string> {
    const title = draft.title.trim();
    if (title.length === 0) {
      return '标题不能为空';
    }
    if (draft.dueAt !== null && draft.remindAt !== null && draft.remindAt > draft.dueAt) {
      return '提醒时间不能晚于截止时间';
    }
    const item = existing ? TodoItem.from(existing) : new TodoItem();
    if (!existing) {
      item.id = createId('man-');
      item.kind = TodoKind.Custom;
      item.status = TodoStatus.NotStarted;
    }
    item.title = title;
    item.dueAt = draft.dueAt;
    item.remindAt = draft.remindAt;
    item.priority = draft.priority;
    item.tags = normalizeTags(draft.tags);
    item.note = draft.note.trim();
    const next = existing
      ? this.manualTodos.map((value: TodoItem) => value.id === item.id ? item : value)
      : this.manualTodos.concat(item);
    try {
      await this.database.saveManualTodos(next);
      this.manualTodos = next;
      this.rebuildTodos();
      this.selectedItem = item;
      await this.refreshReminders();
      this.notify();
      return '';
    } catch (error) {
      return `保存失败：${this.errorMessage(error)}`;
    }
  }

  async deleteManualTodo(item: TodoItem): Promise<void> {
    if (item.kind !== TodoKind.Custom) {
      return;
    }
    const nextTodos = this.manualTodos.filter((value: TodoItem) => value.id !== item.id);
    const nextState = LocalState.from(this.localState);
    nextState.done = setMarker(nextState.done, item.id, false);
    nextState.starred = setMarker(nextState.starred, item.id, false);
    nextState.inMyDay = setMarker(nextState.inMyDay, item.id, false);
    try {
      await this.database.saveManualTodos(nextTodos);
      await this.database.saveLocalState(nextState);
      this.manualTodos = nextTodos;
      this.localState = nextState;
      this.selectedItem = null;
      this.rebuildTodos();
      await this.refreshReminders();
    } catch (error) {
      this.statusMessage = `删除失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async saveScheduleItem(item: ScheduleItem): Promise<string> {
    const saved = ScheduleItem.from(item);
    saved.name = saved.name.trim();
    const times = Timetable.resolveTime(saved, this.schedule.periods);
    saved.startTime = times[0];
    saved.endTime = times[1];
    if (!Timetable.isValid(saved)) {
      return '请检查课程名、星期、节次、周次和时间格式';
    }
    const periodCount = this.schedule.periods.length;
    if (saved.endPeriod > periodCount) {
      return `结束节超出当前节次表范围（当前共 ${periodCount} 节）`;
    }
    if (Timetable.rangeIncludesDisabled(this.schedule.periods, saved.startPeriod, saved.endPeriod)) {
      return '所选节次包含已停用的节次，请更换节次或先在节次时间表中启用';
    }
    if (saved.id.length === 0) {
      saved.id = createId('class-');
    }
    saved.term = this.settings.term;
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = this.schedule.periods;
    next.items = this.schedule.items.map((value: ScheduleItem) => value.id === saved.id ? saved : value);
    if (!this.schedule.items.some((value: ScheduleItem) => value.id === saved.id)) {
      next.items.push(saved);
    }
    try {
      await this.database.saveSchedule(next);
      this.schedule = next;
      await this.refreshReminders();
      this.notify();
      return '';
    } catch (error) {
      return `保存失败：${this.errorMessage(error)}`;
    }
  }

  setAcademicSelection(year: number, semester: number): void {
    const safeYear = Number.isFinite(year) ? year : this.academicYear;
    const safeSemester = Number.isFinite(semester) ? semester : this.academicSemester;
    this.academicYear = Math.max(2000, Math.min(2100, Math.round(safeYear)));
    this.academicSemester = Math.max(1, Math.min(3, Math.round(safeSemester)));
    this.notify();
  }

  async saveExamItems(items: ExamInfo[], year: number, semester: number): Promise<string> {
    const replacedTerms = new Set<string>();
    replacedTerms.add(`${year}|${semester}`);
    for (const item of items) {
      replacedTerms.add(`${item.academicYear}|${item.semester}`);
    }
    const kept = this.examCache.items.filter((item: ExamInfo): boolean =>
      !replacedTerms.has(`${item.academicYear}|${item.semester}`));
    const merged: ExamInfo[] = [];
    const seen = new Set<string>();
    for (const item of kept.concat(items)) {
      const key = `${item.academicYear}|${item.semester}|${item.courseName}|${item.startAt}-${item.endAt}|${item.location}`;
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(item);
      }
    }
    const cache = new ExamCacheFile();
    cache.items = merged;
    cache.lastAcademicYear = year;
    cache.lastSemester = semester;
    cache.syncedAt = Date.now();
    try {
      await this.database.saveExamCache(cache);
    } catch (error) {
      return `考试缓存保存失败：${this.errorMessage(error)}`;
    }
    this.examCache = cache;
    this.academicYear = year;
    this.academicSemester = semester;
    this.notify();
    return '';
  }

  async saveGradeData(grades: GradeInfo[], stats: AcademicStats, year: number, semester: number): Promise<string> {
    const replacedTerms = new Set<string>();
    replacedTerms.add(`${year}|${semester}`);
    for (const item of grades) {
      replacedTerms.add(`${item.academicYear}|${item.semester}`);
    }
    const kept = this.gradeCache.grades.filter((item: GradeInfo): boolean =>
      !replacedTerms.has(`${item.academicYear}|${item.semester}`));
    const merged: GradeInfo[] = [];
    const seen = new Set<string>();
    for (const item of kept.concat(grades)) {
      const key = `${item.academicYear}|${item.semester}|${item.courseCode}|${item.courseName}|${item.examNature}`;
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(item);
      }
    }
    const cache = new GradeCacheFile();
    cache.grades = merged;
    cache.stats = stats;
    cache.lastAcademicYear = year;
    cache.lastSemester = semester;
    cache.syncedAt = Date.now();
    try {
      await this.database.saveGradeCache(cache);
    } catch (error) {
      return `成绩缓存保存失败：${this.errorMessage(error)}`;
    }
    this.gradeCache = cache;
    this.academicYear = year;
    this.academicSemester = semester;
    this.notify();
    return '';
  }

  visibleExams(): ExamInfo[] {
    return this.examCache.items.filter((item: ExamInfo): boolean =>
      item.academicYear === this.academicYear && item.semester === this.academicSemester)
      .sort((left: ExamInfo, right: ExamInfo): number =>
        left.startAt !== right.startAt ? left.startAt - right.startAt : left.courseName.localeCompare(right.courseName));
  }

  visibleGrades(): GradeInfo[] {
    return this.gradeCache.grades.filter((item: GradeInfo): boolean =>
      item.academicYear === this.academicYear && item.semester === this.academicSemester)
      .sort((left: GradeInfo, right: GradeInfo): number => left.courseCode.localeCompare(right.courseCode));
  }

  async refreshElectricity(): Promise<string> {
    if (this.electricityBusy) {
      return '正在查询电费';
    }
    const account = this.settings.electricityAccount.trim();
    if (account.length === 0) {
      this.electricityStatus = '请先填写完美校园学号';
      this.notify();
      return this.electricityStatus;
    }
    this.electricityBusy = true;
    this.electricityStatus = '正在查询宿舍电费…';
    this.notify();
    try {
      const rooms = await ElectricityService.fetchRooms(account);
      if (rooms.length === 0) {
        this.electricityStatus = '未查询到绑定宿舍，已保留上次数据';
        return this.electricityStatus;
      }
      const cache = recordElectricitySnapshots(this.electricityCache, rooms, Date.now());
      await this.database.saveElectricityCache(cache);
      this.electricityCache = cache;
      this.electricityStatus = `已更新 ${rooms.length} 个宿舍的电费`;
      return this.electricityStatus;
    } catch (error) {
      this.electricityStatus = `电费查询失败：${this.errorMessage(error)}，已保留上次数据`;
      return this.electricityStatus;
    } finally {
      this.electricityBusy = false;
      this.notify();
    }
  }

  async saveElectricitySettings(account: string, threshold: number, notifyLow: boolean): Promise<string> {
    const safeThreshold = Number.isFinite(threshold) ? threshold : this.settings.electricityLowBalanceThreshold;
    this.settings.electricityAccount = account.trim();
    this.settings.electricityLowBalanceThreshold = Math.max(0, Math.min(100000, safeThreshold));
    this.settings.notifyElectricityLowBalance = notifyLow;
    try {
      await this.database.saveSettings(this.settings);
      await this.syncCloudPushRegistration();
      this.notify();
      return '';
    } catch (error) {
      return `保存电费设置失败：${this.errorMessage(error)}`;
    }
  }

  async saveWaterBills(latest: WaterBill[], history: WaterBill[]): Promise<string> {
    const cache = new WaterCacheFile();
    cache.latestBills = latest;
    cache.historyBills = history;
    cache.syncedAt = Date.now();
    try {
      await this.database.saveWaterCache(cache);
    } catch (error) {
      return `水费缓存保存失败：${this.errorMessage(error)}`;
    }
    this.waterCache = cache;
    this.notify();
    return '';
  }

  private reclassifyWaterCache(cache: WaterCacheFile): void {
    const all = WaterService.mergeBills(cache.latestBills.concat(cache.historyBills));
    cache.latestBills = WaterService.filterLatest(all, this.settings.termStartDate);
    cache.historyBills = WaterService.filterHistory(all, this.settings.termStartDate);
    this.waterCache = cache;
  }

  setShowWaterHistory(value: boolean): Promise<string> {
    this.settings.showWaterHistory = value;
    return this.database.saveSettings(this.settings).then((): string => {
      this.notify();
      return '';
    }).catch((error: Error): string => `保存水费设置失败：${error.message}`);
  }

  async setWaterBillNotification(value: boolean): Promise<string> {
    this.settings.notifyWaterBill = value;
    try {
      await this.database.saveSettings(this.settings);
      await this.syncCloudPushRegistration();
      this.notify();
      return '';
    } catch (error) {
      return `保存水费提醒失败：${this.errorMessage(error)}`;
    }
  }

  lowElectricityRooms(): ElectricityRoom[] {
    const threshold = this.settings.electricityLowBalanceThreshold;
    return this.electricityCache.rooms.filter((room: ElectricityRoom): boolean => room.odd < threshold);
  }

  async deleteScheduleItem(item: ScheduleItem): Promise<void> {
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = this.schedule.periods;
    next.items = this.schedule.items.filter((value: ScheduleItem) => value.id !== item.id);
    try {
      await this.database.saveSchedule(next);
      this.schedule = next;
      await this.refreshReminders();
    } catch (error) {
      this.statusMessage = `删除失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async importSchedule(snapshot: string): Promise<string> {
    const text = snapshot.trim();
    if (text.length === 0) {
      return '未能读取到页面内容，请确认课表页已加载完成后再抓取';
    }
    const parsed = parseSnapshot(text, this.settings.term, this.schedule.periods);
    if (parsed.items.length === 0) {
      const detail = parsed.warnings.length > 0 ? parsed.warnings.slice(0, 3).join('；') : '未识别到课表结构';
      return `未能导入课表：${detail}`;
    }
    const outcome: ScheduleMergeOutcome = ScheduleMerge.merge(this.schedule.items, parsed.items, this.settings.term);
    if (outcome.error.length > 0) {
      return outcome.error;
    }
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = this.schedule.periods;
    next.items = outcome.items;
    try {
      await this.database.saveSchedule(next);
    } catch (error) {
      return `保存失败，未写入任何课程：${this.errorMessage(error)}`;
    }
    this.schedule = next;
    await this.refreshReminders();
    this.notify();
    const warnPart = parsed.warnings.length > 0 ? `；${parsed.warnings.length} 条记录未识别` : '';
    return `导入完成：${outcome.result.describe()}${warnPart}`;
  }

  async importScheduleText(text: string): Promise<string> {
    let items: ScheduleItem[];
    try {
      items = ScheduleTextParser.parse(text, this.schedule.periods);
    } catch (error) {
      return `课表文本解析失败：${this.errorMessage(error)}`;
    }
    const outcome: ScheduleMergeOutcome = ScheduleMerge.merge(this.schedule.items, items, this.settings.term);
    if (outcome.error.length > 0) {
      return outcome.error;
    }
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = this.schedule.periods;
    next.items = outcome.items;
    try {
      await this.database.saveSchedule(next);
    } catch (error) {
      return `保存失败，未写入任何课程：${this.errorMessage(error)}`;
    }
    this.schedule = next;
    await this.refreshReminders();
    this.notify();
    return `导入完成：${outcome.result.describe()}`;
  }

  async savePeriods(list: PeriodSlot[]): Promise<string> {
    const candidate = list.map((slot: PeriodSlot) => PeriodSlot.from(slot));
    const error = Timetable.validatePeriods(candidate);
    if (error.length > 0) {
      return error;
    }
    const items = this.schedule.items.map((item: ScheduleItem) => {
      const updated = ScheduleItem.from(item);
      const times = Timetable.resolveTime(updated, candidate);
      updated.startTime = times[0];
      updated.endTime = times[1];
      return updated;
    });
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = candidate;
    next.items = items;
    try {
      await this.database.saveSchedule(next);
    } catch (saveError) {
      return `保存失败：${this.errorMessage(saveError)}`;
    }
    this.schedule = next;
    this.notify();
    try {
      await this.refreshReminders();
    } catch (reminderError) {
      this.statusMessage = `课表时间已保存，提醒更新失败：${this.errorMessage(reminderError)}`;
      this.notify();
    }
    return '';
  }

  wallpaperUri(): string {
    if (!this.context || !isWallpaperPath(this.settings.wallpaperPath, this.context.filesDir)) {
      return '';
    }
    const key = `${this.context.filesDir}|${this.settings.wallpaperPath}`;
    if (key !== cachedWallpaperKey) {
      cachedWallpaperKey = key;
      try {
        cachedWallpaperUriValue = fileIo.accessSync(this.settings.wallpaperPath)
          ? fileUri.getUriFromPath(this.settings.wallpaperPath) : '';
      } catch (_) {
        cachedWallpaperUriValue = '';
      }
    }
    return cachedWallpaperUriValue;
  }

  async chooseWallpaper(uri: string): Promise<void> {
    if (this.dataReadOnlyWarning.length > 0) throw new Error(this.dataReadOnlyWarning);
    if (!this.context) throw new Error('应用尚未初始化');
    const destination = `${this.context.filesDir}/university_wallpaper_${Date.now()}${Math.floor(Math.random() * 1000000)}`;
    let destinationCreated = false;
    let saved = false;
    try {
      const source = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const target = fileIo.openSync(destination, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
        destinationCreated = true;
        try {
          await fileIo.copyFile(source.fd, target.fd);
        } finally {
          fileIo.closeSync(target);
        }
      } finally {
        fileIo.closeSync(source);
      }
      const previous = this.settings.wallpaperPath;
      const next = AppSettings.from(this.settings);
      next.wallpaperPath = destination;
      await this.database.saveSettings(next);
      saved = true;
      this.settings = next;
      cachedWallpaperKey = '';
      cachedWallpaperUriValue = '';
      if (isWallpaperPath(previous, this.context.filesDir)) {
        try { fileIo.unlinkSync(previous); } catch (_) {}
      }
      this.notify();
    } catch (error) {
      if (destinationCreated && !saved) {
        try { fileIo.unlinkSync(destination); } catch (_) {}
      }
      throw new Error(this.errorMessage(error));
    }
  }

  async clearWallpaper(): Promise<void> {
    if (this.dataReadOnlyWarning.length > 0) throw new Error(this.dataReadOnlyWarning);
    const previous = this.settings.wallpaperPath;
    const next = AppSettings.from(this.settings);
    next.wallpaperPath = '';
    await this.database.saveSettings(next);
    this.settings = next;
    cachedWallpaperKey = '';
    cachedWallpaperUriValue = '';
    if (this.context && isWallpaperPath(previous, this.context.filesDir)) {
      try { fileIo.unlinkSync(previous); } catch (_) {}
    }
    this.notify();
  }

  async updateSettings(applyRuntime: boolean = true): Promise<string> {
    const next = AppSettings.from(this.settings);
    next.autoRefreshMinutes = next.normalizedAutoRefreshMinutes();
    next.dueSoonMinutes = next.normalizedDueSoonMinutes();
    next.classReminderMinutes = next.normalizedClassReminderMinutes();
    next.termStartDate = next.termStartDate.trim();
    next.jwUrl = next.jwUrl.trim();
    if (next.jwUrl.length > 0 && !next.jwUrl.startsWith('https://')) {
      return '教务系统地址必须以 https:// 开头';
    }
    if (next.cloudPushEnabled && next.cloudPushUrl !== this.cloudPushRegisteredUrl) {
      return '云推送地址已修改，请先停用云推送再重新配置，尚未上传新地址';
    }
    if (next.termStartDate.length > 0 && parseLocalDateTime(`${next.termStartDate} 00:00`) === null) {
      return '学期开始日期无效，请使用 YYYY-MM-DD';
    }
    if (!Timetable.isValidTime(next.overdueDigestTime)) {
      return '逾期摘要时间格式应为 HH:mm';
    }
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      if (this.context) {
        applyAppColorMode(this.context, this.settings.themeModeIndex);
        applySystemBars(this.context, this.isDark()).catch(() => {});
      }
      this.reclassifyWaterCache(this.waterCache);
      if (applyRuntime) {
        this.backgroundSyncStatus = await BackgroundSyncService.configure(next.normalizedAutoRefreshMinutes());
        this.goCurrentWeek();
        await this.refreshReminders();
        await this.syncCloudPushRegistration();
      }
      this.notify();
      return '';
    } catch (error) {
      return `保存设置失败：${this.errorMessage(error)}`;
    }
  }

  async refreshReminders(newHomework: TodoItem[] = [], runId: number = -1): Promise<string> {
    if (!this.initialized) {
      return '';
    }
    if (runId >= 0 && !this.isCurrentRun(runId)) {
      return '';
    }
    await this.syncCloudPushRegistration();
    await this.refreshCourseLiveView();
    return this.cloudPushStatus.indexOf('失败') >= 0 ? this.cloudPushStatus : '';
  }

  private applyPushTokenState(state: PushTokenState): void {
    const changed = state.token.length > 0 && state.token !== this.pushTokenFull;
    this.pushTokenStatus = state.status;
    this.pushTokenMessage = state.message;
    if (state.token.length > 0) {
      this.pushTokenFull = state.token;
      this.pushTokenMasked = maskPushToken(state.token);
    }
    this.notify();
    if (changed) {
      this.database.savePushToken(state.token).then(() => this.syncCloudPushRegistration()).catch((error: Error) => {
        this.pushTokenMessage = `保存 Push Token 失败：${error.message}`;
        this.notify();
      });
    }
  }

  private cloudPushRegistration(): CloudPushRegistration {
    const registration = new CloudPushRegistration();
    const fallbackTerm = this.settings.term > 0 ? this.settings.term : 202601;
    registration.pushToken = this.pushTokenFull;
    registration.term = fallbackTerm;
    registration.universityId = this.settings.universityId;
    registration.termStartDate = this.settings.termStartDate;
    registration.utility.electricityAccount = this.settings.electricityAccount;
    registration.utility.electricityLowThreshold = this.settings.electricityLowBalanceThreshold;
    registration.utility.notifyElectricityLowBalance = this.settings.notifyElectricityLowBalance;
    registration.utility.notifyWaterBill = this.settings.notifyWaterBill;
    registration.reminders.notifyOnNewHomework = this.settings.notifyOnNewHomework;
    registration.reminders.notifyDueSoon = this.settings.notifyDueSoon;
    registration.reminders.dueSoonMinutes = this.settings.normalizedDueSoonMinutes();
    registration.reminders.notifyOverdue = this.settings.notifyOverdue;
    registration.reminders.overdueDigestTime = this.settings.overdueDigestTime;
    registration.reminders.classReminderMinutes = this.settings.normalizedClassReminderMinutes();
    registration.todos = this.todos.slice(0, 2000);
    const sanitizedSchedule = new ScheduleFile();
    sanitizedSchedule.schemaVersion = this.schedule.schemaVersion;
    sanitizedSchedule.items = this.schedule.items.slice(0, 500).map((item: ScheduleItem): ScheduleItem => {
      const copy = ScheduleItem.from(item);
      if (copy.term <= 0) {
        copy.term = fallbackTerm;
      }
      return copy;
    });
    sanitizedSchedule.periods = this.schedule.periods.slice(0, 30).map((slot: PeriodSlot): PeriodSlot =>
      PeriodSlot.from(slot));
    registration.schedule = sanitizedSchedule;
    registration.localState = this.localState;
    for (const source of ['ykt', 'chaoxing', 'pigai', 'water']) {
      const session = this.database.getSession(source);
      const outbound = source === 'water' ? cookieForUrl(session, WaterService.pageUrl) : session;
      if (outbound.length > 0) {
        registration.sessions[source] = outbound;
      }
    }
    return registration;
  }

  async enableCloudPush(): Promise<string> {
    if (this.cloudPushBusy) return '云推送操作正在进行';
    this.cloudPushBusy = true;
    this.cloudPushStatus = '正在启用云推送…';
    this.notify();
    let registeredUrl: string = '';
    let registeredDeviceId: string = '';
    let registeredApiKey: string = '';
    try {
      if (this.settings.cloudPushEnabled) throw new Error('云推送已启用，请先停用再重新配置');
      const url = normalizeCloudPushUrl(this.settings.cloudPushUrl);
      const apiKey = this.cloudPushApiKey.trim();
      if (this.pushTokenFull.length === 0) throw new Error('Push Token 尚未就绪，请先刷新');
      if (!hasCloudPushSource(this.hasAnySession(), this.hasSession('water'), this.settings.electricityAccount,
        this.todos.length > 0 || this.schedule.items.length > 0)) {
        throw new Error('请至少登录一个平台、配置电费或水费，或先创建待办与课程');
      }
      const next = AppSettings.from(this.settings);
      next.cloudPushUrl = url;
      next.cloudPushDeviceId = next.cloudPushDeviceId.length > 0 ? next.cloudPushDeviceId : createId('device-');
      next.cloudPushEnabled = true;
      await CloudPushService.register(url, next.cloudPushDeviceId, apiKey, this.cloudPushRegistration());
      registeredUrl = url;
      registeredDeviceId = next.cloudPushDeviceId;
      registeredApiKey = apiKey;
      await this.database.saveCloudPushApiKey(apiKey);
      await this.database.saveSettings(next);
      this.settings = next;
      this.cloudPushRegisteredUrl = url;
      this.cloudPushStatus = '云推送已启用；服务端将在下次轮询时建立基线';
      return '云推送已启用，首次检查仅建立作业与水电基线';
    } catch (error) {
      if (registeredUrl.length > 0) {
        try {
          await CloudPushService.remove(registeredUrl, registeredDeviceId, registeredApiKey);
        } catch (_) {
          this.cloudPushStatus = '本地保存失败，且服务端记录回滚失败，请检查服务端后重试';
        }
      }
      if (registeredUrl.length === 0 || this.cloudPushStatus.indexOf('回滚失败') < 0) {
        this.cloudPushStatus = `云推送启用失败：${this.errorMessage(error)}`;
      }
      throw new Error(this.errorMessage(error));
    } finally {
      this.cloudPushBusy = false;
      this.notify();
      if (this.cloudPushPending) {
        this.cloudPushPending = false;
        if (this.settings.cloudPushEnabled) {
          await this.syncCloudPushRegistration();
        }
      }
    }
  }

  async disableCloudPush(): Promise<string> {
    if (this.cloudPushBusy) return '云推送操作正在进行';
    this.cloudPushBusy = true;
    this.cloudPushPending = false;
    this.cloudPushStatus = '正在停用云推送…';
    this.notify();
    try {
      const canRemoveRemote = this.settings.cloudPushEnabled && this.cloudPushRegisteredUrl.length > 0 &&
        this.cloudPushApiKey.length >= 32 && this.settings.cloudPushDeviceId.length > 0;
      let remoteRemoved = false;
      let remoteFailed = false;
      if (canRemoveRemote) {
        try {
          await CloudPushService.remove(this.cloudPushRegisteredUrl, this.settings.cloudPushDeviceId, this.cloudPushApiKey);
          remoteRemoved = true;
        } catch (_) {
          remoteFailed = true;
        }
      }
      const next = AppSettings.from(this.settings);
      next.cloudPushEnabled = false;
      next.cloudPushDeviceId = '';
      await this.database.saveSettings(next);
      let apiKeyClearError = '';
      try {
        await this.database.saveCloudPushApiKey('');
      } catch (error) {
        apiKeyClearError = this.errorMessage(error);
      }
      this.settings = next;
      this.cloudPushApiKey = '';
      this.cloudPushRegisteredUrl = '';
      const keyWarning = apiKeyClearError.length > 0 ? `；本地 API 密钥清理失败（${apiKeyClearError}）` : '';
      if (remoteRemoved) {
        this.cloudPushStatus = `云推送已停用，服务端设备记录已删除${keyWarning}`;
        return apiKeyClearError.length > 0 ? this.cloudPushStatus : '云推送已停用，本机登录和本地数据不受影响';
      }
      if (remoteFailed) {
        this.cloudPushStatus = `云推送已在本机停用（远端删除未完成，可稍后检查服务端）${keyWarning}`;
        return this.cloudPushStatus;
      }
      this.cloudPushStatus = `云推送已在本机停用；缺少原服务密钥，重新启用时会覆盖原设备记录${keyWarning}`;
      return apiKeyClearError.length > 0
        ? this.cloudPushStatus
        : '已在本机停用；请填写服务地址和 API 密钥后重新启用，以覆盖原服务端记录';
    } catch (error) {
      this.cloudPushStatus = `云推送停用失败：${this.errorMessage(error)}`;
      throw new Error(this.errorMessage(error));
    } finally {
      this.cloudPushBusy = false;
      this.notify();
    }
  }

  async pollCloudPush(): Promise<string> {
    if (!this.settings.cloudPushEnabled) return '请先启用云推送';
    if (this.cloudPushBusy) return '云推送操作正在进行';
    this.cloudPushBusy = true;
    this.cloudPushStatus = '正在请求服务端检查作业、待办、课程与水电…';
    this.notify();
    try {
      const result = await CloudPushService.poll(this.cloudPushRegisteredUrl, this.settings.cloudPushDeviceId, this.cloudPushApiKey);
      if (result.skipped) {
        this.cloudPushStatus = '服务端正在执行上一轮轮询，已跳过重复检查';
      } else if (result.pushError.length > 0) {
        this.cloudPushStatus = `云端检查已完成，但推送异常：${result.pushError}`;
      } else {
        this.cloudPushStatus = '本次检查已完成；首次检查仅建立作业与水电基线';
      }
      return this.cloudPushStatus;
    } catch (error) {
      const code = (error as BusinessError).code;
      const reason = typeof code === 'number' ? `${this.errorMessage(error)}（错误码 ${code}）` : this.errorMessage(error);
      this.cloudPushStatus = `云端检查失败：${reason}`;
      throw new Error(reason);
    } finally {
      this.cloudPushBusy = false;
      this.notify();
      if (this.cloudPushPending) {
        this.cloudPushPending = false;
        if (this.settings.cloudPushEnabled) {
          await this.syncCloudPushRegistration();
        }
      }
    }
  }

  private async syncCloudPushRegistration(): Promise<void> {
    if (!this.settings.cloudPushEnabled) return;
    if (this.cloudPushBusy) {
      this.cloudPushPending = true;
      return;
    }
    if (this.pushTokenFull.length === 0 || this.cloudPushApiKey.length === 0 || this.settings.cloudPushDeviceId.length === 0) {
      this.cloudPushStatus = '云推送配置不完整，请重新启用';
      this.notify();
      return;
    }
    if (this.settings.cloudPushUrl !== this.cloudPushRegisteredUrl) {
      this.cloudPushStatus = '服务端地址已修改，请先停用再重新启用，尚未上传新配置';
      this.notify();
      return;
    }
    this.cloudPushBusy = true;
    this.notify();
    try {
      await CloudPushService.register(this.cloudPushRegisteredUrl, this.settings.cloudPushDeviceId,
        this.cloudPushApiKey, this.cloudPushRegistration());
      this.cloudPushStatus = '云推送已启用，设备配置已同步';
    } catch (error) {
      this.cloudPushStatus = `云推送配置同步失败：${this.errorMessage(error)}`;
    } finally {
      this.cloudPushBusy = false;
      this.notify();
      if (this.cloudPushPending) {
        this.cloudPushPending = false;
        if (this.settings.cloudPushEnabled) {
          await this.syncCloudPushRegistration();
        }
      }
    }
  }

  async refreshPushToken(): Promise<void> {
    await pushTokenHub.requestToken();
  }

  async copyPushToken(): Promise<string> {
    if (this.pushTokenFull.length === 0) {
      return 'Push Token 尚未就绪';
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.pushTokenFull);
      await pasteboard.getSystemPasteboard().setData(data);
      return '调试 Token 已复制，仅用于 AGC 测试，请勿分享给他人';
    } catch (error) {
      const code = (error as BusinessError).code;
      return `复制 Push Token 失败（${typeof code === 'number' ? code : '未知'}）`;
    }
  }

  async syncWatch(): Promise<string> {
    if (this.context === null) {
      return '应用尚未就绪，请稍后重试';
    }
    if (this.watchBusy) {
      return '正在同步手表，请稍候';
    }
    this.watchBusy = true;
    this.watchStatus = '正在连接 GT6…';
    this.notify();
    try {
      const result = await watchSyncService.synchronize(
        this.context,
        this.settings.watchBundleName,
        this.settings.watchFingerprint,
        new AppWatchBridge(this)
      );
      this.watchStatus = result;
      return result;
    } catch (error) {
      this.watchStatus = `手表同步失败：${this.errorMessage(error)}`;
      return this.watchStatus;
    } finally {
      this.watchBusy = false;
      this.notify();
    }
  }

  applyWatchStatus(message: string): void {
    this.watchStatus = message;
    this.notify();
  }

  createWatchSnapshot(): WatchSnapshot {
    const snapshot = new WatchSnapshot();
    snapshot.at = Date.now();
    const now = new Date();
    const nowMinutes = now.getHours() * 60 + now.getMinutes();
    const sessions = this.todayClasses().filter((session: ClassSession): boolean => {
      const endMinutes = Number(session.endTime.substring(0, 2)) * 60 + Number(session.endTime.substring(3, 5));
      return endMinutes >= nowMinutes;
    });
    for (let index = 0; index < Math.min(2, sessions.length); index++) {
      const session = sessions[index];
      const item = new WatchClassPayload();
      item.id = session.id;
      item.name = watchText(session.name, 18);
      item.location = watchText(session.location, 12);
      item.start = session.startTime;
      item.end = session.endTime;
      snapshot.classes.push(item);
    }
    const todos = this.collectVisible('myday', '');
    for (let index = 0; index < Math.min(3, todos.length); index++) {
      const source = todos[index];
      const item = new WatchTodoPayload();
      item.id = source.id;
      item.title = watchText(source.title, 18);
      item.course = watchText(source.courseName || source.subject, 12);
      item.due = source.effectiveDueAt();
      snapshot.todos.push(item);
    }
    return snapshot;
  }

  async refreshNotificationStatus(): Promise<void> {
    try {
      this.notificationEnabled = await notificationManager.isNotificationEnabled();
      this.notificationStatusChecked = true;
    } catch (error) {
      this.notificationStatusChecked = false;
      this.statusMessage = `无法查询系统通知状态（${(error as BusinessError).code}）`;
    }
    this.notify();
  }

  async enableNotifications(): Promise<string> {
    if (this.context === null) {
      return '应用尚未就绪，请稍后重试';
    }
    try {
      await notificationManager.requestEnableNotification(this.context);
    } catch (error) {
      const code = (error as BusinessError).code;
      const message = (error as BusinessError).message ?? '';
      if (code === 1600004) {
        return '你已拒绝通知授权，请点击“打开通知设置”手动开启';
      }
      if (code === 1600013) {
        return '通知授权窗口已打开，请先完成当前操作';
      }
      return `开启通知失败（${typeof code === 'number' ? code : '未知'}）：${message}`;
    }
    await this.refreshNotificationStatus();
    if (!this.notificationEnabled) {
      return '通知仍未开启，请在系统设置中允许通知后刷新状态';
    }
    const warning = await this.refreshReminders();
    return warning.length > 0 ? `系统通知已开启，但${warning}` : '系统通知已开启，提醒已重新安排';
  }

  async openNotificationSettingsPage(): Promise<string> {
    if (this.context === null) {
      return '应用尚未就绪，请稍后重试';
    }
    try {
      await notificationManager.openNotificationSettings(this.context);
    } catch (error) {
      const code = (error as BusinessError).code;
      return `打开通知设置失败（${typeof code === 'number' ? code : '未知'}）：` +
        `${(error as BusinessError).message ?? ''}`;
    }
    await this.refreshNotificationStatus();
    if (this.notificationEnabled) {
      const warning = await this.refreshReminders();
      return warning.length > 0 ? `通知已开启，但${warning}` : '通知已开启，提醒已重新安排';
    }
    return '请在系统设置中允许通知，返回后点击“刷新状态”确认';
  }

  async maintain(): Promise<void> {
    if (!this.initialized) {
      return;
    }
    const today = dateKey(new Date());
    if (today !== this.reminderDay) {
      this.reminderDay = today;
      this.goCurrentWeek();
      await this.refreshReminders();
    }
    await this.refreshCourseLiveView();
    const interval = this.settings.normalizedAutoRefreshMinutes();
    if (interval > 0 && !this.isBusy && this.hasAnySession() &&
      Date.now() - this.lastSyncAttemptAt >= interval * 60000) {
      await this.synchronize();
    }
  }

  private releaseActiveSyncLock(): void {
    if (this.syncLock !== null) {
      this.syncLock.release();
      this.syncLock = null;
    }
  }

  async synchronize(): Promise<void> {
    if (this.isBusy || !this.appContext) {
      return;
    }
    const lock = SyncLockService.acquire(this.appContext);
    if (!lock) {
      this.statusMessage = '另一同步任务正在执行，已保留缓存';
      this.notify();
      return;
    }
    this.syncLock = lock;
    const runId = ++this.syncRunId;
    this.isBusy = true;
    this.lastSyncAttemptAt = Date.now();
    this.syncStage = '准备同步…';
    this.statusMessage = '正在同步…';
    this.syncWarning = '';
    this.notify();
    const timerId: number = setTimeout(() => {
      if (this.syncRunId !== runId || !this.isBusy) {
        return;
      }
      this.syncRunId++;
      this.isBusy = false;
      this.syncStage = '';
      this.releaseActiveSyncLock();
      this.statusMessage = `同步超时，已保留缓存（超过 ${SYNC_TIMEOUT_SECONDS} 秒）`;
      this.syncWarning = `本次同步超过 ${SYNC_TIMEOUT_SECONDS} 秒仍未完成，已停止等待并保留原有缓存，可稍后重试。`;
      this.notify();
    }, SYNC_TIMEOUT_MS);
    try {
      await this.runSync(runId);
    } catch (error) {
      if (this.isCurrentRun(runId)) {
        this.statusMessage = `同步失败，已保留原有数据：${this.errorMessage(error)}`;
        this.syncWarning = this.errorMessage(error);
      }
    } finally {
      clearTimeout(timerId);
      if (this.isCurrentRun(runId)) {
        this.isBusy = false;
        this.syncStage = '';
        this.notify();
      }
      lock.release();
      if (this.syncLock === lock) {
        this.syncLock = null;
      }
    }
  }

  cancelSynchronize(): void {
    if (!this.isBusy) {
      return;
    }
    this.syncRunId++;
    this.isBusy = false;
    this.syncStage = '';
    this.releaseActiveSyncLock();
    this.statusMessage = '已取消同步，保留现有缓存';
    this.notify();
  }

  private isCurrentRun(runId: number): boolean {
    return this.syncRunId === runId;
  }

  private async runSync(runId: number): Promise<void> {
    const warnings: string[] = [];
    let items = this.remoteTodos.slice();
    let nextCourses = this.courses;
    let nextSignatures = this.cache.courseSignatures;
    let nextFullSyncedAt = this.cache.courseFullSyncedAt;
    let synced = false;
    const tasks: Promise<void>[] = [];
    const yktCookie = this.database.getSession('ykt');
    const chaoxingCookie = this.database.getSession('chaoxing');
    const pigaiCookie = this.database.getSession('pigai');
    if (yktCookie.length > 0) {
      tasks.push((async (): Promise<void> => {
        try {
          const previous = this.remoteTodos.filter((item: TodoItem) => item.source() === TodoSource.Ykt);
          const ykt = await this.syncService.syncYkt(yktCookie, this.settings.term, this.settings.universityId, previous,
            this.cache.courseSignatures, this.cache.courseFullSyncedAt);
          if (!this.isCurrentRun(runId)) {
            return;
          }
          warnings.push(...ykt.warnings);
          if (ykt.canReplace) {
            items = items.filter((item: TodoItem) => item.source() !== TodoSource.Ykt).concat(ykt.items);
            nextSignatures = ykt.courseSignatures;
            nextFullSyncedAt = ykt.courseFullSyncedAt;
            synced = true;
          }
        } catch (error) {
          if (!this.isCurrentRun(runId)) {
            return;
          }
          await this.handleSyncError('ykt', error, warnings);
        }
      })());
    }
    if (chaoxingCookie.length > 0) {
      tasks.push((async (): Promise<void> => {
        try {
          const chaoxing = await this.syncService.syncChaoxing(chaoxingCookie, this.courses);
          if (!this.isCurrentRun(runId)) {
            return;
          }
          warnings.push(...chaoxing.warnings);
          items = items.filter((item: TodoItem) => item.source() !== TodoSource.Chaoxing).concat(chaoxing.items);
          nextCourses = chaoxing.courses;
          synced = true;
        } catch (error) {
          if (!this.isCurrentRun(runId)) {
            return;
          }
          await this.handleSyncError('chaoxing', error, warnings);
        }
      })());
    }
    if (pigaiCookie.length > 0) {
      tasks.push((async (): Promise<void> => {
        try {
          const pigai = await this.syncService.syncPigai(pigaiCookie);
          if (!this.isCurrentRun(runId)) {
            return;
          }
          items = items.filter((item: TodoItem) => item.source() !== TodoSource.Pigai).concat(pigai);
          synced = true;
        } catch (error) {
          if (!this.isCurrentRun(runId)) {
            return;
          }
          await this.handleSyncError('pigai', error, warnings);
        }
      })());
    }
    if (tasks.length > 0) {
      this.syncStage = '正在并行同步已登录平台…';
      this.notify();
      await Promise.all(tasks);
    }
    if (!this.isCurrentRun(runId)) {
      return;
    }
    if (!synced) {
      this.statusMessage = this.hasAnySession() ? '同步未完成，已保留缓存' : '尚未登录平台账号';
      this.syncWarning = warnings.join('；');
      return;
    }
    const knownHomeworkIds = this.cache.knownHomeworkIds.length > 0 ? this.cache.knownHomeworkIds :
      this.cache.items.filter((item: TodoItem) => item.kind === TodoKind.Homework).map((item: TodoItem) => item.id);
    const newHomework = knownHomeworkIds.length > 0 && this.settings.notifyOnNewHomework
      ? items.filter((item: TodoItem) => item.kind === TodoKind.Homework &&
        item.status !== TodoStatus.Completed && knownHomeworkIds.indexOf(item.id) < 0)
      : [];
    const nextCache = new SyncCache();
    nextCache.items = items;
    nextCache.courses = nextCourses;
    nextCache.syncedAt = Date.now();
    nextCache.knownHomeworkIds = items.filter((item: TodoItem) => item.kind === TodoKind.Homework)
      .map((item: TodoItem) => item.id);
    nextCache.courseSignatures = nextSignatures;
    nextCache.courseFullSyncedAt = nextFullSyncedAt;
    this.syncStage = '正在写入缓存…';
    this.notify();
    await this.database.saveCache(nextCache);
    if (!this.isCurrentRun(runId)) {
      return;
    }
    this.remoteTodos = items;
    this.courses = nextCourses;
    this.cache = nextCache;
    this.lastSyncedAt = nextCache.syncedAt;
    this.rebuildTodos();
    await this.refreshReminders(newHomework, runId);
    if (!this.isCurrentRun(runId)) {
      return;
    }
    this.statusMessage = warnings.length > 0 ? '同步完成，部分平台保留缓存' : '同步完成';
    this.syncWarning = warnings.join('；');
    this.notify();
  }

  private async handleSyncError(source: string, error: Object, warnings: string[]): Promise<void> {
    const label = this.platformLabel(source);
    const message = this.errorMessage(error);
    if (message.indexOf('登录态') >= 0) {
      try {
        await this.database.saveSession(source, '');
      } catch (_) {
      }
      warnings.push(`${label}：${message}，已保留缓存，请重新登录`);
      return;
    }
    warnings.push(`${label}：${message}`);
  }

  private platformLabel(source: string): string {
    if (source === 'ykt') {
      return '雨课堂';
    }
    return source === 'chaoxing' ? '学习通' : '批改网';
  }

  readCredential(source: string): Promise<PlatformCredential | null> {
    return this.database.readCredential(source);
  }

  hasCredential(source: string): boolean {
    return this.credentialSources[source] === true;
  }

  async saveCredential(source: string, account: string, password: string): Promise<void> {
    await this.database.saveCredential(source, account, password);
    this.credentialSources[source] = true;
    this.notify();
  }

  async removeCredential(source: string): Promise<void> {
    await this.database.removeCredential(source);
    this.credentialSources[source] = false;
    this.notify();
  }

  async directLogin(source: string): Promise<void> {
    const credentials = await this.database.readCredential(source);
    if (credentials === null) throw new Error('请先保存账号和密码');
    const cookie = await this.directLoginService.login(source, credentials.account, credentials.password);
    await this.adoptSession(source, cookie);
    await this.setIdentityName(source, credentials.account);
    await this.synchronize();
  }

  displayUserName(): string {
    const sessions: Record<string, boolean> = {};
    sessions['ykt'] = this.hasSession('ykt');
    sessions['chaoxing'] = this.hasSession('chaoxing');
    sessions['pigai'] = this.hasSession('pigai');
    return selectIdentityName(this.settings.customUserName, this.identityNames, sessions);
  }

  async setIdentityName(source: string, value: string): Promise<void> {
    if (!['jw', 'ykt', 'chaoxing', 'pigai'].includes(source)) return;
    const name = value.trim();
    if (name.length > 40 || this.identityNames[source] === name) return;
    await this.database.saveIdentity(source, name);
    this.identityNames[source] = name;
    this.notify();
  }

  hasSession(source: string): boolean {
    return this.database.getSession(source).length > 0;
  }

  sessionForWeb(source: string): string {
    return this.database.getSession(source);
  }

  hasAnySession(): boolean {
    return this.hasSession('ykt') || this.hasSession('chaoxing') || this.hasSession('pigai');
  }

  async adoptSession(source: string, cookie: string): Promise<void> {
    if (cookie.trim().length === 0) {
      return;
    }
    await this.database.saveSession(source, cookie.trim());
    await this.syncCloudPushRegistration();
    this.notify();
  }

  async logout(source: string): Promise<void> {
    if (source !== 'ykt' && source !== 'chaoxing' && source !== 'pigai' && source !== 'water' && source !== 'jw') {
      return;
    }
    if (source === 'jw') {
      try {
        await this.database.saveSession('jw', '');
        await this.setIdentityName('jw', '');
        this.statusMessage = '已退出教务系统，本地课表、考试与成绩缓存保留';
      } catch (error) {
        this.statusMessage = `退出失败：${this.errorMessage(error)}`;
      }
      this.notify();
      return;
    }
    if (source === 'water') {
      try {
        await this.database.saveSession('water', '');
        await this.syncCloudPushRegistration();
        this.statusMessage = '已退出统一认证，水费缓存保留';
      } catch (error) {
        this.statusMessage = `退出失败：${this.errorMessage(error)}`;
      }
      this.notify();
      return;
    }
    this.syncRunId++;
    this.isBusy = false;
    this.syncStage = '';
    this.releaseActiveSyncLock();
    const sourceKind = source === 'ykt' ? TodoSource.Ykt : source === 'chaoxing' ? TodoSource.Chaoxing : TodoSource.Pigai;
    try {
      await this.database.saveSession(source, '');
      await this.setIdentityName(source, '');
      const removed = this.remoteTodos.filter((item: TodoItem) => item.source() === sourceKind);
      const removedIds = removed.map((item: TodoItem) => item.id);
      const remaining = this.remoteTodos.filter((item: TodoItem) => item.source() !== sourceKind);
      const nextCache = new SyncCache();
      nextCache.items = remaining;
      nextCache.courses = source === 'chaoxing' ? [] : this.courses;
      nextCache.syncedAt = this.cache.syncedAt;
      nextCache.knownHomeworkIds = remaining.filter((item: TodoItem) => item.kind === TodoKind.Homework)
        .map((item: TodoItem) => item.id);
      nextCache.courseSignatures = source === 'ykt' ? {} : this.cache.courseSignatures;
      nextCache.courseFullSyncedAt = source === 'ykt' ? {} : this.cache.courseFullSyncedAt;
      const nextLocal = new LocalState();
      nextLocal.done = this.localState.done.filter((id: string) => removedIds.indexOf(id) < 0);
      nextLocal.readAnnouncements = this.localState.readAnnouncements.filter((id: string) => removedIds.indexOf(id) < 0);
      nextLocal.starred = this.localState.starred.filter((id: string) => removedIds.indexOf(id) < 0);
      nextLocal.inMyDay = this.localState.inMyDay.filter((id: string) => removedIds.indexOf(id) < 0);
      await this.database.saveCache(nextCache);
      await this.database.saveLocalState(nextLocal);
      if (this.selectedItem && removedIds.indexOf(this.selectedItem.id) >= 0) {
        this.selectedItem = null;
      }
      if (source === 'chaoxing') {
        this.selectedCourse = null;
        if (this.selectedNav === 'course') {
          this.selectedNav = 'myday';
        }
      }
      this.remoteTodos = remaining;
      this.courses = nextCache.courses;
      this.cache = nextCache;
      this.localState = nextLocal;
      this.rebuildTodos();
      await this.refreshReminders();
      await this.syncCloudPushRegistration();
      this.statusMessage = `已退出${this.platformLabel(source)}，相关缓存和本地标记已清理`;
    } catch (error) {
      this.statusMessage = `退出失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async exportBackup(): Promise<string> {
    if (!this.context) {
      return '应用尚未就绪，无法导出备份';
    }
    try {
      this.statusMessage = await BackupService.exportBackup(this.context, this.database);
    } catch (error) {
      this.statusMessage = this.errorMessage(error);
    }
    this.notify();
    return this.statusMessage;
  }

  async importBackup(): Promise<string> {
    if (!this.context) {
      return '应用尚未就绪，无法导入备份';
    }
    this.syncRunId++;
    this.isBusy = false;
    this.syncStage = '';
    this.releaseActiveSyncLock();
    let restoreLock: SyncLockService | null = null;
    if (this.appContext) {
      restoreLock = SyncLockService.acquire(this.appContext);
      if (!restoreLock) {
        this.statusMessage = '另一同步任务正在执行，请稍后再导入备份';
        this.notify();
        return this.statusMessage;
      }
    }
    try {
      const message = await BackupService.importBackup(this.context, this.database);
      this.settings = this.database.loadSettings();
      if (this.settings.cloudPushEnabled) {
        const sanitized = AppSettings.from(this.settings);
        sanitized.cloudPushEnabled = false;
        sanitized.cloudPushDeviceId = '';
        await this.database.saveSettings(sanitized);
        this.settings = sanitized;
      }
      if (this.context) {
        applyAppColorMode(this.context, this.settings.themeModeIndex);
        applySystemBars(this.context, this.isDark()).catch(() => {});
      }
      this.cloudPushRegisteredUrl = '';
      this.cloudPushStatus = '云推送未启用';
      cachedWallpaperKey = '';
      cachedWallpaperUriValue = '';
      this.localState = this.database.loadLocalState();
      this.manualTodos = this.database.loadManualTodos();
      this.cache = this.database.loadCache();
      this.remoteTodos = this.cache.items;
      this.courses = this.cache.courses;
      this.lastSyncedAt = this.cache.syncedAt;
      this.schedule = this.database.loadSchedule();
      this.examCache = this.database.loadExamCache();
      this.gradeCache = this.database.loadGradeCache();
      this.electricityCache = this.database.loadElectricityCache();
      this.reclassifyWaterCache(this.database.loadWaterCache());
      this.academicYear = this.examCache.lastAcademicYear > 0
        ? this.examCache.lastAcademicYear : Math.floor(this.settings.term / 100);
      this.academicSemester = this.examCache.lastSemester > 0
        ? this.examCache.lastSemester : Math.max(1, Math.min(3, this.settings.term % 100));
      this.goCurrentWeek();
      this.selectedItem = null;
      this.selectedCourse = null;
      for (const source of ['jw', 'ykt', 'chaoxing', 'pigai']) {
        this.identityNames[source] = this.database.loadIdentity(source);
      }
      this.rebuildTodos();
      const warnings = await finishRestore(
        (): Promise<string> => BackgroundSyncService.configure(this.settings.normalizedAutoRefreshMinutes()),
        (): Promise<string> => this.refreshReminders());
      this.statusMessage = warnings.length > 0 ? `${message}；${warnings.join('；')}` : message;
    } catch (error) {
      this.statusMessage = this.errorMessage(error);
    } finally {
      if (restoreLock) {
        restoreLock.release();
      }
    }
    this.notify();
    return this.statusMessage;
  }

  async openLink(url: string): Promise<void> {
    if (this.context && url.length > 0) {
      await this.context.openLink(url);
    }
  }

  private rebuildTodos(): void {
    this.todos = this.remoteTodos.concat(this.manualTodos);
    if (this.selectedItem) {
      this.selectedItem = this.todos.find((item: TodoItem) => item.id === (this.selectedItem as TodoItem).id) ?? null;
    }
  }

  private errorMessage(error: Object): string {
    return error instanceof Error ? error.message : '网络请求失败';
  }
}
