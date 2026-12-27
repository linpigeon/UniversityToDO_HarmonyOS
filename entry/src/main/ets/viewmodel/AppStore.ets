import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { AppDatabase, SyncCache } from '../data/AppDatabase';
import {
  AppSettings,
  contains,
  isValidJwUrl,
  isValidYktBaseUrl,
  LocalState,
  normalizeCloudPushExternalChannelType,
  normalizeUpdateSource,
  normalizeYktBaseUrl,
  setMarker
} from '../model/AppSettings';
import {
  ClassSession,
  defaultPeriods,
  PeriodScheduleProfile,
  PeriodSlot,
  ScheduleFile,
  ScheduleItem
} from '../model/Schedule';
import { CourseSummary } from '../model/Course';
import { AcademicStats, ExamCacheFile, ExamInfo, GradeCacheFile, GradeInfo } from '../model/Academic';
import {
  ElectricityCacheFile,
  ElectricityDailyRecord,
  ElectricityRoom,
  WaterBill,
  WaterCacheFile
} from '../model/Utility';
import { ElectricityService } from '../service/ElectricityService';
import { recordElectricitySnapshots } from '../service/ElectricityUsage';
import { WaterService } from '../service/WaterService';
import { cookieForUrl, migratePortalUrl, resolvePortalUrl } from '../service/CookieJar';
import { KEEP_ALIVE_INTERVAL_MS, KeepAliveService } from '../service/KeepAliveService';
import { ManualTodoDraft, normalizeTags, TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { computeWeekNumber, createId, dateKey, parseLocalDateTime, startOfDay } from '../common/DateUtils';
import { shouldUpgradePeriods, Timetable } from '../service/Timetable';
import { AcademicRulesService } from '../service/AcademicRulesService';
import { SyncService } from '../service/SyncService';
import { AuthExpiredError, cookieValue, isAuthExpiredError } from '../service/NetworkClient';
import { parseJwAuto } from '../service/UniversalJwParser';
import {
  exportIcsSchedule,
  exportWakeUpSchedule,
  looksLikeIcsSchedule,
  looksLikeWakeUpSchedule,
  parseIcsSchedule,
  parseWakeUpSchedule
} from '../service/ScheduleExchangeService';
import { ScheduleTextParser } from '../service/ScheduleTextParser';
import { ScheduleMerge, ScheduleMergeOutcome } from '../service/ScheduleMerge';
import { TodoGrouping } from '../service/TodoGrouping';
import { BackgroundSyncService } from '../service/BackgroundSyncService';
import { BackupService } from '../service/BackupService';
import { SyncLockService } from '../service/SyncLockService';
import { pushTokenHub } from '../service/PushTokenHub';
import { maskPushToken, PushTokenState, PushTokenStatus } from '../service/PushTokenState';
import {
  CloudPushDevicePatch,
  CloudPushExternalChannel,
  CloudPushRegistration,
  CloudPushService,
  hasCloudPushSource,
  normalizeCloudPushCategory,
  normalizeCloudPushProfile,
  normalizeCloudPushUrl
} from '../service/CloudPushService';
import {
  CloudAccountService,
  CloudDeviceIdentity,
  CloudDeviceItem,
  CloudLoginResult,
  CloudNotificationInboxState,
  CloudNotificationItem,
  CloudPendingRegistration,
  CloudProfile,
  collectUnseenNotifications,
  DEFAULT_CLOUD_SERVER_URL,
  detectAvatarMimeType,
  detectCloudDeviceIdentity,
  isCloudAvatarPath,
  shouldAcceptCloudNotification
} from '../service/CloudAccountService';
import {
  applyAppConfigSnapshot,
  applySyncResponse,
  buildCloudSyncPairingUri,
  buildSyncRequest,
  CloudSyncEventPayload,
  CloudSyncEventStreamHandle,
  CloudSyncLocalState,
  CloudSyncScope,
  CloudSyncService,
  DEFAULT_CLOUD_SYNC_URL,
  normalizeCloudSyncUrl,
  parseCloudSyncPairingUri,
  recordAppConfigUpsert,
  recordLocalFlag,
  recordManualDelete,
  recordManualUpsert,
  recordScheduleUpsert,
  seedInitialPending
} from '../service/CloudSyncService';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { isWallpaperPath } from '../service/Wallpaper';
import { VisibleListCache } from '../service/VisibleListCache';
import { DirectLoginService } from '../service/DirectLoginService';
import { PlatformCredential } from '../service/CredentialStore';
import { selectIdentityName } from '../service/IdentitySelection';
import { finishRestore } from '../service/RestoreCompletion';
import { checkAppUpdate, downloadGitCodeUpdate, openDownloadedUpdate, showMarketUpdate, UpdateChoice } from '../service/UpdateService';
import { GITEA_RELEASE_PAGE, GITCODE_RELEASE_PAGE, GITHUB_RELEASE_PAGE } from '../service/UpdateMetadata';
import { applyAppColorMode, applySystemBars } from '../service/SystemBars';
import { CourseLiveViewService } from '../service/CourseLiveViewService';
import { buildCourseTimeline, nextLiveViewTransitionDelayMs } from '../service/CourseTimeline';
import { openSourceAppOrFallback } from '../service/ExternalAppLauncher';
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
let cachedCloudAvatarKey: string = '';
let cachedCloudAvatarUriValue: string = '';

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
    if (!this.store.isEffectivelyCompleted(item) && !this.store.isDone(item)) {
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
    new NavigationItem('platform_ykt', '雨课堂', '作业、公告与课堂课件'),
    new NavigationItem('platform_chaoxing', '学习通', '作业、考试、网课与公告'),
    new NavigationItem('platform_pigai', '批改网', '待完成与已完成作文'),
    new NavigationItem('course', '学习通网课', '按课程查看未完成任务点'),
    new NavigationItem('timetable', '课表', '本周课程与今日安排'),
    new NavigationItem('ppt', '课堂课件', '雨课堂历史课堂 PPT 预览与导出'),
    new NavigationItem('exams', '考试与成绩', '教务考试安排、成绩与学分'),
    new NavigationItem('utility', '宿舍水电费', '电费查询与水费账单'),
    new NavigationItem('announcement', '公告', '雨课堂课程公告'),
    new NavigationItem('completed', '已完成', '服务端完成与本地勾选项'),
    new NavigationItem('all', '全部', '全部待办与公告')
  ];

  platformYktTab: string = 'homework';
  platformChaoxingTab: string = 'homework';
  platformPigaiTab: string = 'pending';

  private database: AppDatabase = new AppDatabase();
  private syncService: SyncService = new SyncService();
  private directLoginService: DirectLoginService = new DirectLoginService();
  private courseLiveViewService: CourseLiveViewService = new CourseLiveViewService();
  private allowLiveView: boolean = true;
  private liveViewBusy: boolean = false;
  private coursePreviewUntil: number = 0;
  private liveViewTimer: number = -1;
  private isBackgroundInstance: boolean = false;
  liveViewStatus: string = '';
  private context: common.UIAbilityContext | null = null;
  private appContext: common.Context | null = null;
  private cache: SyncCache = new SyncCache();
  private manualTodos: TodoItem[] = [];
  private remoteTodos: TodoItem[] = [];
  private visibleListCache: VisibleListCache<TodoItem> = new VisibleListCache<TodoItem>();
  private lastSyncAttemptAt: number = 0;
  private reminderDay: string = dateKey(new Date());
  private yktSessionGeneration: number = 0;
  private lastExpiredYktSessionId: string = '';
  yktLastAuthDiagnostic: string = '';
  private localStateChain: Promise<void> = Promise.resolve();
  private manualTodoSaving: boolean = false;
  private lastManualSubmitSig: string = '';
  private lastManualSubmitAt: number = 0;

  settings: AppSettings = new AppSettings();
  localState: LocalState = new LocalState();
  schedule: ScheduleFile = new ScheduleFile();
  examCache: ExamCacheFile = new ExamCacheFile();
  gradeCache: GradeCacheFile = new GradeCacheFile();
  electricityCache: ElectricityCacheFile = new ElectricityCacheFile();
  waterCache: WaterCacheFile = new WaterCacheFile();
  academicYear: number = 2026;
  academicSemester: number = 1;
  academicRulesBusy: boolean = false;
  academicRulesStatus: string = AcademicRulesService.buildStatusSummary();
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
  globalSearchActive: boolean = false;
  private preSearchNav: string = 'myday';
  private preSearchSettingsOpen: boolean = false;
  private preSearchUtilityTab: number = 0;
  private searchDebounceTimer: number = -1;
  private appliedSearchKeyword: string = '';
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
  cloudSyncToken: string = '';
  cloudSyncStatus: string = '未启用';
  cloudSyncStateLabel: string = '未启用';
  cloudSyncStateTone: string = 'idle';
  cloudSyncMetaText: string = '';
  cloudSyncTooltipText: string = '云同步：未启用\n请前往「设置 → 备份与关于」开启';
  cloudSyncBusy: boolean = false;
  private cloudSyncLastFailed: boolean = false;
  private cloudSyncRealtimeConnected: boolean = false;
  private cloudSyncState: CloudSyncLocalState = new CloudSyncLocalState();
  private cloudSyncDebounceTimer: number = -1;
  private cloudSyncPeriodicTimer: number = -1;
  private cloudSyncEventStream: CloudSyncEventStreamHandle | null = null;
  private cloudSyncReconnectTimer: number = -1;
  private cloudSyncReconnectAttempt: number = 0;
  cloudAccountBusy: boolean = false;
  cloudAccountStatus: string = '';
  cloudAccountDevices: CloudDeviceItem[] = [];
  cloudPendingRegistration: CloudPendingRegistration | null = null;
  cloudPairCode: string = '';
  cloudPairCodeExpiresAt: number = 0;
  private cloudPendingPollTimer: number = -1;
  private cloudNotificationState: CloudNotificationInboxState = new CloudNotificationInboxState();
  private cloudPushTokenRefreshPending: boolean = false;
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
  jwKeepAliveState: string = 'idle';
  jwKeepAliveMessage: string = '';
  portalKeepAliveState: string = 'idle';
  portalKeepAliveMessage: string = '';
  private lastJwKeepAliveAt: number = 0;
  private lastPortalKeepAliveAt: number = 0;
  private jwKeepAliveBusy: boolean = false;
  private portalKeepAliveBusy: boolean = false;

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    await this.initializeInternal(context, false);
  }

  async initializeBackground(context: common.Context): Promise<void> {
    await this.initializeInternal(context, true);
  }

  private async initializeInternal(context: common.Context, background: boolean): Promise<void> {
    this.appContext = context;
    this.isBackgroundInstance = background;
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
    try {
      AcademicRulesService.loadFromDiskOrBaseline(context.filesDir);
      this.academicRulesStatus = AcademicRulesService.buildStatusSummary();
    } catch (_) {
    }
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
    const now = new Date();
    const fallbackYear = now.getMonth() >= 7 ? now.getFullYear() : now.getFullYear() - 1;
    const fallbackSem = (now.getMonth() >= 7 || now.getMonth() === 0) ? 1 : 2;
    const termYear = this.settings.term > 0 ? Math.floor(this.settings.term / 100) : fallbackYear;
    const termSem = this.settings.term > 0 ? Math.max(1, Math.min(3, this.settings.term % 100)) : fallbackSem;
    this.academicYear = this.examCache.lastAcademicYear > 0
      ? this.examCache.lastAcademicYear : termYear;
    this.academicSemester = this.examCache.lastSemester > 0
      ? this.examCache.lastSemester : termSem;
    this.currentWeek = Math.max(1, Math.min(30, computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1));
    this.rebuildTodos();
    if (!background) {
      this.backgroundSyncStatus = await BackgroundSyncService.configure(this.backgroundSyncIntervalMinutes());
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
    this.cloudSyncState = this.database.loadCloudSyncState();
    this.cloudNotificationState = this.database.loadCloudNotificationInboxState();
    this.cloudSyncToken = await this.database.loadCloudSyncToken();
    this.cloudPendingRegistration = await this.database.loadCloudPendingRegistration();
    if (this.settings.cloudSyncDeviceId.trim().length === 0) {
      this.settings.cloudSyncDeviceId = createId('harmony-').substring(0, 24);
      this.database.saveSettings(this.settings).catch(() => {});
    }
    this.updateCloudSyncIdleStatus();
    if (!background) {
      this.restartCloudSyncPeriodicTimer();
      this.restartCloudSyncRealtimeListener();
      if (this.cloudPendingRegistration !== null && this.cloudSyncToken.trim().length < 32) {
        this.startCloudPendingPoll();
      }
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
    if (this.settings.cloudSyncEnabled && this.cloudSyncToken.length >= 32) {
      await this.syncCloud(true);
    }
    if (!background && this.isCloudAccountSignedIn()) {
      this.refreshCloudAccountMe().catch(() => {});
      this.pullCloudNotifications().catch(() => {});
    }
  }

  private notify(): void {
    this.revision++;
  }

  private clearLiveViewTimer(): void {
    if (this.liveViewTimer >= 0) {
      clearTimeout(this.liveViewTimer);
      this.liveViewTimer = -1;
    }
  }

  private liveViewUpcomingWindowMinutes(): number {
    return Math.max(30, Math.min(60, this.settings.normalizedClassReminderMinutes()));
  }

  private backgroundSyncIntervalMinutes(): number {
    const minutes = this.settings.normalizedAutoRefreshMinutes();
    if (minutes === 0 && this.settings.courseLiveViewEnabled) {
      return 20;
    }
    return minutes;
  }

  private scheduleNextLiveViewTick(): void {
    this.clearLiveViewTimer();
    if (this.isBackgroundInstance || !this.initialized || !this.allowLiveView || !this.settings.courseLiveViewEnabled) {
      return;
    }
    const now = Date.now();
    let delay = 0;
    if (this.coursePreviewUntil > now) {
      delay = Math.max(1000, this.coursePreviewUntil - now + 100);
    } else {
      delay = nextLiveViewTransitionDelayMs(this.todayClasses(), now, this.liveViewUpcomingWindowMinutes());
    }
    if (delay > 0) {
      this.liveViewTimer = setTimeout(() => {
        this.liveViewTimer = -1;
        this.refreshCourseLiveView().catch(() => {});
      }, Math.min(delay, 2147483647));
    }
  }

  private async syncLocalStateFromDatabase(): Promise<void> {
    const diskLocal = this.database.loadLocalState();
    const addedDone: string[] = [];
    const removedDone: string[] = [];
    for (const id of diskLocal.done) {
      if (!contains(this.localState.done, id)) {
        addedDone.push(id);
      }
    }
    for (const id of this.localState.done) {
      if (!contains(diskLocal.done, id)) {
        removedDone.push(id);
      }
    }
    const addedRead: string[] = [];
    const removedRead: string[] = [];
    for (const id of diskLocal.readAnnouncements) {
      if (!contains(this.localState.readAnnouncements, id)) {
        addedRead.push(id);
      }
    }
    for (const id of this.localState.readAnnouncements) {
      if (!contains(diskLocal.readAnnouncements, id)) {
        removedRead.push(id);
      }
    }
    if (addedDone.length === 0 && removedDone.length === 0 &&
      addedRead.length === 0 && removedRead.length === 0) {
      return;
    }
    this.localState = diskLocal;
    this.rebuildTodos();
    this.notify();
    for (const id of addedDone) {
      this.enqueueCloudSyncFlag('done', id, true);
    }
    for (const id of removedDone) {
      this.enqueueCloudSyncFlag('done', id, false);
    }
    for (const id of addedRead) {
      this.enqueueCloudSyncFlag('read', id, true);
    }
    for (const id of removedRead) {
      this.enqueueCloudSyncFlag('read', id, false);
    }
    this.refreshReminders().catch(() => {});
  }

  async onAppForeground(): Promise<void> {
    if (!this.initialized) {
      return;
    }
    await this.syncLocalStateFromDatabase();
    await this.refreshCourseLiveView();
    if (this.isCloudAccountSignedIn()) {
      this.pullCloudNotifications().catch(() => {});
    }
  }

  async refreshCourseLiveView(): Promise<void> {
    if (!this.allowLiveView || this.liveViewBusy) return;
    if (Date.now() < this.coursePreviewUntil && this.settings.courseLiveViewEnabled) {
      this.scheduleNextLiveViewTick();
      return;
    }
    this.coursePreviewUntil = 0;
    this.liveViewBusy = true;
    try {
      const timeline = this.settings.courseLiveViewEnabled
        ? buildCourseTimeline(this.todayClasses(), Date.now(), this.liveViewUpcomingWindowMinutes())
        : null;
      this.liveViewStatus = await this.courseLiveViewService.synchronize(timeline);
    } catch (error) {
      this.liveViewStatus = `课程实况窗更新失败：${this.errorMessage(error)}`;
    } finally {
      this.liveViewBusy = false;
      this.scheduleNextLiveViewTick();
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
      this.scheduleNextLiveViewTick();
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
        const timeline = buildCourseTimeline(this.todayClasses(), Date.now(), this.liveViewUpcomingWindowMinutes());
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
      this.scheduleNextLiveViewTick();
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
      this.updateChoice = await checkAppUpdate(this.context, this.settings.updateSource);
      if (this.updateChoice.source === 'market') {
        this.updateMessage = this.updateChoice.version ? `应用市场有新版本 ${this.updateChoice.version}` : '应用市场有新版本';
      } else if (this.updateChoice.source === 'gitea') {
        this.updateMessage = `Gitea 镜像有新版本 ${this.updateChoice.version}`;
      } else if (this.updateChoice.source === 'github') {
        this.updateMessage = `GitHub 有新版本 ${this.updateChoice.version}`;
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
      } else if (this.updateChoice.source === 'gitea' ||
        this.updateChoice.source === 'github' ||
        this.updateChoice.source === 'gitcode') {
        this.updateMessage = '正在后台下载更新，您可以继续使用应用';
        this.notify();
        const path = await downloadGitCodeUpdate(this.context, this.updateChoice.url);
        this.updateMessage = '下载完成，正在打开系统安装界面';
        this.notify();
        try {
          await openDownloadedUpdate(this.context, path);
          this.updateMessage = '请在系统安装界面确认覆盖更新';
        } catch (_) {
          this.updateMessage = '更新已下载，但无法打开安装界面；可前往发布页下载安装';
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

  async openGiteaReleasePage(): Promise<void> {
    await this.openLink(GITEA_RELEASE_PAGE);
  }

  async openGitHubReleasePage(): Promise<void> {
    await this.openLink(GITHUB_RELEASE_PAGE);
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
    const prevTermStartDate = this.settings.termStartDate;
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      if (this.settings.cloudSyncPeriodSchedules && next.termStartDate !== prevTermStartDate) {
        recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
        this.persistAndScheduleCloudSync();
      }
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

  dispose(): void {
    this.clearSearchDebounce();
    this.clearLiveViewTimer();
    this.stopCloudPendingPoll();
    this.stopCloudSyncRealtimeListener();
    if (this.cloudSyncPeriodicTimer >= 0) {
      clearInterval(this.cloudSyncPeriodicTimer);
      this.cloudSyncPeriodicTimer = -1;
    }
    if (this.cloudSyncDebounceTimer >= 0) {
      clearTimeout(this.cloudSyncDebounceTimer);
      this.cloudSyncDebounceTimer = -1;
    }
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
  }

  private clearSearchDebounce(): void {
    if (this.searchDebounceTimer >= 0) {
      clearTimeout(this.searchDebounceTimer);
      this.searchDebounceTimer = -1;
    }
  }

  private clearSearchSilently(): void {
    this.clearSearchDebounce();
    this.globalSearchActive = false;
    this.searchText = '';
    this.appliedSearchKeyword = '';
  }

  private isNonTodoNav(nav: string): boolean {
    return nav === 'timetable' || nav === 'ppt' || nav === 'utility' || nav === 'exams' || nav === 'course';
  }

  overdueCount(): number {
    const now = Date.now();
    return this.todos.filter((item: TodoItem): boolean =>
      item.kind !== TodoKind.Announcement &&
      !this.isEffectivelyCompleted(item) &&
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
    this.clearSearchSilently();
    this.selectedNav = key;
    if (key === 'utility') this.utilityTab = 0;
    this.selectedItem = null;
    this.selectedCourse = null;
    this.settingsOpen = false;
    this.notify();
  }

  setPlatformTab(nav: string, tab: string): void {
    if (nav === 'platform_ykt') {
      if (tab === 'ppt') {
        this.selectNavigation('ppt');
        return;
      }
      if (tab === 'homework' || tab === 'announcement') {
        this.platformYktTab = tab;
        this.selectedItem = null;
        this.selectedCourse = null;
        this.notify();
      }
      return;
    }
    if (nav === 'platform_chaoxing') {
      if (tab === 'homework' || tab === 'exam' || tab === 'course' || tab === 'announcement') {
        this.platformChaoxingTab = tab;
        this.selectedItem = null;
        this.selectedCourse = null;
        this.notify();
      }
      return;
    }
    if (nav === 'platform_pigai') {
      if (tab === 'pending' || tab === 'completed') {
        this.platformPigaiTab = tab;
        this.selectedItem = null;
        this.selectedCourse = null;
        this.notify();
      }
    }
  }

  openUtility(tab: number): void {
    this.selectNavigation('utility');
    this.utilityTab = tab > 0 ? 1 : 0;
    this.notify();
  }

  openSettings(): void {
    this.clearSearchSilently();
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

  isGlobalSearchMode(): boolean {
    return this.globalSearchActive || this.searchText.trim().length > 0;
  }

  beginGlobalSearch(initialKeyword: string = ''): void {
    if (!this.globalSearchActive) {
      this.preSearchNav = this.selectedNav;
      this.preSearchSettingsOpen = this.settingsOpen;
      this.preSearchUtilityTab = this.utilityTab;
    }
    this.clearSearchDebounce();
    this.globalSearchActive = true;
    this.settingsOpen = false;
    this.selectedItem = null;
    this.selectedCourse = null;
    if (this.isNonTodoNav(this.selectedNav)) {
      this.selectedNav = 'all';
    }
    this.searchText = initialKeyword;
    this.appliedSearchKeyword = initialKeyword.trim();
    this.notify();
  }

  exitGlobalSearch(restoreOrigin: boolean = true): void {
    this.clearSearchDebounce();
    this.searchText = '';
    this.appliedSearchKeyword = '';
    if (this.globalSearchActive) {
      this.globalSearchActive = false;
      if (restoreOrigin) {
        this.selectedNav = this.preSearchNav;
        this.utilityTab = this.preSearchUtilityTab;
        this.settingsOpen = this.preSearchSettingsOpen;
        this.selectedItem = null;
        this.selectedCourse = null;
      }
    }
    this.notify();
  }

  setSearchText(value: string): void {
    const wasEmpty = this.searchText.trim().length === 0;
    this.searchText = value;
    this.clearSearchDebounce();
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      this.appliedSearchKeyword = '';
      if (this.globalSearchActive) {
        this.exitGlobalSearch(true);
      } else {
        this.notify();
      }
      return;
    }
    if (!this.globalSearchActive && (this.settingsOpen || this.isNonTodoNav(this.selectedNav))) {
      this.preSearchNav = this.selectedNav;
      this.preSearchSettingsOpen = this.settingsOpen;
      this.preSearchUtilityTab = this.utilityTab;
      this.globalSearchActive = true;
      this.settingsOpen = false;
      this.selectedItem = null;
      this.selectedCourse = null;
      if (this.isNonTodoNav(this.selectedNav)) {
        this.selectedNav = 'all';
      }
    }
    if (wasEmpty) {
      this.appliedSearchKeyword = trimmed;
      this.notify();
    } else {
      this.searchDebounceTimer = setTimeout(() => {
        this.searchDebounceTimer = -1;
        this.appliedSearchKeyword = this.searchText.trim();
        this.notify();
      }, 120);
    }
  }

  isPlatformCompleted(item: TodoItem): boolean {
    return item.kind === TodoKind.Homework && item.status === TodoStatus.Completed;
  }

  isEffectivelyCompleted(item: TodoItem): boolean {
    return item.kind !== TodoKind.Announcement &&
      (this.isPlatformCompleted(item) || this.isDone(item));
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
      (): TodoItem[] => TodoGrouping.regroup(this.collectVisible(this.selectedNav, this.appliedSearchKeyword), this.groupMode()),
      (item: TodoItem): string => this.groupLabel(item));
  }

  private globalSearchRank(item: TodoItem): number {
    if (item.kind === TodoKind.Announcement) {
      return 1;
    }
    return this.isEffectivelyCompleted(item) ? 2 : 0;
  }

  private collectVisible(nav: string, keyword: string): TodoItem[] {
    const now = Date.now();
    const today = startOfDay(now);
    let items = this.todos.filter((item: TodoItem) => this.matches(item, keyword));
    if (keyword.length > 0) {
      items.sort((left: TodoItem, right: TodoItem) => {
        const leftRank = this.globalSearchRank(left);
        const rightRank = this.globalSearchRank(right);
        if (leftRank !== rightRank) {
          return leftRank - rightRank;
        }
        if (leftRank === 1) {
          const read = Number(this.isDone(left)) - Number(this.isDone(right));
          return read !== 0 ? read : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
        }
        if (leftRank === 2) {
          return (right.effectiveDueAt() ?? 0) - (left.effectiveDueAt() ?? 0);
        }
        const star = this.compareStarFirst(left, right);
        return star !== 0 ? star : this.compareDue(left, right);
      });
      return items;
    }
    switch (nav) {
      case 'myday':
        items = items.filter((item: TodoItem) => item.kind !== TodoKind.Announcement &&
          !this.isEffectivelyCompleted(item) &&
          (this.isInMyDay(item) ||
          (item.effectiveDueAt() !== null && startOfDay(item.effectiveDueAt() as number) <= today)));
        items.sort((left: TodoItem, right: TodoItem) => {
          const star = this.compareStarFirst(left, right);
          return star !== 0 ? star : this.compareDue(left, right);
        });
        break;
      case 'planned':
        items = items.filter((item: TodoItem) => item.kind !== TodoKind.Announcement &&
          item.effectiveDueAt() !== null && !this.isEffectivelyCompleted(item));
        items = this.orderItems(items);
        break;
      case 'homework':
        items = items.filter((item: TodoItem) => item.kind === TodoKind.Homework);
        items.sort((left: TodoItem, right: TodoItem) => {
          const status = Number(this.isEffectivelyCompleted(left)) - Number(this.isEffectivelyCompleted(right));
          return status !== 0 ? status : this.compareByPreference(left, right);
        });
        break;
      case 'platform_ykt':
        items = items.filter((item: TodoItem) => item.source() === TodoSource.Ykt);
        if (this.platformYktTab === 'announcement') {
          items = items.filter((item: TodoItem) => item.kind === TodoKind.Announcement);
          items.sort((left: TodoItem, right: TodoItem) => {
            const read = Number(this.isDone(left)) - Number(this.isDone(right));
            if (read !== 0) {
              return read;
            }
            const star = this.compareStarFirst(left, right);
            return star !== 0 ? star : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
          });
        } else {
          items = items.filter((item: TodoItem) => item.kind === TodoKind.Homework);
          if (this.settings.hideLocallyDone) {
            items = items.filter((item: TodoItem) => !this.isEffectivelyCompleted(item));
          }
          items.sort((left: TodoItem, right: TodoItem) => {
            const status = Number(this.isEffectivelyCompleted(left)) - Number(this.isEffectivelyCompleted(right));
            return status !== 0 ? status : this.compareByPreference(left, right);
          });
        }
        break;
      case 'platform_chaoxing':
        items = items.filter((item: TodoItem) => item.source() === TodoSource.Chaoxing);
        if (this.platformChaoxingTab === 'announcement') {
          items = items.filter((item: TodoItem) => item.kind === TodoKind.Announcement);
          items.sort((left: TodoItem, right: TodoItem) => {
            const read = Number(this.isDone(left)) - Number(this.isDone(right));
            if (read !== 0) {
              return read;
            }
            const star = this.compareStarFirst(left, right);
            return star !== 0 ? star : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
          });
        } else if (this.platformChaoxingTab === 'course') {
          return [];
        } else {
          if (this.platformChaoxingTab === 'exam') {
            items = items.filter((item: TodoItem) =>
              item.kind === TodoKind.Homework && item.id.startsWith('hw-cx-exam-'));
          } else {
            items = items.filter((item: TodoItem) =>
              item.kind === TodoKind.Homework && !item.id.startsWith('hw-cx-exam-'));
          }
          if (this.settings.hideLocallyDone) {
            items = items.filter((item: TodoItem) => !this.isEffectivelyCompleted(item));
          }
          items.sort((left: TodoItem, right: TodoItem) => {
            const status = Number(this.isEffectivelyCompleted(left)) - Number(this.isEffectivelyCompleted(right));
            return status !== 0 ? status : this.compareByPreference(left, right);
          });
        }
        break;
      case 'platform_pigai':
        items = items.filter((item: TodoItem) =>
          item.source() === TodoSource.Pigai && item.kind === TodoKind.Homework);
        if (this.platformPigaiTab === 'completed') {
          items = items.filter((item: TodoItem) => this.isEffectivelyCompleted(item));
          items.sort((left: TodoItem, right: TodoItem) =>
            (right.effectiveDueAt() ?? 0) - (left.effectiveDueAt() ?? 0));
        } else {
          items = items.filter((item: TodoItem) => !this.isEffectivelyCompleted(item));
          items = this.orderItems(items);
        }
        break;
      case 'announcement':
        items = items.filter((item: TodoItem) => item.kind === TodoKind.Announcement);
        items.sort((left: TodoItem, right: TodoItem) => {
          const read = Number(this.isDone(left)) - Number(this.isDone(right));
          if (read !== 0) {
            return read;
          }
          const star = this.compareStarFirst(left, right);
          return star !== 0 ? star : (right.publishedAt ?? 0) - (left.publishedAt ?? 0);
        });
        break;
      case 'completed':
        items = items.filter((item: TodoItem) => this.isEffectivelyCompleted(item));
        items.sort((left: TodoItem, right: TodoItem) =>
          (right.effectiveDueAt() ?? 0) - (left.effectiveDueAt() ?? 0));
        break;
      case 'all':
        items = items.filter((item: TodoItem) => !this.isEffectivelyCompleted(item));
        items.sort((left: TodoItem, right: TodoItem) => {
          const star = this.compareStarFirst(left, right);
          return star !== 0 ? star : this.compareDue(left, right);
        });
        break;
      default:
        return [];
    }
    if (this.settings.hideLocallyDone && nav === 'homework') {
      items = items.filter((item: TodoItem) => !this.isEffectivelyCompleted(item));
    }
    return items;
  }

  private orderItems(items: TodoItem[]): TodoItem[] {
    items.sort((left: TodoItem, right: TodoItem) => this.compareByPreference(left, right));
    return items;
  }

  private compareStarFirst(left: TodoItem, right: TodoItem): number {
    return Number(this.isStarred(right)) - Number(this.isStarred(left));
  }

  private compareByPreference(left: TodoItem, right: TodoItem): number {
    const star = this.compareStarFirst(left, right);
    if (star !== 0) {
      return star;
    }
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
    if (this.appliedSearchKeyword.length > 0) {
      return 0;
    }
    return TodoGrouping.supports(this.selectedNav)
      ? TodoGrouping.normalize(this.settings.listGroupModeIndex) : 0;
  }

  supportsGrouping(): boolean {
    return this.appliedSearchKeyword.length === 0 && !this.isGlobalSearchMode() && TodoGrouping.supports(this.selectedNav);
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
    if (key === 'platform_ykt') {
      return this.todos.filter((item: TodoItem) =>
        item.source() === TodoSource.Ykt && item.kind === TodoKind.Homework && !this.isEffectivelyCompleted(item)).length;
    }
    if (key === 'platform_chaoxing') {
      return this.todos.filter((item: TodoItem) =>
        item.source() === TodoSource.Chaoxing && item.kind === TodoKind.Homework && !this.isEffectivelyCompleted(item)).length;
    }
    if (key === 'platform_pigai') {
      return this.todos.filter((item: TodoItem) =>
        item.source() === TodoSource.Pigai && item.kind === TodoKind.Homework && !this.isEffectivelyCompleted(item)).length;
    }
    if (key === 'timetable' || key === 'ppt' || key === 'exams' || key === 'utility') {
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
    if (this.isGlobalSearchMode()) {
      const count = this.visibleTodos().length;
      return count > 0 ? `共 ${count} 条全站结果` : '全站搜索 · 0 项';
    }
    if (this.selectedNav === 'course' ||
      (this.selectedNav === 'platform_chaoxing' && this.platformChaoxingTab === 'course')) {
      const pending = this.courses.filter((course: CourseSummary) => course.pendingCount > 0).length;
      return `${this.courses.length} 门课程 · ${pending} 门有待完成任务点`;
    }
    const now = Date.now();
    const visible = this.visibleTodos();
    const count = visible.length;
    const overdue = visible.filter((item: TodoItem) =>
      item.kind !== TodoKind.Announcement && !this.isEffectivelyCompleted(item) && item.isOverdue(now)).length;
    return overdue > 0 ? `${count} 项 · ${overdue} 项已逾期` : `${count} 项`;
  }

  todayClasses(): ClassSession[] {
    return Timetable.sessionsForDate(this.schedule.items, this.schedule.periods, new Date(),
      this.settings.termStartDate, this.settings.term, this.schedule.overrides);
  }

  weekClasses(weekday: number): ScheduleItem[] {
    return Timetable.weekClasses(
      this.schedule.items,
      this.schedule.periods,
      this.currentWeek,
      weekday,
      this.settings.term,
      this.schedule.overrides,
      this.settings.termStartDate
    );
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
    if (this.isPlatformCompleted(item)) {
      return Promise.resolve();
    }
    let nextEnabled = false;
    const bucket = item.kind === TodoKind.Announcement ? 'read' : 'done';
    return this.enqueueLocalState((next: LocalState): boolean => {
      const enabled = !this.isDone(item);
      nextEnabled = enabled;
      if (item.kind === TodoKind.Announcement) {
        next.readAnnouncements = setMarker(next.readAnnouncements, item.id, enabled);
      } else {
        next.done = setMarker(next.done, item.id, enabled);
      }
      return true;
    }, true).then(() => {
      this.enqueueCloudSyncFlag(bucket, item.id, nextEnabled);
    });
  }

  toggleStar(item: TodoItem): Promise<void> {
    let nextEnabled = false;
    return this.enqueueLocalState((next: LocalState): boolean => {
      nextEnabled = !this.isStarred(item);
      next.starred = setMarker(next.starred, item.id, nextEnabled);
      return true;
    }, false).then(() => {
      this.enqueueCloudSyncFlag('star', item.id, nextEnabled);
    });
  }

  toggleMyDay(item: TodoItem): Promise<void> {
    let nextEnabled = false;
    return this.enqueueLocalState((next: LocalState): boolean => {
      nextEnabled = !this.isInMyDay(item);
      next.inMyDay = setMarker(next.inMyDay, item.id, nextEnabled);
      return true;
    }, false).then(() => {
      this.enqueueCloudSyncFlag('myday', item.id, nextEnabled);
    });
  }

  markAllRead(): Promise<void> {
    let markedIds: string[] = [];
    return this.enqueueLocalState((next: LocalState): boolean => {
      const unread = this.todos.filter((item: TodoItem) => item.kind === TodoKind.Announcement && !this.isDone(item));
      if (unread.length === 0) {
        return false;
      }
      markedIds = [];
      for (const item of unread) {
        next.readAnnouncements = setMarker(next.readAnnouncements, item.id, true);
        markedIds.push(item.id);
      }
      return true;
    }, false).then(() => {
      if (markedIds.length > 0) {
        for (const id of markedIds) {
          recordLocalFlag(this.cloudSyncState, 'read', id, true);
        }
        this.persistAndScheduleCloudSync();
      }
    });
  }

  async saveManualTodo(draft: ManualTodoDraft, existing: TodoItem | null): Promise<string> {
    const title = draft.title.trim();
    if (title.length === 0) {
      return '标题不能为空';
    }
    if (draft.dueAt !== null && draft.remindAt !== null && draft.remindAt > draft.dueAt) {
      return '提醒时间不能晚于截止时间';
    }
    const noteTrimmed = draft.note.trim();
    const submitSig = `${title}|${draft.dueAt ?? ''}|${draft.remindAt ?? ''}|${draft.priority}|${noteTrimmed}`;
    if (!existing) {
      if (this.manualTodoSaving) {
        return '正在保存，请勿重复提交';
      }
      if (submitSig === this.lastManualSubmitSig && Date.now() - this.lastManualSubmitAt < 2500) {
        return '';
      }
    }
    const item = existing ? TodoItem.from(existing) : new TodoItem();
    if (!existing) {
      item.id = createId('man-');
      item.kind = TodoKind.Custom;
      item.status = TodoStatus.NotStarted;
    }
    item.title = title;
    item.sourceUrl = '';
    item.dueAt = draft.dueAt;
    item.remindAt = draft.remindAt;
    item.priority = draft.priority;
    item.tags = normalizeTags(draft.tags);
    item.note = noteTrimmed;
    const next = existing
      ? this.manualTodos.map((value: TodoItem) => value.id === item.id ? item : value)
      : this.manualTodos.concat(item);
    this.manualTodoSaving = true;
    try {
      await this.database.saveManualTodos(next);
      this.manualTodos = next;
      if (!existing) {
        this.lastManualSubmitSig = submitSig;
        this.lastManualSubmitAt = Date.now();
      }
      if (this.settings.cloudSyncManualTodos) {
        recordManualUpsert(this.cloudSyncState, item);
        this.persistAndScheduleCloudSync(!existing && this.settings.cloudSyncOnNewItem);
      }
      this.rebuildTodos();
      this.selectedItem = item;
      await this.refreshReminders();
      this.notify();
      return '';
    } catch (error) {
      return `保存失败：${this.errorMessage(error)}`;
    } finally {
      this.manualTodoSaving = false;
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
      recordManualDelete(this.cloudSyncState, item.id);
      this.persistAndScheduleCloudSync();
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
    next.overrides = this.schedule.overrides;
    next.timetables = this.schedule.timetables;
    next.activeTimetableId = this.schedule.activeTimetableId;
    next.periodSchedules = this.schedule.periodSchedules;
    next.items = this.schedule.items.map((value: ScheduleItem) => value.id === saved.id ? saved : value);
    if (!this.schedule.items.some((value: ScheduleItem) => value.id === saved.id)) {
      next.items.push(saved);
    }
    try {
      await this.database.saveSchedule(next);
      this.schedule = next;
      if (this.settings.cloudSyncPeriodSchedules) {
        recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
        this.persistAndScheduleCloudSync();
      }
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

  async checkAcademicRulesUpdate(): Promise<string> {
    if (this.academicRulesBusy) {
      return '';
    }
    this.academicRulesBusy = true;
    this.notify();
    try {
      const filesDir = this.appContext !== null ? this.appContext.filesDir : '';
      const result = await AcademicRulesService.checkAndApplyUpdate(filesDir);
      this.academicRulesStatus = AcademicRulesService.buildStatusSummary();
      this.notify();
      return result.message;
    } finally {
      this.academicRulesBusy = false;
      this.notify();
    }
  }

  async resetAcademicRules(): Promise<string> {
    if (this.academicRulesBusy) {
      return '';
    }
    const filesDir = this.appContext !== null ? this.appContext.filesDir : '';
    AcademicRulesService.resetToBuiltIn(filesDir);
    this.academicRulesStatus = AcademicRulesService.buildStatusSummary();
    this.notify();
    return '已恢复默认内置教务规则';
  }

  async saveExamItems(items: ExamInfo[], year: number, semester: number): Promise<string> {
    const replacedTerms = new Set<string>();
    replacedTerms.add(`${year}|${semester}`);
    for (const item of items) {
      replacedTerms.add(`${item.academicYear}|${item.semester}`);
    }
    const kept = this.examCache.items.filter((item: ExamInfo): boolean =>
      item.isManual || !replacedTerms.has(`${item.academicYear}|${item.semester}`));
    const merged: ExamInfo[] = [];
    const seen = new Set<string>();
    for (const item of kept.concat(items)) {
      const key = item.isManual
        ? `manual:${item.id.length > 0 ? item.id : `${item.academicYear}|${item.semester}|${item.courseName}|${item.startAt}`}`
        : `${item.academicYear}|${item.semester}|${item.courseName}|${item.startAt}-${item.endAt}|${item.location}`;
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

  async addManualExam(draft: ExamInfo): Promise<string> {
    const exam = new ExamInfo();
    exam.id = draft.id.trim().length > 0 ? draft.id.trim() : createId('manual-exam-');
    exam.academicYear = draft.academicYear > 0 ? draft.academicYear : this.academicYear;
    exam.semester = draft.semester > 0 ? draft.semester : this.academicSemester;
    exam.courseName = draft.courseName.trim();
    exam.courseCode = draft.courseCode.trim();
    exam.examName = draft.examName.trim();
    exam.examMethod = draft.examMethod.trim();
    exam.location = draft.location.trim();
    exam.campus = draft.campus.trim();
    exam.seatNumber = draft.seatNumber.trim();
    exam.remark = draft.remark.trim();
    exam.startAt = draft.startAt;
    exam.endAt = draft.endAt;
    exam.isManual = true;
    if (exam.courseName.length === 0) {
      return '请输入课程名称';
    }
    const cache = new ExamCacheFile();
    cache.items = this.examCache.items.concat([exam]);
    cache.lastAcademicYear = this.academicYear;
    cache.lastSemester = this.academicSemester;
    cache.syncedAt = Date.now();
    try {
      await this.database.saveExamCache(cache);
    } catch (error) {
      return `手动考试保存失败：${this.errorMessage(error)}`;
    }
    this.examCache = cache;
    this.notify();
    return '';
  }

  async deleteManualExam(id: string): Promise<string> {
    const targetId = id.trim();
    if (targetId.length === 0) {
      return '无效的考试记录';
    }
    const nextItems = this.examCache.items.filter((item: ExamInfo): boolean =>
      !(item.isManual && item.id === targetId));
    if (nextItems.length === this.examCache.items.length) {
      return '';
    }
    const cache = new ExamCacheFile();
    cache.items = nextItems;
    cache.lastAcademicYear = this.academicYear;
    cache.lastSemester = this.academicSemester;
    cache.syncedAt = Date.now();
    try {
      await this.database.saveExamCache(cache);
    } catch (error) {
      return `删除手动考试失败：${this.errorMessage(error)}`;
    }
    this.examCache = cache;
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
      const now = Date.now();
      const cache = recordElectricitySnapshots(this.electricityCache, rooms, now);
      const range = ElectricityService.sixMonthRange(now);
      const fetchedDaily: ElectricityDailyRecord[] = [];
      let dailyError = '';
      for (const room of rooms) {
        try {
          const daily = await ElectricityService.fetchDailyRecords(account, room.roomVerify, range[0], range[1]);
          for (const item of daily) {
            fetchedDaily.push(item);
          }
        } catch (error) {
          if (dailyError.length === 0) {
            dailyError = this.errorMessage(error);
          }
        }
      }
      if (fetchedDaily.length > 0) {
        cache.dailyRecords = ElectricityService.mergeDailyRecords(cache.dailyRecords, fetchedDaily);
      }
      await this.database.saveElectricityCache(cache);
      this.electricityCache = cache;
      this.electricityStatus = (fetchedDaily.length === 0 && dailyError.length > 0)
        ? `已更新 ${rooms.length} 个宿舍电费（日报暂不可用：${dailyError}）`
        : `已更新 ${rooms.length} 个宿舍的电费`;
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
      if (this.settings.cloudSyncEnabled) {
        recordAppConfigUpsert(this.cloudSyncState, this.settings);
        this.persistAndScheduleCloudSync();
      }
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
      if (this.settings.cloudSyncEnabled) {
        recordAppConfigUpsert(this.cloudSyncState, this.settings);
        this.persistAndScheduleCloudSync();
      }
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
    next.overrides = this.schedule.overrides;
    next.timetables = this.schedule.timetables;
    next.activeTimetableId = this.schedule.activeTimetableId;
    next.periodSchedules = this.schedule.periodSchedules;
    next.items = this.schedule.items.filter((value: ScheduleItem) => value.id !== item.id);
    try {
      await this.database.saveSchedule(next);
      this.schedule = next;
      if (this.settings.cloudSyncPeriodSchedules) {
        recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
        this.persistAndScheduleCloudSync();
      }
      await this.refreshReminders();
    } catch (error) {
      this.statusMessage = `删除失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async importSchedule(snapshot: string, pageUrl: string = ''): Promise<string> {
    const text = snapshot.trim();
    if (text.length === 0) {
      return '未能读取到页面内容，请确认课表页已加载完成后再抓取';
    }
    const parsed = parseJwAuto(pageUrl, text, this.settings.term, this.schedule.periods);
    if (parsed.items.length === 0) {
      const detail = parsed.warnings.length > 0 ? parsed.warnings.slice(0, 3).join('；') : '未识别到课表结构';
      return `未能导入课表（${parsed.systemLabel}）：${detail}`;
    }
    const upgradePeriods = shouldUpgradePeriods(
      this.schedule.items,
      this.schedule.periods,
      parsed.items,
      parsed.inferredPeriods
    );
    const nextPeriods = upgradePeriods
      ? Timetable.normalizePeriods(parsed.inferredPeriods)
      : this.schedule.periods;
    const outcome: ScheduleMergeOutcome = ScheduleMerge.syncImportedTerm(this.schedule.items, parsed.items, this.settings.term);
    if (outcome.error.length > 0) {
      return outcome.error;
    }
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = nextPeriods;
    next.overrides = this.schedule.overrides;
    next.timetables = this.schedule.timetables;
    next.activeTimetableId = this.schedule.activeTimetableId;
    next.periodSchedules = this.schedule.periodSchedules;
    next.items = upgradePeriods
      ? outcome.items.map((item: ScheduleItem) => {
          const updated = ScheduleItem.from(item);
          const times = Timetable.resolveTime(updated, nextPeriods);
          updated.startTime = times[0];
          updated.endTime = times[1];
          return updated;
        })
      : outcome.items;
    try {
      await this.database.saveSchedule(next);
    } catch (error) {
      return `保存失败，未写入任何课程：${this.errorMessage(error)}`;
    }
    this.schedule = next;
    let inferredStartUpdated = false;
    if (this.settings.termStartDate.trim().length === 0 && parsed.inferredTermStartDate.length > 0) {
      const updatedSettings = AppSettings.from(this.settings);
      updatedSettings.termStartDate = parsed.inferredTermStartDate;
      this.settings = updatedSettings;
      this.database.saveSettings(updatedSettings).catch(() => {});
      this.goCurrentWeek();
      inferredStartUpdated = true;
    }
    if (this.settings.cloudSyncPeriodSchedules) {
      recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
      this.persistAndScheduleCloudSync();
    }
    if (inferredStartUpdated && this.settings.cloudSyncEnabled) {
      recordAppConfigUpsert(this.cloudSyncState, this.settings);
      this.persistAndScheduleCloudSync();
    }
    await this.refreshReminders();
    this.notify();
    const warnPart = parsed.warnings.length > 0 ? `；${parsed.warnings[0]}` : '';
    return `导入完成（${parsed.systemLabel}）：${outcome.result.describe()}${warnPart}`;
  }

  async importScheduleText(text: string): Promise<string> {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return '课表文本不能为空';
    }
    let items: ScheduleItem[] = [];
    let nextPeriods = this.schedule.periods;
    let inferredStartDate = '';
    let formatLabel = '';

    if (looksLikeIcsSchedule(trimmed)) {
      const ics = parseIcsSchedule(trimmed, this.settings.term, this.schedule.periods, this.settings.termStartDate);
      if (ics.items.length === 0) {
        return ics.warnings.length > 0 ? ics.warnings[0] : '未在 ICS 文件中解析出课程';
      }
      items = ics.items;
      inferredStartDate = ics.inferredTermStartDate;
      formatLabel = 'ICS';
    } else if (looksLikeWakeUpSchedule(trimmed)) {
      const wakeup = parseWakeUpSchedule(trimmed, this.settings.term, this.schedule.periods);
      if (wakeup.items.length === 0) {
        return wakeup.warnings.length > 0 ? wakeup.warnings[0] : '未在 WakeUp 文件中解析出课程';
      }
      items = wakeup.items;
      inferredStartDate = wakeup.termStartDate;
      if (shouldUpgradePeriods(this.schedule.items, this.schedule.periods, wakeup.items, wakeup.periods)) {
        nextPeriods = Timetable.normalizePeriods(wakeup.periods);
      }
      formatLabel = 'WakeUp';
    } else {
      try {
        items = ScheduleTextParser.parse(trimmed, this.schedule.periods);
      } catch (error) {
        return `课表文本解析失败：${this.errorMessage(error)}`;
      }
    }

    const outcome: ScheduleMergeOutcome = ScheduleMerge.merge(this.schedule.items, items, this.settings.term);
    if (outcome.error.length > 0) {
      return outcome.error;
    }
    const next = new ScheduleFile();
    next.schemaVersion = this.schedule.schemaVersion;
    next.periods = nextPeriods;
    next.overrides = this.schedule.overrides;
    next.timetables = this.schedule.timetables;
    next.activeTimetableId = this.schedule.activeTimetableId;
    next.periodSchedules = this.schedule.periodSchedules;
    next.items = outcome.items;
    try {
      await this.database.saveSchedule(next);
    } catch (error) {
      return `保存失败，未写入任何课程：${this.errorMessage(error)}`;
    }
    this.schedule = next;
    let inferredStartTextUpdated = false;
    if (this.settings.termStartDate.trim().length === 0 && inferredStartDate.length > 0) {
      const updatedSettings = AppSettings.from(this.settings);
      updatedSettings.termStartDate = inferredStartDate;
      this.settings = updatedSettings;
      this.database.saveSettings(updatedSettings).catch(() => {});
      this.goCurrentWeek();
      inferredStartTextUpdated = true;
    }
    if (this.settings.cloudSyncPeriodSchedules) {
      recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
      this.persistAndScheduleCloudSync();
    }
    if (inferredStartTextUpdated && this.settings.cloudSyncEnabled) {
      recordAppConfigUpsert(this.cloudSyncState, this.settings);
      this.persistAndScheduleCloudSync();
    }
    await this.refreshReminders();
    this.notify();
    const labelPart = formatLabel.length > 0 ? `（${formatLabel}）` : '';
    return `导入完成${labelPart}：${outcome.result.describe()}`;
  }

  exportScheduleIcs(): string {
    const items = Timetable.forWeek(this.schedule.items, 1, this.settings.term).length > 0
      ? this.schedule.items.filter((i: ScheduleItem) => this.settings.term === 0 || i.term === 0 || i.term === this.settings.term)
      : this.schedule.items;
    return exportIcsSchedule(
      items,
      this.schedule.periods,
      this.settings.termStartDate,
      this.schedule.overrides
    );
  }

  exportScheduleWakeUp(): string {
    const items = this.schedule.items.filter((i: ScheduleItem) =>
      this.settings.term === 0 || i.term === 0 || i.term === this.settings.term);
    return exportWakeUpSchedule(items, this.schedule.periods, this.settings.termStartDate);
  }

  exportScheduleCsv(): string {
    const items = this.schedule.items.filter((i: ScheduleItem) =>
      this.settings.term === 0 || i.term === 0 || i.term === this.settings.term);
    return ScheduleTextParser.exportCsv(items);
  }

  async savePeriods(list: PeriodSlot[], activeWeeks?: string, activeWeekdays?: string): Promise<string> {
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
    next.overrides = this.schedule.overrides;
    next.timetables = this.schedule.timetables;
    next.activeTimetableId = this.schedule.activeTimetableId;
    const nextProfiles = this.schedule.periodSchedules.map((p: PeriodScheduleProfile) => PeriodScheduleProfile.from(p));
    if (activeWeeks !== undefined || activeWeekdays !== undefined || nextProfiles.length > 0) {
      const primary = nextProfiles.length > 0 ? nextProfiles[0] : new PeriodScheduleProfile();
      primary.periods = candidate.map((slot: PeriodSlot) => PeriodSlot.from(slot));
      if (activeWeeks !== undefined) {
        primary.activeWeeks = activeWeeks.trim();
      }
      if (activeWeekdays !== undefined) {
        primary.activeWeekdays = activeWeekdays.trim();
      }
      if (nextProfiles.length === 0) {
        nextProfiles.push(primary);
      } else {
        nextProfiles[0] = primary;
      }
    }
    next.periodSchedules = nextProfiles;
    next.items = items;
    try {
      await this.database.saveSchedule(next);
    } catch (saveError) {
      return `保存失败：${this.errorMessage(saveError)}`;
    }
    this.schedule = next;
    if (this.settings.cloudSyncPeriodSchedules) {
      recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
      this.persistAndScheduleCloudSync();
    }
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
    if (next.jwUrl.length > 0 && !isValidJwUrl(next.jwUrl)) {
      return '教务系统地址格式无效，请填写 http:// 或 https:// 有效地址';
    }
    next.schoolOaUrl = next.schoolOaUrl.trim();
    if (next.schoolOaUrl.length > 0 && !isValidJwUrl(next.schoolOaUrl)) {
      return '学校门户地址格式无效，请填写 http:// 或 https:// 有效地址';
    }
    next.yktBaseUrl = normalizeYktBaseUrl(next.yktBaseUrl);
    next.portalUrl = migratePortalUrl(next.portalUrl);
    if (next.portalUrl.length > 0 && !next.portalUrl.startsWith('https://')) {
      return '信息门户地址必须以 https:// 开头';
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
    next.cloudPushExternalChannelType = normalizeCloudPushExternalChannelType(next.cloudPushExternalChannelType);
    next.cloudPushExternalChannelUrl = next.cloudPushExternalChannelUrl.trim();
    next.cloudPushExternalChannelToken = next.cloudPushExternalChannelToken.trim();
    next.updateSource = normalizeUpdateSource(next.updateSource);
    const prevTermStartDate = this.settings.termStartDate;
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      if (!this.settings.enableUtilityModule && this.selectedNav === 'utility') {
        this.selectedNav = 'myday';
      }
      if (!this.settings.enableJwAcademic && this.selectedNav === 'exams') {
        this.selectedNav = 'myday';
      }
      if (!this.settings.enableChaoxing && this.selectedNav === 'course') {
        this.selectedNav = 'myday';
      }
      if (this.settings.cloudSyncPeriodSchedules && next.termStartDate !== prevTermStartDate) {
        recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
        this.persistAndScheduleCloudSync();
      }
      if (this.settings.cloudSyncEnabled) {
        recordAppConfigUpsert(this.cloudSyncState, this.settings);
        this.persistAndScheduleCloudSync();
      }
      if (this.context) {
        applyAppColorMode(this.context, this.settings.themeModeIndex);
        applySystemBars(this.context, this.isDark()).catch(() => {});
      }
      this.reclassifyWaterCache(this.waterCache);
      if (applyRuntime) {
        this.backgroundSyncStatus = await BackgroundSyncService.configure(this.backgroundSyncIntervalMinutes());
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

  async applyCampusProfile(profile: string): Promise<string> {
    const normalized = profile === 'zcst' ? 'zcst' : 'general';
    const next = AppSettings.from(this.settings);
    next.campusProfile = normalized;
    const isZcst = normalized === 'zcst';
    next.enableUtilityModule = isZcst;
    next.enableZcstCampusServices = isZcst;
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      if (!isZcst && this.selectedNav === 'utility') {
        this.selectedNav = 'myday';
      }
      if (this.settings.cloudSyncEnabled) {
        recordAppConfigUpsert(this.cloudSyncState, this.settings);
        this.persistAndScheduleCloudSync();
      }
      this.notify();
      return '';
    } catch (error) {
      return `保存校园模式失败：${this.errorMessage(error)}`;
    }
  }

  async switchYktBaseUrl(nextUrl: string): Promise<string> {
    const trimmed = nextUrl.trim();
    if (!isValidYktBaseUrl(trimmed)) {
      return '雨课堂站点必须是有效的 https://*.yuketang.cn 地址';
    }
    const normalized = normalizeYktBaseUrl(trimmed);
    const current = normalizeYktBaseUrl(this.settings.yktBaseUrl);
    if (normalized === current) {
      if (this.settings.yktBaseUrl !== normalized) {
        const next = AppSettings.from(this.settings);
        next.yktBaseUrl = normalized;
        await this.database.saveSettings(next);
        this.settings = next;
        this.notify();
      }
      return '';
    }
    this.syncRunId++;
    this.isBusy = false;
    this.syncStage = '';
    this.releaseActiveSyncLock();
    this.yktSessionGeneration++;
    this.lastExpiredYktSessionId = '';
    this.yktLastAuthDiagnostic = '';
    const next = AppSettings.from(this.settings);
    next.yktBaseUrl = normalized;
    try {
      await this.database.saveSession('ykt', '');
      await this.setIdentityName('ykt', '');
      const nextCache = new SyncCache();
      nextCache.items = this.cache.items.slice();
      nextCache.courses = this.cache.courses.slice();
      nextCache.syncedAt = this.cache.syncedAt;
      nextCache.knownHomeworkIds = this.cache.knownHomeworkIds.slice();
      nextCache.courseSignatures = {};
      nextCache.courseFullSyncedAt = {};
      await this.database.saveCache(nextCache);
      await this.database.saveSettings(next);
      this.cache = nextCache;
      this.settings = next;
      if (this.syncWarning.indexOf('雨课堂') >= 0) {
        this.syncWarning = '';
      }
      if (this.settings.cloudSyncEnabled) {
        recordAppConfigUpsert(this.cloudSyncState, this.settings);
        this.persistAndScheduleCloudSync();
      }
      await this.syncCloudPushRegistration();
      this.notify();
      return '';
    } catch (error) {
      return `切换雨课堂站点失败：${this.errorMessage(error)}`;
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
    const refreshRequested = this.cloudPushTokenRefreshPending;
    this.pushTokenStatus = state.status;
    this.pushTokenMessage = state.message;
    if (state.token.length > 0) {
      this.pushTokenFull = state.token;
      this.pushTokenMasked = maskPushToken(state.token);
      if (refreshRequested) {
        this.cloudPushTokenRefreshPending = false;
      }
    } else if (state.status === PushTokenStatus.ERROR && refreshRequested) {
      this.cloudPushTokenRefreshPending = false;
      this.cloudPushStatus = state.message.length > 0 ? state.message : 'Push Token 自动续期失败';
    }
    this.notify();
    if (changed || (state.token.length > 0 && refreshRequested)) {
      this.database.savePushToken(state.token).then(() => {
        if (this.settings.cloudPushEnabled || refreshRequested) {
          return this.syncCloudPushRegistration();
        }
        return Promise.resolve();
      }).catch((error: Error) => {
        this.pushTokenMessage = `保存 Push Token 失败：${error.message}`;
        this.notify();
      });
    }
  }

  private cloudPushRegistration(): CloudPushRegistration {
    const registration = new CloudPushRegistration();
    const fallbackTerm = this.settings.term > 0 ? this.settings.term : 202601;
    registration.contractVersion = 3;
    registration.pushToken = this.pushTokenFull;
    registration.pushEnabled = this.settings.cloudPushEnabled;
    registration.pushCategory = normalizeCloudPushCategory(this.settings.cloudPushCategory);
    registration.pushProfile = normalizeCloudPushProfile(this.settings.cloudPushProfile);
    registration.enableSseNotifications = this.settings.cloudSyncEnabled && this.settings.cloudSyncOnNewItem;
    registration.term = fallbackTerm;
    registration.universityId = this.settings.universityId;
    registration.yktBaseUrl = normalizeYktBaseUrl(this.settings.yktBaseUrl);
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
    registration.reminders.courseLiveViewEnabled = this.settings.courseLiveViewEnabled;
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
    const channelType = normalizeCloudPushExternalChannelType(this.settings.cloudPushExternalChannelType);
    const channelUrl = this.settings.cloudPushExternalChannelUrl.trim();
    if (channelType.length > 0 && channelUrl.length > 0) {
      const channel = new CloudPushExternalChannel();
      channel.type = channelType;
      channel.url = channelUrl;
      channel.token = this.settings.cloudPushExternalChannelToken.trim();
      channel.name = `鸿蒙端 ${channelType}`;
      channel.enabled = true;
      registration.channels.push(channel);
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

  private currentCloudSyncScope(): CloudSyncScope {
    const scope = new CloudSyncScope();
    scope.manualTodos = this.settings.cloudSyncManualTodos;
    scope.periodSchedules = this.settings.cloudSyncPeriodSchedules;
    return scope;
  }

  private restartCloudSyncPeriodicTimer(): void {
    if (this.cloudSyncPeriodicTimer >= 0) {
      clearInterval(this.cloudSyncPeriodicTimer);
      this.cloudSyncPeriodicTimer = -1;
    }
    const intervalMin = this.settings.normalizedCloudSyncIntervalMinutes();
    if (!this.settings.cloudSyncEnabled || intervalMin <= 0 || this.cloudSyncToken.trim().length < 32) {
      return;
    }
    this.cloudSyncPeriodicTimer = setInterval(() => {
      if (!this.settings.cloudSyncEnabled || this.cloudSyncToken.trim().length < 32) {
        return;
      }
      this.syncCloud(true).catch(() => {});
    }, intervalMin * 60000);
  }

  private stopCloudSyncRealtimeListener(): void {
    if (this.cloudSyncReconnectTimer >= 0) {
      clearTimeout(this.cloudSyncReconnectTimer);
      this.cloudSyncReconnectTimer = -1;
    }
    if (this.cloudSyncEventStream !== null) {
      const handle = this.cloudSyncEventStream;
      this.cloudSyncEventStream = null;
      handle.close();
    }
    this.cloudSyncRealtimeConnected = false;
  }

  private restartCloudSyncRealtimeListener(): void {
    this.stopCloudSyncRealtimeListener();
    if (!this.settings.cloudSyncEnabled || !this.settings.cloudSyncOnNewItem ||
      this.cloudSyncToken.trim().length < 32) {
      this.updateCloudSyncIdleStatus();
      return;
    }
    this.cloudSyncReconnectAttempt = 0;
    this.connectCloudSyncRealtimeStream();
  }

  private connectCloudSyncRealtimeStream(): void {
    if (!this.settings.cloudSyncEnabled || !this.settings.cloudSyncOnNewItem ||
      this.cloudSyncToken.trim().length < 32) {
      return;
    }
    const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SYNC_URL;
    const token = this.cloudSyncToken.trim();
    const deviceId = this.settings.cloudSyncDeviceId.trim();
    if (deviceId.length === 0) {
      return;
    }

    let handle: CloudSyncEventStreamHandle | null = null;
    try {
      handle = CloudSyncService.openEventStream(
        url,
        token,
        deviceId,
        () => {
          if (this.cloudSyncEventStream !== handle) return;
          this.cloudSyncRealtimeConnected = true;
          this.cloudSyncReconnectAttempt = 0;
          this.updateCloudSyncIdleStatus();
          this.notify();
        },
        (eventName: string, payload: CloudSyncEventPayload) => {
          if (this.cloudSyncEventStream !== handle) return;
          if (eventName === 'connected') {
            if (payload.serverRev > this.cloudSyncState.cursorRev && payload.updatedBy !== deviceId) {
              this.syncCloud(true).catch(() => {});
            }
            this.pullCloudNotifications().catch(() => {});
          } else if (eventName === 'sync_update') {
            if (payload.serverRev > this.cloudSyncState.cursorRev && payload.updatedBy !== deviceId) {
              this.syncCloud(true).catch(() => {});
            }
          } else if (eventName === 'profile_update' || eventName === 'profile_updated') {
            if (payload.updatedBy !== deviceId) {
              this.applyRemoteCloudProfile(
                payload.displayName,
                payload.subtitle,
                payload.hasAvatar,
                payload.avatarUpdatedAt
              ).catch(() => {});
            }
          } else if (eventName === 'notification') {
            if (payload.notifications.length > 0) {
              const incoming: CloudNotificationItem[] = payload.notifications.map((entry): CloudNotificationItem => {
                const item = new CloudNotificationItem();
                item.seq = entry.seq;
                item.id = entry.id;
                item.kind = entry.kind;
                item.title = entry.title;
                item.body = entry.body;
                item.createdAt = entry.createdAt;
                item.sourceDeviceId = entry.sourceDeviceId;
                return item;
              });
              this.handleIncomingCloudNotifications(incoming).catch(() => {});
            } else {
              this.pullCloudNotifications().catch(() => {});
            }
          } else if (eventName === 'push_token_invalid') {
            if (payload.deviceId.length === 0 ||
              payload.deviceId === this.settings.cloudPushDeviceId ||
              payload.deviceId === this.settings.cloudSyncDeviceId) {
              this.cloudPushTokenRefreshPending = true;
              this.cloudPushStatus = '检测到 Push Token 失效，正在自动重新获取并续期…';
              this.notify();
              pushTokenHub.requestToken().catch(() => {});
            }
          }
        },
        () => {
          if (this.cloudSyncEventStream !== handle) return;
          this.cloudSyncEventStream = null;
          this.cloudSyncRealtimeConnected = false;
          this.updateCloudSyncIdleStatus();
          this.notify();
          this.scheduleCloudSyncRealtimeReconnect();
        }
      );
      this.cloudSyncEventStream = handle;
    } catch (_) {
      this.scheduleCloudSyncRealtimeReconnect();
    }
  }

  private scheduleCloudSyncRealtimeReconnect(): void {
    if (!this.settings.cloudSyncEnabled || !this.settings.cloudSyncOnNewItem ||
      this.cloudSyncToken.trim().length < 32) {
      return;
    }
    const backoffs: number[] = [2000, 5000, 15000, 30000];
    const delay = backoffs[Math.min(this.cloudSyncReconnectAttempt, backoffs.length - 1)];
    this.cloudSyncReconnectAttempt++;
    if (this.cloudSyncReconnectTimer >= 0) {
      clearTimeout(this.cloudSyncReconnectTimer);
    }
    this.cloudSyncReconnectTimer = setTimeout(() => {
      this.cloudSyncReconnectTimer = -1;
      this.connectCloudSyncRealtimeStream();
    }, delay);
  }

  private updateCloudSyncIdleStatus(): void {
    const pendingCount = Object.keys(this.cloudSyncState.pending).length;
    if (this.cloudSyncBusy) {
      this.cloudSyncStateLabel = '同步中…';
      this.cloudSyncStateTone = 'busy';
    } else if (!this.settings.cloudSyncEnabled) {
      this.cloudSyncStateLabel = '未启用';
      this.cloudSyncStateTone = 'idle';
      this.cloudSyncStatus = '未启用';
    } else if (this.cloudSyncToken.trim().length < 32) {
      this.cloudSyncStateLabel = '待配置';
      this.cloudSyncStateTone = 'error';
      this.cloudSyncStatus = '请填写同步 Token 并保存';
    } else if (this.cloudSyncLastFailed) {
      this.cloudSyncStateLabel = '同步异常';
      this.cloudSyncStateTone = 'error';
    } else if (pendingCount > 0) {
      this.cloudSyncStateLabel = `待推送 ${pendingCount} 条`;
      this.cloudSyncStateTone = 'pending';
    } else if (this.cloudSyncState.lastSyncedAtMs > 0) {
      this.cloudSyncStateLabel = '已同步';
      this.cloudSyncStateTone = 'ok';
    } else {
      this.cloudSyncStateLabel = '等待首次同步';
      this.cloudSyncStateTone = 'pending';
    }

    const parts: string[] = [];
    if (this.cloudSyncState.cursorRev > 0) {
      parts.push(`云端版本 #${this.cloudSyncState.cursorRev}`);
    }
    if (this.cloudSyncState.lastSyncedAtMs > 0) {
      const d = new Date(this.cloudSyncState.lastSyncedAtMs);
      const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
      const stamp = `${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
      parts.push(`上次 ${stamp}`);
    }
    const intervalMin = this.settings.normalizedCloudSyncIntervalMinutes();
    parts.push(intervalMin > 0 ? `定时 每 ${intervalMin} 分钟` : '定时 已关闭');
    if (this.settings.cloudSyncEnabled && this.settings.cloudSyncOnNewItem) {
      parts.push(this.cloudSyncRealtimeConnected ? '实时推送在线' : '实时推送重连中');
    }
    if (this.settings.cloudSyncDeviceId.trim().length > 0) {
      parts.push(`设备 ${this.settings.cloudSyncDeviceId}`);
    }
    this.cloudSyncMetaText = parts.join(' · ');

    const lastSyncLine = this.cloudSyncState.lastSyncedAtMs > 0
      ? (() => {
        const dt = new Date(this.cloudSyncState.lastSyncedAtMs);
        const p2 = (n: number): string => n < 10 ? `0${n}` : `${n}`;
        return `最近同步：${dt.getFullYear()}-${p2(dt.getMonth() + 1)}-${p2(dt.getDate())} ${p2(dt.getHours())}:${p2(dt.getMinutes())}:${p2(dt.getSeconds())}`;
      })()
      : '最近同步：尚未同步';
    const intervalLine = intervalMin > 0 ? `定期同步：每 ${intervalMin} 分钟` : '定期同步：已关闭';
    const realtimeTag = this.settings.cloudSyncOnNewItem
      ? (this.cloudSyncRealtimeConnected ? ' · 实时推送在线' : ' · 实时推送重连中')
      : '';
    if (!this.settings.cloudSyncEnabled) {
      this.cloudSyncTooltipText = '云同步：未启用\n请前往「设置 → 备份与关于」开启';
    } else if (this.cloudSyncBusy) {
      this.cloudSyncTooltipText = `云同步：正在同步…\n${lastSyncLine}`;
    } else if (this.cloudSyncToken.trim().length < 32) {
      this.cloudSyncTooltipText = '云同步：尚未配置 Token\n请前往「设置 → 备份与关于」完成配置';
    } else if (this.cloudSyncLastFailed) {
      this.cloudSyncTooltipText = `云同步：同步异常\n${lastSyncLine}\n${this.cloudSyncStatus}\n点击重试同步`;
    } else if (pendingCount > 0) {
      this.cloudSyncTooltipText = `云同步：待推送 ${pendingCount} 条变更（版本 #${this.cloudSyncState.cursorRev}）\n${lastSyncLine}\n${intervalLine}${realtimeTag} · 点击立即同步`;
    } else {
      this.cloudSyncTooltipText = `云同步：已同步（版本 #${this.cloudSyncState.cursorRev}）\n${lastSyncLine}\n${intervalLine}${realtimeTag} · 点击立即同步`;
    }
  }

  private enqueueCloudSyncFlag(bucket: string, targetId: string, enabled: boolean): void {
    if (!this.settings.cloudSyncManualTodos) {
      return;
    }
    recordLocalFlag(this.cloudSyncState, bucket, targetId, enabled);
    this.persistAndScheduleCloudSync();
  }

  private persistAndScheduleCloudSync(immediate: boolean = false): void {
    this.database.saveCloudSyncState(this.cloudSyncState).catch(() => {});
    this.updateCloudSyncIdleStatus();
    if (!this.settings.cloudSyncEnabled || this.cloudSyncToken.trim().length < 32) {
      return;
    }
    if (this.cloudSyncDebounceTimer >= 0) {
      clearTimeout(this.cloudSyncDebounceTimer);
    }
    const delayMs = immediate ? 350 : 2500;
    this.cloudSyncDebounceTimer = setTimeout(() => {
      this.cloudSyncDebounceTimer = -1;
      this.syncCloud(true).catch(() => {});
    }, delayMs);
  }

  async setCloudSyncEnabled(enabled: boolean): Promise<void> {
    this.settings.cloudSyncEnabled = enabled;
    this.cloudSyncLastFailed = false;
    if (!enabled && this.cloudSyncDebounceTimer >= 0) {
      clearTimeout(this.cloudSyncDebounceTimer);
      this.cloudSyncDebounceTimer = -1;
    }
    await this.database.saveSettings(this.settings);
    this.updateCloudSyncIdleStatus();
    this.restartCloudSyncPeriodicTimer();
    this.restartCloudSyncRealtimeListener();
    this.notify();
    if (enabled && this.cloudSyncToken.trim().length >= 32) {
      await this.syncCloud(true);
    }
  }

  async setCloudSyncInterval(minutes: number): Promise<void> {
    this.settings.cloudSyncIntervalMinutes = minutes <= 0 ? 0 : Math.max(1, Math.min(1440, Math.round(minutes)));
    await this.database.saveSettings(this.settings);
    this.updateCloudSyncIdleStatus();
    this.restartCloudSyncPeriodicTimer();
    this.notify();
  }

  async setCloudSyncScope(manualTodos: boolean, periodSchedules: boolean, onNewItem: boolean = this.settings.cloudSyncOnNewItem): Promise<void> {
    const enabledSchedule = !this.settings.cloudSyncPeriodSchedules && periodSchedules;
    const realtimeChanged = this.settings.cloudSyncOnNewItem !== onNewItem;
    this.settings.cloudSyncManualTodos = manualTodos;
    this.settings.cloudSyncPeriodSchedules = periodSchedules;
    this.settings.cloudSyncOnNewItem = onNewItem;
    await this.database.saveSettings(this.settings);
    if (realtimeChanged) {
      this.restartCloudSyncRealtimeListener();
      this.updateCloudSyncIdleStatus();
    }
    if (enabledSchedule && this.settings.cloudSyncEnabled) {
      recordScheduleUpsert(this.cloudSyncState, this.settings.termStartDate, this.schedule.periods, this.schedule);
      this.persistAndScheduleCloudSync();
    }
    this.notify();
  }

  async disconnectCloudSync(): Promise<string> {
    if (this.cloudSyncBusy) {
      return '正在云同步，请稍候';
    }
    this.cloudSyncToken = '';
    this.cloudSyncLastFailed = false;
    this.settings.cloudSyncEnabled = false;
    this.cloudSyncState = new CloudSyncLocalState();
    await this.database.saveCloudSyncToken('');
    await this.database.saveCloudSyncState(this.cloudSyncState);
    await this.database.saveSettings(this.settings);
    this.restartCloudSyncPeriodicTimer();
    this.stopCloudSyncRealtimeListener();
    this.updateCloudSyncIdleStatus();
    this.cloudSyncStatus = '已断开云同步';
    this.notify();
    return this.cloudSyncStatus;
  }

  async saveAndTestCloudSync(): Promise<string> {
    if (this.cloudSyncBusy) {
      return '正在云同步，请稍候';
    }
    this.cloudSyncBusy = true;
    this.cloudSyncLastFailed = false;
    this.cloudSyncStatus = '正在测试云同步连接…';
    this.updateCloudSyncIdleStatus();
    this.notify();
    try {
      const url = normalizeCloudSyncUrl(this.settings.cloudSyncUrl || DEFAULT_CLOUD_SYNC_URL);
      const token = this.cloudSyncToken.trim();
      if (token.length < 32) {
        this.cloudSyncLastFailed = true;
        this.cloudSyncStatus = '同步 Token 至少需要 32 个字符';
        return this.cloudSyncStatus;
      }
      const health = await CloudSyncService.checkHealth(url, token);
      this.settings.cloudSyncUrl = url;
      this.settings.cloudSyncEnabled = true;
      await this.database.saveSettings(this.settings);
      await this.database.saveCloudSyncToken(token);
      this.cloudSyncToken = token;
      this.restartCloudSyncPeriodicTimer();
      this.restartCloudSyncRealtimeListener();
      this.cloudSyncStatus = `连接成功（账号 ${health.userId} · 云端版本 #${health.serverRev}），正在同步…`;
      this.notify();
      this.cloudSyncBusy = false;
      return await this.syncCloud(false);
    } catch (error) {
      this.cloudSyncLastFailed = true;
      this.cloudSyncStatus = `连接失败：${this.errorMessage(error)}`;
      return this.cloudSyncStatus;
    } finally {
      this.cloudSyncBusy = false;
      this.updateCloudSyncIdleStatus();
      this.notify();
    }
  }

  async resetCloudSyncCursor(): Promise<string> {
    if (this.cloudSyncBusy) {
      return '正在云同步，请稍候';
    }
    this.cloudSyncState.cursorRev = 0;
    this.cloudSyncState.initialSeeded = false;
    this.cloudSyncState.recordRevs = {};
    for (const key of Object.keys(this.cloudSyncState.pending)) {
      this.cloudSyncState.pending[key].baseRev = 0;
    }
    await this.database.saveCloudSyncState(this.cloudSyncState);
    this.cloudSyncStatus = '已重置同步游标，正在重新全量合并…';
    this.updateCloudSyncIdleStatus();
    this.notify();
    return await this.syncCloud(false);
  }

  async copyCloudSyncPairingUri(): Promise<string> {
    try {
      const uri = buildCloudSyncPairingUri(this.settings.cloudSyncUrl || DEFAULT_CLOUD_SYNC_URL, this.cloudSyncToken);
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, uri);
      await pasteboard.getSystemPasteboard().setData(data);
      return '已复制云同步配对链接，可在 Windows / Android 端一键粘贴接入（切勿泄露给他人）';
    } catch (error) {
      return `复制配对链接失败：${this.errorMessage(error)}`;
    }
  }

  async importCloudSyncPairingUri(raw: string): Promise<string> {
    const parsed = parseCloudSyncPairingUri(raw);
    if (!parsed) {
      return '配对链接无效（应以 utodo-sync://v1? 开头）';
    }
    this.settings.cloudSyncUrl = parsed.url;
    this.cloudSyncToken = parsed.token;
    this.notify();
    return await this.saveAndTestCloudSync();
  }

  isCloudAccountSignedIn(): boolean {
    return this.cloudSyncToken.trim().length >= 32;
  }

  cloudAvatarUri(): string {
    const filesDir = this.context?.filesDir ?? this.appContext?.filesDir ?? '';
    if (filesDir.length === 0 || !isCloudAvatarPath(this.settings.cloudAvatarPath, filesDir)) {
      return '';
    }
    const key = `${filesDir}|${this.settings.cloudAvatarPath}|${this.settings.cloudAvatarUpdatedAt}`;
    if (key !== cachedCloudAvatarKey) {
      cachedCloudAvatarKey = key;
      try {
        cachedCloudAvatarUriValue = fileIo.accessSync(this.settings.cloudAvatarPath)
          ? fileUri.getUriFromPath(this.settings.cloudAvatarPath) : '';
      } catch (_) {
        cachedCloudAvatarUriValue = '';
      }
    }
    return cachedCloudAvatarUriValue;
  }

  async ensureCloudDeviceId(): Promise<string> {
    if (this.settings.cloudSyncDeviceId.trim().length === 0) {
      this.settings.cloudSyncDeviceId = createId('harmony-').substring(0, 24);
      await this.database.saveSettings(this.settings);
    }
    return this.settings.cloudSyncDeviceId.trim();
  }

  private async currentCloudDeviceIdentity(): Promise<CloudDeviceIdentity> {
    const deviceId = await this.ensureCloudDeviceId();
    const version = this.currentVersion.trim().length > 0 ? this.currentVersion.trim() : '1.9.0';
    return detectCloudDeviceIdentity(deviceId, this.settings.cloudAccountDeviceName, version);
  }

  private stopCloudPendingPoll(): void {
    if (this.cloudPendingPollTimer >= 0) {
      clearInterval(this.cloudPendingPollTimer);
      this.cloudPendingPollTimer = -1;
    }
  }

  private startCloudPendingPoll(): void {
    this.stopCloudPendingPoll();
    if (this.cloudPendingRegistration === null || this.isCloudAccountSignedIn()) {
      return;
    }
    this.checkPendingCloudRegistration(true).catch(() => {});
    this.cloudPendingPollTimer = setInterval(() => {
      if (this.cloudPendingRegistration === null || this.isCloudAccountSignedIn()) {
        this.stopCloudPendingPoll();
        return;
      }
      this.checkPendingCloudRegistration(true).catch(() => {});
    }, 15000);
  }

  private async completeCloudSignIn(
    url: string,
    token: string,
    userId: string,
    role: string,
    authType: string,
    deviceId: string,
    deviceName: string,
    displayName: string,
    subtitle: string,
    hasAvatar: boolean,
    avatarUpdatedAt: number
  ): Promise<void> {
    const next = AppSettings.from(this.settings);
    next.cloudSyncUrl = url;
    next.cloudSyncEnabled = true;
    if (deviceId.trim().length > 0) {
      next.cloudSyncDeviceId = deviceId.trim();
    }
    next.cloudAccountUserId = userId;
    next.cloudAccountRole = role;
    next.cloudAccountAuthType = authType;
    next.cloudAccountDeviceName = deviceName;
    if (next.cloudPushUrl.trim().length === 0) {
      next.cloudPushUrl = url;
    }
    if (displayName.trim().length > 0) {
      next.customUserName = displayName.trim();
    }
    if (subtitle.trim().length > 0) {
      next.customUserSubtitle = subtitle.trim();
    }
    await this.database.saveSettings(next);
    await this.database.saveCloudSyncToken(token);
    this.settings = next;
    this.cloudSyncToken = token;
    this.cloudSyncLastFailed = false;

    this.stopCloudPendingPoll();
    if (this.cloudPendingRegistration !== null) {
      this.cloudPendingRegistration = null;
      await this.database.saveCloudPendingRegistration(null);
    }

    this.updateCloudSyncIdleStatus();
    this.restartCloudSyncPeriodicTimer();
    this.restartCloudSyncRealtimeListener();
    this.notify();

    if (hasAvatar || avatarUpdatedAt > 0 || displayName.length === 0) {
      this.refreshCloudAvatar(true).catch(() => {});
    }
    if (displayName.length === 0) {
      this.refreshCloudAccountMe().catch(() => {});
    }
    this.syncCloud(true).catch(() => {});
    this.pullCloudNotifications().catch(() => {});
  }

  async loginCloudAccount(serverUrl: string, username: string, password: string): Promise<string> {
    if (this.cloudAccountBusy) {
      return '云账号操作正在进行';
    }
    this.cloudAccountBusy = true;
    this.cloudAccountStatus = '正在登录云账号…';
    this.notify();
    try {
      const url = normalizeCloudSyncUrl(serverUrl.trim().length > 0 ? serverUrl : DEFAULT_CLOUD_SERVER_URL);
      const identity = await this.currentCloudDeviceIdentity();
      const res: CloudLoginResult = await CloudAccountService.login(url, username, password, identity);
      if (res.token.trim().length < 32) {
        throw new Error('服务端未返回有效访问令牌');
      }
      await this.completeCloudSignIn(
        url,
        res.token.trim(),
        res.userId,
        res.role,
        res.authType || 'password',
        res.deviceId || identity.deviceId,
        res.deviceName || identity.deviceName,
        res.displayName,
        res.subtitle,
        res.hasAvatar,
        res.avatarUpdatedAt
      );
      this.cloudAccountStatus = `已登录云账号 ${res.displayName || res.userId}`;
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `登录失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async registerCloudAccount(
    serverUrl: string,
    username: string,
    password: string,
    displayName: string,
    note: string
  ): Promise<string> {
    if (this.cloudAccountBusy) {
      return '云账号操作正在进行';
    }
    this.cloudAccountBusy = true;
    this.cloudAccountStatus = '正在提交注册申请…';
    this.notify();
    try {
      const url = normalizeCloudSyncUrl(serverUrl.trim().length > 0 ? serverUrl : DEFAULT_CLOUD_SERVER_URL);
      const identity = await this.currentCloudDeviceIdentity();
      const res = await CloudAccountService.register(url, username, password, displayName, note, identity);
      if (res.status === 'active' && res.token.trim().length >= 32) {
        await this.completeCloudSignIn(
          url,
          res.token.trim(),
          res.userId,
          res.role,
          'password',
          res.deviceId || identity.deviceId,
          res.deviceName || identity.deviceName,
          displayName.trim() || username.trim(),
          '',
          false,
          0
        );
        this.cloudAccountStatus = `注册成功并已自动登录（${res.userId}）`;
        return this.cloudAccountStatus;
      }
      if (res.registrationTicket.trim().length === 0) {
        throw new Error(res.message.length > 0 ? res.message : '服务端未返回审批凭证');
      }
      const pending = new CloudPendingRegistration();
      pending.serverUrl = url;
      pending.username = username.trim();
      pending.deviceId = res.deviceId || identity.deviceId;
      pending.deviceName = res.deviceName || identity.deviceName;
      pending.registrationTicket = res.registrationTicket.trim();
      pending.createdAtMs = Date.now();
      await this.database.saveCloudPendingRegistration(pending);
      this.cloudPendingRegistration = pending;
      this.startCloudPendingPoll();
      this.cloudAccountStatus = res.message.length > 0 ? res.message : '已提交注册申请，等待管理员审批…';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `注册失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async checkPendingCloudRegistration(silent: boolean = false): Promise<string> {
    const pending = this.cloudPendingRegistration;
    if (pending === null || pending.registrationTicket.trim().length === 0) {
      this.stopCloudPendingPoll();
      return '';
    }
    if (!silent) {
      this.cloudAccountBusy = true;
      this.cloudAccountStatus = '正在查询审批状态…';
      this.notify();
    }
    try {
      const identity = detectCloudDeviceIdentity(
        pending.deviceId || await this.ensureCloudDeviceId(),
        pending.deviceName || this.settings.cloudAccountDeviceName,
        this.currentVersion.trim() || '1.9.0'
      );
      const claim = await CloudAccountService.claimRegistration(
        pending.serverUrl || DEFAULT_CLOUD_SERVER_URL,
        pending.registrationTicket,
        identity
      );
      if (claim.status === 'active' && claim.token.trim().length >= 32) {
        await this.completeCloudSignIn(
          pending.serverUrl || DEFAULT_CLOUD_SERVER_URL,
          claim.token.trim(),
          claim.userId,
          claim.role,
          'password',
          claim.deviceId || identity.deviceId,
          claim.deviceName || identity.deviceName,
          pending.username,
          '',
          false,
          0
        );
        this.cloudAccountStatus = '管理员已批准，已自动登录云账号';
        return this.cloudAccountStatus;
      }
      if (claim.status === 'rejected' || claim.status === 'expired') {
        this.stopCloudPendingPoll();
        this.cloudPendingRegistration = null;
        await this.database.saveCloudPendingRegistration(null);
        this.cloudAccountStatus = claim.message.length > 0
          ? claim.message
          : (claim.status === 'rejected' ? '注册申请已被管理员拒绝' : '注册申请已过期');
        return this.cloudAccountStatus;
      }
      if (!silent) {
        this.cloudAccountStatus = claim.message.length > 0 ? claim.message : '仍在等待管理员审批…';
      }
      return this.cloudAccountStatus;
    } catch (error) {
      if (!silent) {
        this.cloudAccountStatus = `查询审批失败：${this.errorMessage(error)}`;
      }
      return this.cloudAccountStatus;
    } finally {
      if (!silent) {
        this.cloudAccountBusy = false;
      }
      this.notify();
    }
  }

  async cancelPendingCloudRegistration(): Promise<void> {
    this.stopCloudPendingPoll();
    this.cloudPendingRegistration = null;
    await this.database.saveCloudPendingRegistration(null);
    this.cloudAccountStatus = '已取消待审批注册申请';
    this.notify();
  }

  async exchangeCloudPairCode(serverUrl: string, pairCode: string): Promise<string> {
    if (this.cloudAccountBusy) {
      return '云账号操作正在进行';
    }
    this.cloudAccountBusy = true;
    this.cloudAccountStatus = '正在使用配对码登录…';
    this.notify();
    try {
      const url = normalizeCloudSyncUrl(serverUrl.trim().length > 0 ? serverUrl : DEFAULT_CLOUD_SERVER_URL);
      const identity = await this.currentCloudDeviceIdentity();
      const res = await CloudAccountService.exchangePairCode(url, pairCode, identity);
      if (res.token.trim().length < 32) {
        throw new Error('服务端未返回有效访问令牌');
      }
      await this.completeCloudSignIn(
        url,
        res.token.trim(),
        res.userId,
        res.role,
        res.authType || 'pair_code',
        res.deviceId || identity.deviceId,
        res.deviceName || identity.deviceName,
        res.displayName,
        res.subtitle,
        res.hasAvatar,
        res.avatarUpdatedAt
      );
      this.cloudAccountStatus = `配对接入成功（${res.displayName || res.userId}）`;
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `配对码登录失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async generateCloudPairCode(): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      return '请先登录云账号';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      const res = await CloudAccountService.createPairCode(url, this.cloudSyncToken.trim(), deviceId);
      this.cloudPairCode = res.pairCode;
      this.cloudPairCodeExpiresAt = res.expiresAt > 0
        ? res.expiresAt : (Date.now() + res.expiresInSeconds * 1000);
      this.cloudAccountStatus = `已生成 5 分钟一次性配对码：${res.pairCode}`;
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `生成配对码失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async logoutCloudAccount(): Promise<string> {
    if (this.cloudAccountBusy) {
      return '云账号操作正在进行';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const token = this.cloudSyncToken.trim();
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = this.settings.cloudSyncDeviceId.trim();
      if (token.length >= 32) {
        try {
          await CloudAccountService.logout(url, token, deviceId);
        } catch (_) {
        }
      }
      await this.clearLocalCloudAvatarFile(false);
      const next = AppSettings.from(this.settings);
      next.cloudSyncEnabled = false;
      next.cloudAccountUserId = '';
      next.cloudAccountRole = '';
      next.cloudAccountAuthType = '';
      next.cloudAccountDeviceName = '';
      next.cloudAvatarPath = '';
      next.cloudAvatarEtag = '';
      next.cloudAvatarUpdatedAt = 0;
      await this.database.saveSettings(next);
      this.settings = next;

      this.cloudSyncToken = '';
      this.cloudSyncLastFailed = false;
      this.cloudSyncState = new CloudSyncLocalState();
      await this.database.saveCloudSyncToken('');
      await this.database.saveCloudSyncState(this.cloudSyncState);

      this.cloudAccountDevices = [];
      this.cloudPairCode = '';
      this.cloudPairCodeExpiresAt = 0;
      this.restartCloudSyncPeriodicTimer();
      this.stopCloudSyncRealtimeListener();
      this.updateCloudSyncIdleStatus();
      this.cloudAccountStatus = '已退出云账号并清理本机令牌';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `退出失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async changeCloudPassword(
    currentPassword: string,
    newPassword: string,
    revokeOtherSessions: boolean
  ): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      return '请先登录云账号';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      await CloudAccountService.changePassword(
        url,
        this.cloudSyncToken.trim(),
        deviceId,
        currentPassword,
        newPassword,
        revokeOtherSessions,
        this.settings.customUserName
      );
      this.cloudAccountStatus = revokeOtherSessions
        ? '密码已修改，其他设备会话已撤销'
        : '密码已修改';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `修改密码失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async refreshCloudAccountMe(): Promise<void> {
    if (!this.isCloudAccountSignedIn()) {
      return;
    }
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const identity = await this.currentCloudDeviceIdentity();
      const me = await CloudAccountService.getMe(url, this.cloudSyncToken.trim(), identity.deviceId, identity);
      let settingsChanged = false;
      const next = AppSettings.from(this.settings);
      if (me.userId.length > 0 && me.userId !== next.cloudAccountUserId) {
        next.cloudAccountUserId = me.userId;
        settingsChanged = true;
      }
      if (me.role !== next.cloudAccountRole) {
        next.cloudAccountRole = me.role;
        settingsChanged = true;
      }
      if (me.authType !== next.cloudAccountAuthType) {
        next.cloudAccountAuthType = me.authType;
        settingsChanged = true;
      }
      const serverDeviceName = me.device ? me.device.deviceName.trim() : '';
      const validServerDeviceName =
        serverDeviceName.length > 0 && serverDeviceName !== '未知设备' ? serverDeviceName : '';
      if (validServerDeviceName.length > 0) {
        if (validServerDeviceName !== next.cloudAccountDeviceName) {
          next.cloudAccountDeviceName = validServerDeviceName;
          settingsChanged = true;
        }
      } else if (next.cloudAccountDeviceName.trim().length === 0 || next.cloudAccountDeviceName.trim() === '未知设备') {
        if (identity.deviceName !== next.cloudAccountDeviceName) {
          next.cloudAccountDeviceName = identity.deviceName;
          settingsChanged = true;
        }
      }
      if (me.displayName.length > 0 && me.displayName !== next.customUserName) {
        next.customUserName = me.displayName;
        settingsChanged = true;
      }
      if (me.subtitle !== next.customUserSubtitle &&
        (me.subtitle.length > 0 || next.customUserSubtitle.length > 0)) {
        next.customUserSubtitle = me.subtitle;
        settingsChanged = true;
      }
      if (settingsChanged) {
        await this.database.saveSettings(next);
        this.settings = next;
        this.notify();
      }
      if (me.hasAvatar) {
        if (me.avatarUpdatedAt !== this.settings.cloudAvatarUpdatedAt || this.cloudAvatarUri().length === 0) {
          await this.refreshCloudAvatar(false);
        }
      } else if (this.settings.cloudAvatarPath.length > 0) {
        await this.clearLocalCloudAvatarFile(true);
      }
    } catch (_) {
    }
  }

  async loadCloudDevices(): Promise<void> {
    if (!this.isCloudAccountSignedIn()) {
      this.cloudAccountDevices = [];
      return;
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      this.cloudAccountDevices = await CloudAccountService.listDevices(url, this.cloudSyncToken.trim(), deviceId);
    } catch (error) {
      this.cloudAccountStatus = `获取设备列表失败：${this.errorMessage(error)}`;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async renameCloudDevice(targetDeviceId: string, newName: string): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      return '请先登录云账号';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const currentId = await this.ensureCloudDeviceId();
      const identity = await this.currentCloudDeviceIdentity();
      const updated = await CloudAccountService.renameDevice(
        url,
        this.cloudSyncToken.trim(),
        currentId,
        targetDeviceId,
        newName,
        identity.osInfo,
        identity.appVersion
      );
      if (targetDeviceId.trim().length === 0 || targetDeviceId.trim() === currentId) {
        this.settings.cloudAccountDeviceName = updated.deviceName || newName.trim();
        await this.database.saveSettings(this.settings);
      }
      await this.loadCloudDevices();
      this.cloudAccountStatus = `设备名称已更新为 ${updated.deviceName || newName.trim()}`;
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `重命名设备失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async revokeCloudDevice(targetDeviceId: string): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      return '请先登录云账号';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const currentId = await this.ensureCloudDeviceId();
      await CloudAccountService.revokeDevice(url, this.cloudSyncToken.trim(), currentId, targetDeviceId);
      this.cloudAccountDevices = this.cloudAccountDevices.filter((d: CloudDeviceItem) => d.deviceId !== targetDeviceId);
      this.cloudAccountStatus = '已踢出该设备并吊销其访问令牌';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `踢出设备失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async saveCloudProfile(displayName: string, subtitle: string): Promise<string> {
    const cleanName = displayName.trim();
    const cleanSub = subtitle.trim();
    const next = AppSettings.from(this.settings);
    next.customUserName = cleanName;
    next.customUserSubtitle = cleanSub;
    await this.database.saveSettings(next);
    this.settings = next;
    if (!this.isCloudAccountSignedIn()) {
      this.notify();
      return '本地个人资料已保存';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      const profile = await CloudAccountService.updateProfile(
        url, this.cloudSyncToken.trim(), deviceId, cleanName, cleanSub);
      const updated = AppSettings.from(this.settings);
      updated.customUserName = profile.displayName || cleanName;
      updated.customUserSubtitle = profile.subtitle;
      await this.database.saveSettings(updated);
      this.settings = updated;
      this.cloudAccountStatus = '个人资料已同步到云端';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `同步个人资料失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  private async saveLocalCloudAvatarBytes(bytes: Uint8Array, etag: string, updatedAt: number): Promise<void> {
    const filesDir = this.context?.filesDir ?? this.appContext?.filesDir ?? '';
    if (filesDir.length === 0) {
      throw new Error('应用文件目录尚未就绪');
    }
    const mime = detectAvatarMimeType(bytes);
    const ext = mime === 'image/png' ? 'png' : (mime === 'image/webp' ? 'webp' : 'jpg');
    const dest = `${filesDir}/cloud_avatar_${Date.now()}.${ext}`;
    const target = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
    try {
      const rawBuf = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
      fileIo.writeSync(target.fd, rawBuf);
    } finally {
      fileIo.closeSync(target);
    }
    const previous = this.settings.cloudAvatarPath;
    const next = AppSettings.from(this.settings);
    next.cloudAvatarPath = dest;
    next.cloudAvatarEtag = etag;
    next.cloudAvatarUpdatedAt = updatedAt > 0 ? Math.floor(updatedAt) : Date.now();
    await this.database.saveSettings(next);
    this.settings = next;
    cachedCloudAvatarKey = '';
    cachedCloudAvatarUriValue = '';
    if (previous !== dest && isCloudAvatarPath(previous, filesDir)) {
      try { fileIo.unlinkSync(previous); } catch (_) {}
    }
    this.notify();
  }

  private async clearLocalCloudAvatarFile(saveSettings: boolean): Promise<void> {
    const filesDir = this.context?.filesDir ?? this.appContext?.filesDir ?? '';
    const previous = this.settings.cloudAvatarPath;
    if (saveSettings) {
      const next = AppSettings.from(this.settings);
      next.cloudAvatarPath = '';
      next.cloudAvatarEtag = '';
      next.cloudAvatarUpdatedAt = 0;
      await this.database.saveSettings(next);
      this.settings = next;
    }
    cachedCloudAvatarKey = '';
    cachedCloudAvatarUriValue = '';
    if (filesDir.length > 0 && isCloudAvatarPath(previous, filesDir)) {
      try { fileIo.unlinkSync(previous); } catch (_) {}
    }
    this.notify();
  }

  async uploadCloudAvatarFromUri(uri: string): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      throw new Error('请先登录云账号后再上传头像');
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      let bytes: Uint8Array;
      try {
        const stat = fileIo.statSync(file.fd);
        if (stat.size <= 0) {
          throw new Error('头像文件为空');
        }
        if (stat.size > 256 * 1024) {
          throw new Error('头像文件不能超过 256 KB');
        }
        const buf = new ArrayBuffer(stat.size);
        const readLen = fileIo.readSync(file.fd, buf);
        bytes = new Uint8Array(buf, 0, readLen);
      } finally {
        fileIo.closeSync(file);
      }
      detectAvatarMimeType(bytes);
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      const profile = await CloudAccountService.uploadAvatar(url, this.cloudSyncToken.trim(), deviceId, bytes);
      await this.saveLocalCloudAvatarBytes(bytes, '', profile.avatarUpdatedAt || Date.now());
      this.refreshCloudAvatar(true).catch(() => {});
      this.cloudAccountStatus = '头像已上传并同步';
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  async refreshCloudAvatar(force: boolean = false): Promise<void> {
    if (!this.isCloudAccountSignedIn()) {
      return;
    }
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      const etag = (!force && this.cloudAvatarUri().length > 0) ? this.settings.cloudAvatarEtag : '';
      const dl = await CloudAccountService.downloadAvatar(url, this.cloudSyncToken.trim(), deviceId, etag);
      if (dl.status === 'not_modified') {
        return;
      }
      if (dl.status === 'missing') {
        if (this.settings.cloudAvatarPath.length > 0) {
          await this.clearLocalCloudAvatarFile(true);
        }
        return;
      }
      if (dl.status === 'ok' && dl.bytes !== null && dl.bytes.length > 0) {
        await this.saveLocalCloudAvatarBytes(dl.bytes, dl.etag, Date.now());
      }
    } catch (_) {
    }
  }

  async deleteCloudAvatar(): Promise<string> {
    if (!this.isCloudAccountSignedIn()) {
      await this.clearLocalCloudAvatarFile(true);
      return '已恢复默认头像';
    }
    this.cloudAccountBusy = true;
    this.notify();
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      await CloudAccountService.deleteAvatar(url, this.cloudSyncToken.trim(), deviceId);
      await this.clearLocalCloudAvatarFile(true);
      this.cloudAccountStatus = '已删除云端头像，恢复默认首字头像';
      return this.cloudAccountStatus;
    } catch (error) {
      this.cloudAccountStatus = `删除头像失败：${this.errorMessage(error)}`;
      return this.cloudAccountStatus;
    } finally {
      this.cloudAccountBusy = false;
      this.notify();
    }
  }

  private async applyRemoteCloudProfile(
    displayName: string,
    subtitle: string,
    hasAvatar: boolean,
    avatarUpdatedAt: number
  ): Promise<void> {
    const next = AppSettings.from(this.settings);
    let changed = false;
    if (displayName.trim().length > 0 && displayName.trim() !== next.customUserName) {
      next.customUserName = displayName.trim();
      changed = true;
    }
    if (subtitle !== next.customUserSubtitle) {
      next.customUserSubtitle = subtitle;
      changed = true;
    }
    if (changed) {
      await this.database.saveSettings(next);
      this.settings = next;
    }
    if (hasAvatar) {
      if (avatarUpdatedAt !== this.settings.cloudAvatarUpdatedAt || this.cloudAvatarUri().length === 0) {
        await this.refreshCloudAvatar(false);
      }
    } else if (this.settings.cloudAvatarPath.length > 0) {
      await this.clearLocalCloudAvatarFile(true);
    }
    this.notify();
  }

  private async handleIncomingCloudNotifications(
    items: CloudNotificationItem[],
    latestSeq?: number
  ): Promise<number> {
    const currentDeviceId = this.settings.cloudSyncDeviceId.trim();
    const unseen = collectUnseenNotifications(this.cloudNotificationState, items, latestSeq, currentDeviceId);
    if (unseen.length > 0 || (typeof latestSeq === 'number' && latestSeq > 0) || items.length > 0) {
      await this.database.saveCloudNotificationInboxState(this.cloudNotificationState).catch(() => {});
    }
    for (const item of unseen) {
      if (!shouldAcceptCloudNotification(item, currentDeviceId)) {
        continue;
      }
      await this.publishCloudLocalNotification(item);
    }
    return unseen.length;
  }

  async pullCloudNotifications(): Promise<number> {
    if (!this.isCloudAccountSignedIn()) {
      return 0;
    }
    try {
      const url = this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
      const deviceId = await this.ensureCloudDeviceId();
      const resp = await CloudAccountService.fetchNotifications(
        url,
        this.cloudSyncToken.trim(),
        deviceId,
        this.cloudNotificationState.lastSeq,
        50
      );
      return await this.handleIncomingCloudNotifications(resp.items, resp.latestSeq);
    } catch (_) {
      return 0;
    }
  }

  private async publishCloudLocalNotification(item: CloudNotificationItem): Promise<void> {
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        return;
      }
      const nid = item.seq > 0 ? (200000 + (item.seq % 100000)) : Math.floor(200000 + Math.random() * 100000);
      const request: notificationManager.NotificationRequest = {
        id: nid,
        notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: item.title.trim().length > 0 ? item.title.trim() : 'UniversityToDo 通知',
            text: item.body.trim().length > 0 ? item.body.trim() : '收到一条新的云端提醒'
          }
        }
      };
      await notificationManager.publish(request);
    } catch (_) {
    }
  }

  async updateCloudPushSettings(pushEnabled: boolean, pushCategory: string, pushProfile: string): Promise<string> {
    const next = AppSettings.from(this.settings);
    next.cloudPushCategory = normalizeCloudPushCategory(pushCategory);
    next.cloudPushProfile = normalizeCloudPushProfile(pushProfile);
    next.cloudPushExternalChannelType = normalizeCloudPushExternalChannelType(next.cloudPushExternalChannelType);
    next.cloudPushExternalChannelUrl = next.cloudPushExternalChannelUrl.trim();
    next.cloudPushExternalChannelToken = next.cloudPushExternalChannelToken.trim();
    next.updateSource = normalizeUpdateSource(next.updateSource);
    await this.database.saveSettings(next);
    this.settings = next;
    if (this.settings.cloudPushEnabled && this.cloudPushRegisteredUrl.length > 0 &&
      this.cloudPushApiKey.length >= 32 && this.settings.cloudPushDeviceId.length > 0) {
      this.cloudPushBusy = true;
      this.notify();
      try {
        const patch = new CloudPushDevicePatch();
        patch.pushEnabled = pushEnabled;
        patch.pushCategory = next.cloudPushCategory;
        patch.pushProfile = next.cloudPushProfile;
        patch.enableSseNotifications = this.settings.cloudSyncEnabled && this.settings.cloudSyncOnNewItem;
        if (next.cloudPushExternalChannelType.length > 0 && next.cloudPushExternalChannelUrl.length > 0) {
          const channel = new CloudPushExternalChannel();
          channel.type = next.cloudPushExternalChannelType;
          channel.url = next.cloudPushExternalChannelUrl;
          channel.token = next.cloudPushExternalChannelToken;
          channel.name = `鸿蒙端 ${next.cloudPushExternalChannelType}`;
          channel.enabled = true;
          patch.channels = [channel];
        } else {
          patch.channels = [];
        }
        await CloudPushService.patchDeviceSettings(
          this.cloudPushRegisteredUrl,
          this.settings.cloudPushDeviceId,
          this.cloudPushApiKey,
          patch
        );
        this.cloudPushStatus = pushEnabled ? '云端推送策略已更新' : '已暂停服务端对该设备的推送轮询';
        return this.cloudPushStatus;
      } catch (error) {
        this.cloudPushStatus = `更新设备推送策略失败：${this.errorMessage(error)}`;
        return this.cloudPushStatus;
      } finally {
        this.cloudPushBusy = false;
        this.notify();
      }
    }
    this.notify();
    return '推送策略已保存';
  }

  useCloudAccountForPush(): void {
    const url = (this.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL).trim();
    this.settings.cloudPushUrl = url;
    if (this.cloudSyncToken.trim().length >= 32) {
      this.cloudPushApiKey = this.cloudSyncToken.trim();
    }
    this.notify();
  }

  async syncCloud(silent: boolean = false): Promise<string> {
    if (!this.settings.cloudSyncEnabled) {
      if (!silent) {
        this.cloudSyncStatus = '请先启用并保存云同步';
        this.updateCloudSyncIdleStatus();
        this.notify();
      }
      return this.cloudSyncStatus;
    }
    const token = this.cloudSyncToken.trim();
    if (token.length < 32) {
      if (!silent) {
        this.cloudSyncStatus = '同步 Token 至少需要 32 个字符';
        this.updateCloudSyncIdleStatus();
        this.notify();
      }
      return this.cloudSyncStatus;
    }
    if (this.cloudSyncBusy) {
      return this.cloudSyncStatus;
    }
    this.cloudSyncBusy = true;
    this.cloudSyncLastFailed = false;
    let hasMorePending = false;
    this.updateCloudSyncIdleStatus();
    if (!silent) {
      this.cloudSyncStatus = '正在云同步…';
      this.notify();
    }
    try {
      const url = normalizeCloudSyncUrl(this.settings.cloudSyncUrl || DEFAULT_CLOUD_SYNC_URL);
      if (this.settings.cloudSyncDeviceId.trim().length === 0) {
        this.settings.cloudSyncDeviceId = createId('harmony-').substring(0, 24);
        await this.database.saveSettings(this.settings);
      }
      const scope = this.currentCloudSyncScope();
      if (!this.cloudSyncState.initialSeeded && this.cloudSyncState.cursorRev === 0) {
        seedInitialPending(this.cloudSyncState, this.manualTodos, this.localState,
          Date.now(), this.settings.termStartDate, this.schedule.periods, scope, this.schedule);
      }
      const built = buildSyncRequest(this.cloudSyncState, scope);
      const req = built[0];
      const sentTimestamps = built[1];
      const resp = await CloudSyncService.sync(url, token, this.settings.cloudSyncDeviceId, req);

      const nextManual = this.manualTodos.map((item: TodoItem) => TodoItem.from(item));
      const nextLocal = LocalState.from(this.localState);
      const outcome = applySyncResponse(this.cloudSyncState, sentTimestamps, resp, nextManual, nextLocal, Date.now(), scope);
      await this.database.saveCloudSyncState(this.cloudSyncState);

      if (outcome.manualTodosChanged) {
        await this.database.saveManualTodos(nextManual);
        this.manualTodos = nextManual;
      }
      if (outcome.localStateChanged) {
        await this.database.saveLocalState(nextLocal);
        this.localState = nextLocal;
      }
      let appConfigApplied = false;
      if (outcome.appConfigChanged && outcome.pulledAppConfig !== null) {
        const nextSettings = AppSettings.from(this.settings);
        if (applyAppConfigSnapshot(nextSettings, outcome.pulledAppConfig)) {
          await this.database.saveSettings(nextSettings);
          this.settings = nextSettings;
          if (this.context) {
            applyAppColorMode(this.context, this.settings.themeModeIndex);
            applySystemBars(this.context, this.isDark()).catch(() => {});
          }
          this.currentWeek = Math.max(1, Math.min(30, computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1));
          this.reclassifyWaterCache(this.waterCache);
          appConfigApplied = true;
        }
      }
      if (outcome.scheduleChanged) {
        const hasValidPulledPeriods = outcome.pulledPeriods !== null && outcome.pulledPeriods.length > 0 &&
          Timetable.validatePeriods(outcome.pulledPeriods).length === 0;
        const hasPulledPeriodSchedules = outcome.pulledPeriodSchedules !== null &&
          outcome.pulledPeriodSchedules.length > 0;
        if (hasValidPulledPeriods || outcome.remoteIncludedScheduleCourses ||
          outcome.pulledActiveTimetableId !== null || hasPulledPeriodSchedules) {
          const nextSchedule = new ScheduleFile();
          nextSchedule.schemaVersion = this.schedule.schemaVersion;
          nextSchedule.periods = hasValidPulledPeriods
            ? (outcome.pulledPeriods as PeriodSlot[])
            : this.schedule.periods;
          nextSchedule.periodSchedules = hasPulledPeriodSchedules
            ? (outcome.pulledPeriodSchedules as PeriodScheduleProfile[])
            : this.schedule.periodSchedules;
          if (outcome.remoteIncludedScheduleCourses) {
            const sourceItems = outcome.pulledScheduleItems !== null
              ? outcome.pulledScheduleItems
              : this.schedule.items;
            nextSchedule.items = sourceItems.map((item: ScheduleItem) => {
              const updated = ScheduleItem.from(item);
              const times = Timetable.resolveTime(updated, nextSchedule.periods);
              updated.startTime = times[0];
              updated.endTime = times[1];
              return updated;
            });
            nextSchedule.overrides = outcome.pulledScheduleOverrides !== null
              ? outcome.pulledScheduleOverrides
              : this.schedule.overrides;
            nextSchedule.timetables = outcome.pulledTimetables !== null
              ? outcome.pulledTimetables
              : this.schedule.timetables;
            nextSchedule.activeTimetableId = outcome.pulledActiveTimetableId !== null
              ? outcome.pulledActiveTimetableId
              : this.schedule.activeTimetableId;
          } else {
            nextSchedule.items = this.schedule.items.map((item: ScheduleItem) => {
              const updated = ScheduleItem.from(item);
              const times = Timetable.resolveTime(updated, nextSchedule.periods);
              updated.startTime = times[0];
              updated.endTime = times[1];
              return updated;
            });
            nextSchedule.overrides = this.schedule.overrides;
            nextSchedule.timetables = this.schedule.timetables;
            nextSchedule.activeTimetableId = outcome.pulledActiveTimetableId !== null
              ? outcome.pulledActiveTimetableId
              : this.schedule.activeTimetableId;
          }
          await this.database.saveSchedule(nextSchedule);
          this.schedule = nextSchedule;
        }
        if (outcome.pulledTermStartDate !== null && outcome.pulledTermStartDate !== this.settings.termStartDate) {
          this.settings.termStartDate = outcome.pulledTermStartDate;
          await this.database.saveSettings(this.settings);
          this.currentWeek = Math.max(1, Math.min(30, computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1));
        }
      }
      if (outcome.manualTodosChanged || outcome.localStateChanged || outcome.scheduleChanged || appConfigApplied) {
        this.rebuildTodos();
        await this.refreshReminders();
      }
      hasMorePending = Object.keys(this.cloudSyncState.pending).length > 0;
      this.cloudSyncStatus = outcome.message;
      return outcome.message;
    } catch (error) {
      this.cloudSyncLastFailed = true;
      this.cloudSyncStatus = `云同步失败：${this.errorMessage(error)}`;
      return this.cloudSyncStatus;
    } finally {
      this.cloudSyncBusy = false;
      this.updateCloudSyncIdleStatus();
      if (hasMorePending && this.settings.cloudSyncEnabled && this.cloudSyncToken.trim().length >= 32) {
        this.persistAndScheduleCloudSync();
      }
      this.notify();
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
    if (this.isCloudAccountSignedIn()) {
      this.pullCloudNotifications().catch(() => {});
    }
    const interval = this.settings.normalizedAutoRefreshMinutes();
    if (interval > 0 && !this.isBusy && this.hasAnySession() &&
      Date.now() - this.lastSyncAttemptAt >= interval * 60000) {
      await this.synchronize();
    }
    if (this.hasSession('jw') && this.jwKeepAliveState !== 'expired') {
      this.runJwKeepAlive(false).catch(() => {});
    }
    if (this.hasSession('water') && this.portalKeepAliveState !== 'expired') {
      this.runPortalKeepAlive(false).catch(() => {});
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
      this.statusMessage = '正在同步中';
      this.notify();
      return;
    }
    this.syncLock = lock;
    const runId = ++this.syncRunId;
    this.isBusy = true;
    this.lastSyncAttemptAt = Date.now();
    this.syncStage = '同步中…';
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
      this.statusMessage = '同步超时，已保留缓存';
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
    this.statusMessage = '已取消同步';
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
      const yktGen = this.yktSessionGeneration;
      const yktSessionId = cookieValue(yktCookie, 'sessionid');
      tasks.push((async (): Promise<void> => {
        try {
          const previous = this.remoteTodos.filter((item: TodoItem) => item.source() === TodoSource.Ykt);
          const ykt = await this.syncService.syncYkt(
            yktCookie,
            this.settings.term,
            this.settings.universityId,
            previous,
            this.cache.courseSignatures,
            this.cache.courseFullSyncedAt,
            this.settings.yktBaseUrl
          );
          if (!this.isCurrentRun(runId) || this.yktSessionGeneration !== yktGen) {
            return;
          }
          warnings.push(...ykt.warnings);
          if (this.settings.universityId <= 0 && ykt.detectedUniversityId > 0) {
            const updatedSettings = AppSettings.from(this.settings);
            updatedSettings.universityId = ykt.detectedUniversityId;
            this.settings = updatedSettings;
            this.database.saveSettings(updatedSettings).catch(() => {});
            if (this.settings.cloudSyncEnabled) {
              recordAppConfigUpsert(this.cloudSyncState, this.settings);
              this.persistAndScheduleCloudSync();
            }
          }
          if (ykt.canReplace) {
            items = items.filter((item: TodoItem) => item.source() !== TodoSource.Ykt).concat(ykt.items);
            nextSignatures = ykt.courseSignatures;
            nextFullSyncedAt = ykt.courseFullSyncedAt;
            synced = true;
          }
        } catch (error) {
          if (!this.isCurrentRun(runId) || this.yktSessionGeneration !== yktGen) {
            return;
          }
          await this.handleSyncError('ykt', error, warnings, yktGen, yktSessionId);
        }
      })());
    }
    if (this.settings.enableChaoxing && chaoxingCookie.length > 0) {
      tasks.push((async (): Promise<void> => {
        try {
          const timetableNames: string[] = this.schedule.items
            .filter((s: ScheduleItem) => s.term === 0 || s.term === this.settings.term)
            .map((s: ScheduleItem) => s.name);
          const chaoxing = await this.syncService.syncChaoxing(chaoxingCookie, this.courses, timetableNames);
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
    if (this.settings.enablePigai && pigaiCookie.length > 0) {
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
      this.syncStage = '正在同步…';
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
    this.syncStage = '保存中…';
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
    this.statusMessage = '';
    this.syncWarning = warnings.join('；');
    this.notify();
    this.showToast(warnings.length > 0 ? '同步完成，部分平台使用缓存' : '同步完成');
    if (this.settings.cloudSyncEnabled && this.cloudSyncToken.trim().length >= 32) {
      this.syncCloud(true).catch(() => {});
    }
  }

  private async handleSyncError(
    source: string,
    error: Object,
    warnings: string[],
    yktGen: number = -1,
    yktSessionId: string = ''
  ): Promise<void> {
    const label = this.platformLabel(source);
    const message = this.errorMessage(error);
    if (isAuthExpiredError(error)) {
      if (source === 'ykt') {
        if (yktGen >= 0 && yktGen !== this.yktSessionGeneration) {
          return;
        }
        try {
          await this.database.saveSession('ykt', '');
        } catch (_) {
        }
        this.lastExpiredYktSessionId = yktSessionId;
        this.yktLastAuthDiagnostic = error instanceof AuthExpiredError ? error.diagnosticDetail() : '';
        warnings.push('雨课堂服务端会话已失效（可能因服务端定期回收，或在其他浏览器/微信端重新登录被顶掉），请到 设置 → 账号 重新登录');
        return;
      }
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
    if (source === 'ykt') {
      await this.setIdentityName(source, credentials.account);
      await this.adoptYktSessionAndRefresh(cookie);
      return;
    }
    await this.adoptSession(source, cookie);
    await this.setIdentityName(source, credentials.account);
    await this.synchronize();
  }

  displayUserName(): string {
    const sessions: Record<string, boolean> = {};
    sessions['ykt'] = this.hasSession('ykt');
    sessions['chaoxing'] = this.hasSession('chaoxing');
    sessions['pigai'] = this.hasSession('pigai');
    return selectIdentityName(
      this.settings.customUserName,
      this.identityNames,
      sessions,
      this.isCloudAccountSignedIn() ? this.settings.cloudAccountUserId : ''
    );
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

  effectivePortalUrl(): string {
    if (this.settings.enableZcstCampusServices) {
      const portal = migratePortalUrl(this.settings.portalUrl);
      if (portal.length > 0) {
        return portal;
      }
      const schoolOa = this.settings.schoolOaUrl.trim();
      if (schoolOa.length > 0 && isValidJwUrl(schoolOa)) {
        return schoolOa;
      }
      return resolvePortalUrl(this.settings.portalUrl);
    }
    const schoolOa = this.settings.schoolOaUrl.trim();
    if (schoolOa.length > 0 && isValidJwUrl(schoolOa)) {
      return schoolOa;
    }
    return migratePortalUrl(this.settings.portalUrl);
  }

  async runJwKeepAlive(force: boolean = false): Promise<string> {
    if (!this.initialized || this.jwKeepAliveBusy) {
      return this.jwKeepAliveMessage;
    }
    const jwUrl = this.settings.jwUrl.trim();
    const jwCookie = this.database.getSession('jw');
    if (jwUrl.length === 0 || jwCookie.length === 0) {
      this.jwKeepAliveState = 'idle';
      this.jwKeepAliveMessage = '';
      return '';
    }
    if (!force) {
      if (this.jwKeepAliveState === 'expired') {
        return this.jwKeepAliveMessage;
      }
      if (this.lastJwKeepAliveAt > 0 && Date.now() - this.lastJwKeepAliveAt < KEEP_ALIVE_INTERVAL_MS) {
        return this.jwKeepAliveMessage;
      }
    }
    this.jwKeepAliveBusy = true;
    try {
      this.lastJwKeepAliveAt = Date.now();
      const result = await KeepAliveService.probeJwSession(jwUrl, jwCookie);
      if (result.outcome === 'alive' || result.outcome === 'refreshed') {
        this.jwKeepAliveState = 'active';
        this.jwKeepAliveMessage = result.message;
        if (result.cookieRotated && result.updatedCookie.length > 0) {
          await this.database.saveSession('jw', result.updatedCookie);
        }
      } else if (result.outcome === 'expired') {
        this.jwKeepAliveState = 'expired';
        this.jwKeepAliveMessage = result.message;
      } else if (result.outcome === 'transient_error') {
        this.jwKeepAliveState = 'error';
        this.jwKeepAliveMessage = result.message;
      }
      return this.jwKeepAliveMessage;
    } finally {
      this.jwKeepAliveBusy = false;
      this.notify();
    }
  }

  async runPortalKeepAlive(force: boolean = false): Promise<string> {
    if (!this.initialized || this.portalKeepAliveBusy) {
      return this.portalKeepAliveMessage;
    }
    const waterCookie = this.database.getSession('water');
    if (waterCookie.length === 0) {
      this.portalKeepAliveState = 'idle';
      this.portalKeepAliveMessage = '';
      return '';
    }
    if (!force) {
      if (this.portalKeepAliveState === 'expired') {
        return this.portalKeepAliveMessage;
      }
      if (this.lastPortalKeepAliveAt > 0 && Date.now() - this.lastPortalKeepAliveAt < KEEP_ALIVE_INTERVAL_MS) {
        return this.portalKeepAliveMessage;
      }
    }
    this.portalKeepAliveBusy = true;
    try {
      this.lastPortalKeepAliveAt = Date.now();
      const result = await KeepAliveService.probePortalSession(waterCookie);
      if (result.outcome === 'alive' || result.outcome === 'refreshed') {
        this.portalKeepAliveState = 'active';
        this.portalKeepAliveMessage = result.message;
        if (result.cookieRotated && result.updatedCookie.length > 0) {
          await this.database.saveSession('water', result.updatedCookie);
        }
      } else if (result.outcome === 'expired') {
        this.portalKeepAliveState = 'expired';
        this.portalKeepAliveMessage = result.message;
      } else if (result.outcome === 'transient_error') {
        this.portalKeepAliveState = 'error';
        this.portalKeepAliveMessage = result.message;
      }
      return this.portalKeepAliveMessage;
    } finally {
      this.portalKeepAliveBusy = false;
      this.notify();
    }
  }

  async adoptSession(source: string, cookie: string): Promise<void> {
    if (cookie.trim().length === 0) {
      return;
    }
    if (source === 'ykt') {
      const sid = cookieValue(cookie, 'sessionid');
      if (sid.length > 0 && sid === this.lastExpiredYktSessionId) {
        throw new Error('当前页面仍是已失效的旧雨课堂会话，请先完成扫码或重新登录');
      }
      this.yktSessionGeneration++;
      this.lastExpiredYktSessionId = '';
      this.yktLastAuthDiagnostic = '';
      if (this.syncWarning.indexOf('雨课堂') >= 0) {
        this.syncWarning = '';
      }
    }
    await this.database.saveSession(source, cookie.trim());
    if (source === 'jw') {
      this.jwKeepAliveState = 'active';
      this.jwKeepAliveMessage = '';
      this.lastJwKeepAliveAt = Date.now();
    } else if (source === 'water') {
      this.portalKeepAliveState = 'active';
      this.portalKeepAliveMessage = '';
      this.lastPortalKeepAliveAt = Date.now();
    }
    await this.syncCloudPushRegistration();
    this.notify();
  }

  async adoptYktSessionAndRefresh(cookie: string): Promise<void> {
    const sid = cookieValue(cookie, 'sessionid');
    if (sid.length === 0) {
      throw new Error('Cookie 中缺少有效登录字段，请完成登录或重新复制');
    }
    if (sid === this.lastExpiredYktSessionId) {
      throw new Error('当前页面仍是已失效的旧雨课堂会话，请先完成扫码或重新登录');
    }
    if (this.isBusy) {
      this.cancelSynchronize();
    }
    await this.adoptSession('ykt', cookie);
    await this.synchronize();
    if (this.backgroundSyncIntervalMinutes() > 0 && this.appContext) {
      BackgroundSyncService.configure(this.backgroundSyncIntervalMinutes()).then((status: string) => {
        this.backgroundSyncStatus = status;
        this.notify();
      }).catch(() => {});
    }
  }

  async logout(source: string): Promise<void> {
    if (source !== 'ykt' && source !== 'chaoxing' && source !== 'pigai' && source !== 'water' && source !== 'jw') {
      return;
    }
    if (source === 'jw') {
      try {
        await this.database.saveSession('jw', '');
        await this.setIdentityName('jw', '');
        this.jwKeepAliveState = 'idle';
        this.jwKeepAliveMessage = '';
        this.lastJwKeepAliveAt = 0;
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
        this.portalKeepAliveState = 'idle';
        this.portalKeepAliveMessage = '';
        this.lastPortalKeepAliveAt = 0;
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
    if (source === 'ykt') {
      this.yktSessionGeneration++;
      this.lastExpiredYktSessionId = '';
      this.yktLastAuthDiagnostic = '';
    }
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
      if (this.settings.cloudPushEnabled || this.settings.cloudSyncEnabled ||
        this.settings.cloudSyncDeviceId.trim().length > 0 ||
        this.settings.cloudAccountUserId.trim().length > 0 ||
        this.settings.cloudAvatarPath.trim().length > 0) {
        const sanitized = AppSettings.from(this.settings);
        sanitized.cloudPushEnabled = false;
        sanitized.cloudPushDeviceId = '';
        sanitized.cloudSyncEnabled = false;
        sanitized.cloudSyncDeviceId = '';
        sanitized.cloudAccountUserId = '';
        sanitized.cloudAccountRole = '';
        sanitized.cloudAccountAuthType = '';
        sanitized.cloudAccountDeviceName = '';
        sanitized.cloudAvatarPath = '';
        sanitized.cloudAvatarEtag = '';
        sanitized.cloudAvatarUpdatedAt = 0;
        await this.database.saveSettings(sanitized);
        this.settings = sanitized;
      }
      this.stopCloudPendingPoll();
      this.cloudPendingRegistration = null;
      await this.database.saveCloudPendingRegistration(null);
      this.cloudAccountDevices = [];
      this.cloudPairCode = '';
      this.cloudPairCodeExpiresAt = 0;
      cachedCloudAvatarKey = '';
      cachedCloudAvatarUriValue = '';
      if (this.cloudSyncDebounceTimer >= 0) {
        clearTimeout(this.cloudSyncDebounceTimer);
        this.cloudSyncDebounceTimer = -1;
      }
      this.cloudSyncState = new CloudSyncLocalState();
      await this.database.saveCloudSyncState(this.cloudSyncState);
      this.updateCloudSyncIdleStatus();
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
        (): Promise<string> => BackgroundSyncService.configure(this.backgroundSyncIntervalMinutes()),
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

  async openTodoSourceApp(source: TodoSource, fallbackUrl: string): Promise<string> {
    return await openSourceAppOrFallback(this.context, source, fallbackUrl);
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
