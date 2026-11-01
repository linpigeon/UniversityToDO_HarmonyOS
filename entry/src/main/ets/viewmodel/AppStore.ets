import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { AppDatabase, SyncCache } from '../data/AppDatabase';
import { AppSettings, contains, LocalState, setMarker } from '../model/AppSettings';
import { ClassSession, defaultPeriods, PeriodSlot, ScheduleFile, ScheduleItem } from '../model/Schedule';
import { CourseSummary } from '../model/Course';
import { ManualTodoDraft, normalizeTags, TodoItem, TodoKind, TodoPriority, TodoSource, TodoStatus } from '../model/TodoItem';
import { computeWeekNumber, createId, dateKey, parseLocalDateTime, startOfDay } from '../common/DateUtils';
import { Timetable } from '../service/Timetable';
import { SyncService } from '../service/SyncService';
import { ReminderService } from '../service/ReminderService';
import { parseSnapshot } from '../service/ZhengfangParser';
import { ScheduleMerge, ScheduleMergeOutcome } from '../service/ScheduleMerge';
import { TodoGrouping } from '../service/TodoGrouping';
import { CalendarReminderService } from '../service/CalendarReminderService';
import { LocalCalendarStore } from '../service/LocalCalendarStore';
import { BackgroundSyncService } from '../service/BackgroundSyncService';
import { pushTokenHub } from '../service/PushTokenHub';
import { maskPushToken, PushTokenState, PushTokenStatus } from '../service/PushTokenState';

const SYNC_TIMEOUT_MS: number = 120000;
const SYNC_TIMEOUT_SECONDS: number = 120;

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
    new NavigationItem('announcement', '公告', '雨课堂课程公告'),
    new NavigationItem('completed', '已完成', '服务端完成与本地勾选项'),
    new NavigationItem('all', '全部', '全部待办与公告')
  ];

  private database: AppDatabase = new AppDatabase();
  private syncService: SyncService = new SyncService();
  private reminderService: ReminderService = new ReminderService();
  private context: common.UIAbilityContext | null = null;
  private cache: SyncCache = new SyncCache();
  private manualTodos: TodoItem[] = [];
  private remoteTodos: TodoItem[] = [];
  private lastSyncAttemptAt: number = 0;
  private reminderDay: string = dateKey(new Date());

  settings: AppSettings = new AppSettings();
  localState: LocalState = new LocalState();
  schedule: ScheduleFile = new ScheduleFile();
  todos: TodoItem[] = [];
  courses: CourseSummary[] = [];
  selectedNav: string = 'myday';
  selectedItem: TodoItem | null = null;
  selectedCourse: CourseSummary | null = null;
  settingsOpen: boolean = false;
  initialized: boolean = false;
  isBusy: boolean = false;
  searchText: string = '';
  statusMessage: string = '';
  syncWarning: string = '';
  syncStage: string = '';
  revision: number = 0;
  lastSyncedAt: number = 0;
  currentWeek: number = 1;
  weekAnchor: Date = new Date();
  systemDark: boolean = false;
  notificationEnabled: boolean = false;
  notificationStatusChecked: boolean = false;
  calendarPermissionGranted: boolean = false;
  calendarPermissionChecked: boolean = false;
  calendarReminderActive: boolean = false;
  backgroundSyncStatus: string = '';
  pushTokenStatus: number = PushTokenStatus.IDLE;
  pushTokenMasked: string = '';
  pushTokenMessage: string = '';
  private pushTokenFull: string = '';
  private calendarService: CalendarReminderService | null = null;
  private syncRunId: number = 0;

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    await this.initializeInternal(context, false);
  }

  async initializeBackground(context: common.Context): Promise<void> {
    await this.initializeInternal(context, true);
  }

  private async initializeInternal(context: common.Context, background: boolean): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.calendarService = new CalendarReminderService(new LocalCalendarStore(context));
    this.refreshCalendarPermissionStatus();
    await this.database.initialize(context);
    this.settings = this.database.loadSettings();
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
    this.currentWeek = computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1;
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
      pushTokenHub.requestToken();
    }
    this.initialized = true;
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
  }

  private notify(): void {
    this.revision++;
  }

  isDark(): boolean {
    return this.settings.themeModeIndex === 1 || (this.settings.themeModeIndex === 2 && this.systemDark);
  }

  statusIsError(): boolean {
    return this.statusMessage.indexOf('失败') >= 0 || this.statusMessage.indexOf('超时') >= 0 ||
      this.statusMessage.indexOf('未完成') >= 0;
  }

  setSystemDark(value: boolean): void {
    if (this.systemDark !== value) {
      this.systemDark = value;
      this.notify();
    }
  }

  currentNavigation(): NavigationItem {
    return this.navigation.find((item: NavigationItem) => item.key === this.selectedNav) ?? this.navigation[0];
  }

  selectNavigation(key: string): void {
    this.selectedNav = key;
    this.selectedItem = null;
    this.selectedCourse = null;
    this.settingsOpen = false;
    this.searchText = '';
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
    return TodoGrouping.regroup(this.collectVisible(this.selectedNav, this.searchText.trim()), this.groupMode());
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
      const priority = right.priority - left.priority;
      return priority !== 0 ? priority : this.compareDue(left, right);
    }
    const due = this.compareDue(left, right);
    return due !== 0 ? due : right.priority - left.priority;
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
    return TodoGrouping.count(this.visibleTodos(), this.groupLabel(item), this.groupMode());
  }

  navCount(key: string): number {
    if (key === 'course') {
      return this.courses.filter((course: CourseSummary) => course.pendingCount > 0).length;
    }
    if (key === 'timetable') {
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
    return keyword.length > 0 ? `没有匹配“${keyword}”的事项` : '这里暂时没有事项，点“新建”添加一条吧';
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
    this.currentWeek = computeWeekNumber(new Date(), this.settings.termStartDate) ?? 1;
    this.weekAnchor = new Date();
    this.notify();
  }

  async toggleDone(item: TodoItem): Promise<void> {
    const next = LocalState.from(this.localState);
    const enabled = !this.isDone(item);
    if (item.kind === TodoKind.Announcement) {
      next.readAnnouncements = setMarker(next.readAnnouncements, item.id, enabled);
    } else {
      next.done = setMarker(next.done, item.id, enabled);
    }
    try {
      await this.database.saveLocalState(next);
      this.localState = next;
      await this.refreshReminders();
    } catch (error) {
      this.statusMessage = `保存失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async toggleStar(item: TodoItem): Promise<void> {
    const next = LocalState.from(this.localState);
    next.starred = setMarker(next.starred, item.id, !this.isStarred(item));
    try {
      await this.database.saveLocalState(next);
      this.localState = next;
    } catch (error) {
      this.statusMessage = `保存失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async toggleMyDay(item: TodoItem): Promise<void> {
    const next = LocalState.from(this.localState);
    next.inMyDay = setMarker(next.inMyDay, item.id, !this.isInMyDay(item));
    try {
      await this.database.saveLocalState(next);
      this.localState = next;
    } catch (error) {
      this.statusMessage = `保存失败：${this.errorMessage(error)}`;
    }
    this.notify();
  }

  async markAllRead(): Promise<void> {
    const next = LocalState.from(this.localState);
    const unread = this.todos.filter((item: TodoItem) => item.kind === TodoKind.Announcement && !this.isDone(item));
    for (const item of unread) {
      next.readAnnouncements = setMarker(next.readAnnouncements, item.id, true);
    }
    try {
      await this.database.saveLocalState(next);
      this.localState = next;
    } catch (error) {
      this.statusMessage = `保存失败：${this.errorMessage(error)}`;
    }
    this.notify();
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
    await this.refreshReminders();
    this.notify();
    return '';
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
    if (next.termStartDate.length > 0 && parseLocalDateTime(`${next.termStartDate} 00:00`) === null) {
      return '学期开始日期无效，请使用 YYYY-MM-DD';
    }
    if (!Timetable.isValidTime(next.overdueDigestTime)) {
      return '逾期摘要时间格式应为 HH:mm';
    }
    try {
      await this.database.saveSettings(next);
      this.settings = next;
      if (applyRuntime) {
        this.backgroundSyncStatus = await BackgroundSyncService.configure(next.normalizedAutoRefreshMinutes());
        this.goCurrentWeek();
        await this.refreshReminders();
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
    const warning = await this.reminderService.reschedule(this.todos, this.schedule, this.settings,
      this.localState.done, newHomework, this.calendarService);
    if (runId >= 0 && !this.isCurrentRun(runId)) {
      return '';
    }
    this.calendarReminderActive = this.reminderService.calendarFallbackUsed;
    if (warning.length > 0) {
      this.statusMessage = warning;
    } else if (this.calendarReminderActive) {
      this.statusMessage = '系统日历提醒已开启（设备未开放后台代理提醒）';
    } else if (this.statusMessage.startsWith('系统提醒未启用') || this.statusMessage.startsWith('提醒安排失败') ||
      this.statusMessage.startsWith('系统日历提醒已开启')) {
      this.statusMessage = '';
    }
    return warning;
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
      this.database.savePushToken(state.token).catch((error: Error) => {
        this.pushTokenMessage = `保存 Push Token 失败：${error.message}`;
        this.notify();
      });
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

  refreshCalendarPermissionStatus(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId = info.appInfo.accessTokenId;
      const manager = abilityAccessCtrl.createAtManager();
      this.calendarPermissionGranted =
        manager.checkAccessTokenSync(tokenId, 'ohos.permission.READ_CALENDAR') === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED &&
          manager.checkAccessTokenSync(tokenId, 'ohos.permission.WRITE_CALENDAR') === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      this.calendarPermissionChecked = true;
    } catch (error) {
      this.calendarPermissionChecked = false;
    }
    this.notify();
  }

  async enableCalendarReminders(): Promise<string> {
    if (this.context === null) {
      return '应用尚未就绪，请稍后重试';
    }
    const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
    try {
      const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(this.context, permissions);
      const granted = result.authResults.length > 0 && result.authResults.every((value: number) => value === 0);
      this.refreshCalendarPermissionStatus();
      if (!granted || !this.calendarPermissionGranted) {
        return '未获得日历权限，可点击“打开日历权限设置”手动开启';
      }
    } catch (error) {
      const code = (error as BusinessError).code;
      return `请求日历权限失败（${typeof code === 'number' ? code : '未知'}）：` +
        `${(error as BusinessError).message ?? ''}`;
    }
    return this.calendarReminderResult();
  }

  async openCalendarPermissionSettings(): Promise<string> {
    if (this.context === null) {
      return '应用尚未就绪，请稍后重试';
    }
    const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
    try {
      await abilityAccessCtrl.createAtManager().requestPermissionOnSetting(this.context, permissions);
    } catch (error) {
      const code = (error as BusinessError).code;
      return `打开日历权限设置失败（${typeof code === 'number' ? code : '未知'}）：` +
        `${(error as BusinessError).message ?? ''}`;
    }
    this.refreshCalendarPermissionStatus();
    if (!this.calendarPermissionGranted) {
      return '日历权限仍未开启，请稍后重试';
    }
    return this.calendarReminderResult();
  }

  private async calendarReminderResult(): Promise<string> {
    const warning = await this.refreshReminders();
    if (warning.length > 0) {
      return `日历权限已开启，但${warning}`;
    }
    return this.calendarReminderActive ? '系统日历提醒已开启（设备未开放后台代理提醒）' : '日历权限已开启，代理提醒可用';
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
    const interval = this.settings.normalizedAutoRefreshMinutes();
    if (interval > 0 && !this.isBusy && this.hasAnySession() &&
      Date.now() - this.lastSyncAttemptAt >= interval * 60000) {
      await this.synchronize();
    }
  }

  async synchronize(): Promise<void> {
    if (this.isBusy) {
      return;
    }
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
    }
  }

  private isCurrentRun(runId: number): boolean {
    return this.syncRunId === runId;
  }

  private async runSync(runId: number): Promise<void> {
    const warnings: string[] = [];
    let items = this.remoteTodos.slice();
    let nextCourses = this.courses;
    let synced = false;
    const yktCookie = this.database.getSession('ykt');
    if (yktCookie.length > 0) {
      if (!this.isCurrentRun(runId)) {
        return;
      }
      this.syncStage = '正在同步雨课堂…';
      this.notify();
      try {
        const ykt = await this.syncService.syncYkt(yktCookie, this.settings.term, this.settings.universityId);
        if (!this.isCurrentRun(runId)) {
          return;
        }
        warnings.push(...ykt.warnings);
        if (ykt.warnings.length === 0) {
          items = items.filter((item: TodoItem) => item.source() !== TodoSource.Ykt).concat(ykt.items);
          synced = true;
        } else {
          warnings.push('雨课堂数据不完整，已保留上次缓存');
        }
      } catch (error) {
        if (!this.isCurrentRun(runId)) {
          return;
        }
        warnings.push(`雨课堂：${this.errorMessage(error)}`);
      }
    }
    const chaoxingCookie = this.database.getSession('chaoxing');
    if (chaoxingCookie.length > 0) {
      if (!this.isCurrentRun(runId)) {
        return;
      }
      this.syncStage = '正在同步学习通…';
      this.notify();
      try {
        const chaoxing = await this.syncService.syncChaoxing(chaoxingCookie, this.courses);
        if (!this.isCurrentRun(runId)) {
          return;
        }
        warnings.push(...chaoxing.warnings);
        if (chaoxing.warnings.length === 0) {
          items = items.filter((item: TodoItem) => item.source() !== TodoSource.Chaoxing).concat(chaoxing.items);
          nextCourses = chaoxing.courses;
          synced = true;
        } else {
          warnings.push('学习通数据不完整，已保留上次缓存');
        }
      } catch (error) {
        if (!this.isCurrentRun(runId)) {
          return;
        }
        warnings.push(`学习通：${this.errorMessage(error)}`);
      }
    }
    const pigaiCookie = this.database.getSession('pigai');
    if (pigaiCookie.length > 0) {
      if (!this.isCurrentRun(runId)) {
        return;
      }
      this.syncStage = '正在同步批改网…';
      this.notify();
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
        warnings.push(`批改网：${this.errorMessage(error)}`);
      }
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

  hasSession(source: string): boolean {
    return this.database.getSession(source).length > 0;
  }

  hasAnySession(): boolean {
    return this.hasSession('ykt') || this.hasSession('chaoxing') || this.hasSession('pigai');
  }

  async adoptSession(source: string, cookie: string): Promise<void> {
    if (cookie.trim().length === 0) {
      return;
    }
    await this.database.saveSession(source, cookie.trim());
    this.notify();
  }

  async logout(source: string): Promise<void> {
    try {
      await this.database.saveSession(source, '');
    } catch (error) {
      this.statusMessage = `退出失败：${this.errorMessage(error)}`;
    }
    this.notify();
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
