import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { curves, LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  accentSoftBg,
  borderHairline,
  overduePrimary,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import { clearSourceCookies, yktSiteTitle } from './AccountLoginView';
import {
  DEFAULT_YKT_BASE_URL,
  isValidJwUrl,
  normalizeYktBaseUrl,
  YKT_BASE_URL_PRESETS,
  YktBaseUrlPreset
} from '../model/AppSettings';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';
import { LegalDocKind, LegalDocumentView } from './LegalDocumentView';
import { academicYearOptions, parseTermDate, termDateText } from '../service/AcademicPicker';
import { CloudDeviceItem, DEFAULT_CLOUD_SERVER_URL, detectCloudDeviceIdentity } from '../service/CloudAccountService';
import { normalizeCloudPushCategory } from '../service/CloudPushService';
import { DEFAULT_PORTAL_URL, migratePortalUrl } from '../service/CookieJar';

@Component
export struct SettingsView {
  @ObjectLink store: AppStore;
  onBack: () => void = () => {};
  onLogin: (source: string) => void = () => {};
  onOpenPortal: () => void = () => {};
  onTutorial: () => void = () => {};

  @Link @Watch('onActiveSectionChanged') activeSection: string;
  @State private message: string = '';
  @State private notificationMessage: string = '';
  @State private pushMessage: string = '';
  @State private cloudSyncMessage: string = '';
  @State private cloudSyncPairingInput: string = '';
  @State private watchMessage: string = '';
  @State private liveViewHint: string = '';
  @State private wallpaperTransparencyDraft: number = 0;
  @State private dueSoonText: string = '60';
  @State private backupBusy: boolean = false;
  @State private keepAliveBusy: boolean = false;
  @State private confirmLogoutSource: string = '';
  @State private cloudPushConfirmVisible: boolean = false;
  @State private cloudAuthMode: string = 'login';
  @State private cloudServerUrlInput: string = DEFAULT_CLOUD_SERVER_URL;
  @State private cloudUsernameInput: string = '';
  @State private cloudPasswordInput: string = '';
  @State private cloudDisplayNameInput: string = '';
  @State private cloudRegisterNoteInput: string = '';
  @State private cloudPairCodeInput: string = '';
  @State private cloudAccountMessage: string = '';
  @State private cloudDevicesExpanded: boolean = false;
  @State private cloudRenameInput: string = '';
  @State private cloudPasswordPanelExpanded: boolean = false;
  @State private cloudCurrentPwdInput: string = '';
  @State private cloudNewPwdInput: string = '';
  @State private cloudRevokeOthers: boolean = true;
  @State private cloudPushPollingActive: boolean = true;
  @State private yktBaseUrlInput: string = DEFAULT_YKT_BASE_URL;
  @State private yktSwitchBusy: boolean = false;
  @State private yktSiteMessage: string = '';
  @Link legalDocVisible: boolean;
  @State private legalDocKind: LegalDocKind = 'agreement';

  private openLegalDoc(kind: LegalDocKind): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.legalDocKind = kind;
      this.legalDocVisible = true;
    });
  }

  private closeLegalDoc(): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.legalDocVisible = false;
    });
  }

  aboutToAppear(): void {
    this.wallpaperTransparencyDraft = this.store.settings.wallpaperTransparency;
    this.dueSoonText = `${this.store.settings.dueSoonMinutes}`;
    this.cloudServerUrlInput = this.store.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL;
    this.cloudRenameInput = this.store.settings.cloudAccountDeviceName || '';
    this.yktBaseUrlInput = normalizeYktBaseUrl(this.store.settings.yktBaseUrl);
    this.store.refreshNotificationStatus();
  }

  private onActiveSectionChanged(): void {
    this.message = '';
    if (this.activeSection.length === 0) {
      this.confirmLogoutSource = '';
      this.cloudPushConfirmVisible = false;
      this.legalDocVisible = false;
      this.cloudSyncPairingInput = '';
      this.cloudSyncMessage = '';
      this.cloudPasswordInput = '';
      this.cloudCurrentPwdInput = '';
      this.cloudNewPwdInput = '';
      this.cloudAccountMessage = '';
    }
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private textColor(): string {
    return textPrimary(this.dark());
  }

  private subTextColor(): string {
    return textSecondary(this.dark());
  }

  private hintTextColor(): string {
    return textTertiary(this.dark());
  }

  private cardBackground(): string {
    return cardBg(this.dark(), this.immersive());
  }

  private cardMat(): uiMaterial.Material | undefined {
    return cardMaterial(this.dark(), this.immersive());
  }

  private inputBackground(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private softButtonBg(): string {
    return softAccentGlassBg(this.dark(), this.immersive());
  }

  private softButtonFg(): string {
    return this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft;
  }

  private appVersionLabel(): string {
    return this.store.currentVersion
      ? `HarmonyOS 原生版 · v${this.store.currentVersion}`
      : 'HarmonyOS 原生版 · v1.7';
  }

  private themeLabel(): string {
    const labels = ['浅色', '深色', '跟随系统'];
    return labels[this.store.settings.themeModeIndex] ?? '跟随系统';
  }

  private termLabel(): string {
    if (this.store.settings.term <= 0) {
      return '自动识别学期';
    }
    const year = Math.floor(this.store.settings.term / 100);
    const sem = Math.max(1, Math.min(3, this.store.settings.term % 100));
    return `${year}–${year + 1} 第${sem}学期`;
  }

  private syncIntervalLabel(): string {
    const mins = this.store.settings.autoRefreshMinutes;
    return mins > 0 ? `每 ${mins} 分钟同步` : '自动同步已关闭';
  }

  private accountsSummary(): string {
    return `已连接 ${this.store.connectedPlatformCount()}/5 个平台 · ${this.store.displayUserName()}`;
  }

  private appearanceSummary(): string {
    const glass = this.store.settings.immersiveGlassEnabled ? '沉浸光感开' : '沉浸光感关';
    const wp = this.store.wallpaperUri().length > 0 ? ' · 已设壁纸' : '';
    return `${this.themeLabel()} · ${glass}${wp}`;
  }

  private academicSummary(): string {
    return `${this.syncIntervalLabel()} · ${this.termLabel()}`;
  }

  private remindersSummary(): string {
    const live = this.store.settings.courseLiveViewEnabled ? '实况窗开' : '实况窗关';
    const cloud = this.store.settings.cloudPushEnabled ? '云推送已启用' : '云推送未启用';
    return `${live} · ${cloud}`;
  }

  private aboutSummary(): string {
    const syncText = this.store.settings.cloudSyncEnabled
      ? `云同步：${this.store.cloudSyncStateLabel}`
      : '云同步未启用';
    return `${syncText} · ${this.appVersionLabel()}`;
  }

  private cloudSyncDotColor(): string {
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

  @Builder
  cloudSyncIntervalChip(label: string, minutes: number) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.store.settings.normalizedCloudSyncIntervalMinutes() === minutes
          ? Color.White : this.softButtonFg())
    }
    .height(32)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.store.settings.normalizedCloudSyncIntervalMinutes() === minutes
      ? accentFill(this.dark()) : this.softButtonBg())
    .enabled(!this.store.cloudSyncBusy)
    .onClick(() => {
      this.store.setCloudSyncInterval(minutes).catch(() => {});
    })
  }

  private sectionTitleText(): string {
    switch (this.activeSection) {
      case 'accounts':
        return '平台账号与资料';
      case 'appearance':
        return '外观与光感';
      case 'academic':
        return '学期与同步';
      case 'reminders':
        return '提醒与云推送';
      case 'watch':
        return '穿戴设备';
      case 'about':
        return '备份与关于';
      default:
        return '设置';
    }
  }

  private openSection(section: string): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.activeSection = section;
      this.message = '';
      this.confirmLogoutSource = '';
      this.cloudPushConfirmVisible = false;
      this.dueSoonText = `${this.store.settings.dueSoonMinutes}`;
      this.wallpaperTransparencyDraft = this.store.settings.wallpaperTransparency;
      this.yktBaseUrlInput = normalizeYktBaseUrl(this.store.settings.yktBaseUrl);
      this.yktSiteMessage = '';
    });
    if (section === 'reminders') {
      this.store.refreshNotificationStatus();
    }
  }

  private handleBackAction(): void {
    if (this.legalDocVisible) {
      this.closeLegalDoc();
      return;
    }
    if (this.activeSection.length > 0) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
        this.activeSection = '';
        this.message = '';
        this.confirmLogoutSource = '';
        this.cloudPushConfirmVisible = false;
      });
      return;
    }
    this.onBack();
  }

  private platformAccentFg(source: string): string {
    const isDark = this.dark();
    switch (source) {
      case 'ykt':
        return isDark ? TodoColors.yktFgDark : TodoColors.yktFg;
      case 'chaoxing':
        return isDark ? TodoColors.chaoxingFgDark : TodoColors.chaoxingFg;
      case 'pigai':
        return isDark ? TodoColors.pigaiFgDark : TodoColors.pigaiFg;
      case 'jw':
        return isDark ? TodoColors.yktFgDark : TodoColors.yktFg;
      default:
        return isDark ? TodoColors.waterDark : TodoColors.water;
    }
  }

  private platformAccentBg(source: string): string {
    const isDark = this.dark();
    switch (source) {
      case 'ykt':
        return isDark ? TodoColors.yktBgDark : TodoColors.yktBg;
      case 'chaoxing':
        return isDark ? TodoColors.chaoxingBgDark : TodoColors.chaoxingBg;
      case 'pigai':
        return isDark ? TodoColors.pigaiBgDark : TodoColors.pigaiBg;
      case 'jw':
        return isDark ? TodoColors.yktBgDark : TodoColors.yktBg;
      default:
        return isDark ? TodoColors.waterSoftDark : TodoColors.waterSoft;
    }
  }

  private async chooseCloudAvatar(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['图片|.png,.jpg,.jpeg,.webp'];
      const documentPicker = new picker.DocumentViewPicker(getContext(this) as common.UIAbilityContext);
      const uris = await documentPicker.select(options);
      if (uris.length === 0) return;
      const msg = await this.store.uploadCloudAvatarFromUri(uris[0]);
      this.cloudAccountMessage = msg;
      this.store.showToast('头像已更新');
    } catch (error) {
      this.cloudAccountMessage = `上传头像失败：${(error as Error).message}`;
    }
  }

  @Builder
  cloudPushCategoryChip(label: string, category: string) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(normalizeCloudPushCategory(this.store.settings.cloudPushCategory) === category
          ? Color.White : this.softButtonFg())
    }
    .height(32)
    .padding({ left: 12, right: 12 })
    .backgroundColor(normalizeCloudPushCategory(this.store.settings.cloudPushCategory) === category
      ? accentFill(this.dark()) : this.softButtonBg())
    .enabled(!this.store.cloudPushBusy)
    .onClick(() => {
      this.store.settings.cloudPushCategory = category;
    })
  }

  private async chooseWallpaper(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['图片|.jpg,.jpeg,.png,.webp'];
      const documentPicker = new picker.DocumentViewPicker(getContext(this) as common.UIAbilityContext);
      const uris = await documentPicker.select(options);
      if (uris.length === 0) return;
      await this.store.chooseWallpaper(uris[0]);
      this.message = '';
      this.store.showToast('壁纸已保存');
    } catch (error) {
      this.message = `选择壁纸失败：${(error as Error).message}`;
    }
  }

  private chooseTermStart(): void {
    const selected = parseTermDate(this.store.settings.termStartDate) ?? new Date();
    DatePickerDialog.show({
      selected: selected,
      onAccept: (value: DatePickerResult) => {
        const year = value.year ?? selected.getFullYear();
        const month = value.month ?? selected.getMonth();
        const day = value.day ?? selected.getDate();
        const text = termDateText(year, month, day);
        if (!text || new Date(year, month, day).getDay() !== 1) {
          this.message = '';
          this.store.showToast('请选择学期第一周的星期一');
          return;
        }
        this.store.settings.termStartDate = text;
        this.saveSettings();
      }
    });
  }

  private async checkForUpdates(): Promise<void> {
    const source = await this.store.checkUpdates();
    if (!source) return;
    AlertDialog.show({
      title: '发现新版本',
      message: source === 'market' ? '应用市场发现新版本，是否前往更新？' :
        `${this.store.updateMessage}。是否在后台下载并打开系统安装界面？`,
      primaryButton: { value: '稍后', action: () => {} },
      secondaryButton: { value: '更新', action: () => { this.store.installUpdate(); } }
    });
  }

  private pushStatusText(): string {
    if (this.store.pushTokenStatus === 1) {
      return 'Push 状态：正在获取…';
    }
    if (this.store.pushTokenStatus === 2 && this.store.pushTokenMasked.length > 0) {
      return 'Push 状态：已就绪';
    }
    if (this.store.pushTokenStatus === 3) {
      return 'Push 状态：获取失败';
    }
    return 'Push 状态：未连接';
  }

  private refreshPush(): void {
    this.pushMessage = '正在刷新 Push Token…';
    this.store.refreshPushToken().then(() => {
      this.pushMessage = '';
    }).catch((error: Error) => {
      this.pushMessage = `刷新 Push Token 失败：${error.message}`;
    });
  }

  private copyPush(): void {
    this.store.copyPushToken().then((message: string) => {
      this.pushMessage = message;
    }).catch((error: Error) => {
      this.pushMessage = `复制 Push Token 失败：${error.message}`;
    });
  }

  private enableCloudPush(): void {
    this.cloudPushConfirmVisible = false;
    this.store.enableCloudPush().then((message: string) => {
      this.pushMessage = message;
    }).catch((error: Error) => {
      this.pushMessage = `启用云推送失败：${error.message}`;
    });
  }

  private disableCloudPush(): void {
    this.cloudPushConfirmVisible = false;
    this.store.disableCloudPush().then((message: string) => {
      this.pushMessage = message;
    }).catch((error: Error) => {
      this.pushMessage = `停用云推送失败：${error.message}`;
    });
  }

  private pollCloudPush(): void {
    this.store.pollCloudPush().then((message: string) => {
      this.pushMessage = message;
    }).catch((error: Error) => {
      this.pushMessage = `云端检查失败：${error.message}`;
    });
  }

  private synchronizeWatch(): void {
    this.watchMessage = '正在保存配置并连接 GT6…';
    this.store.updateSettings().then((message: string) => {
      if (message.length > 0) {
        this.watchMessage = message;
        return;
      }
      this.store.syncWatch().then((result: string) => {
        this.watchMessage = result;
      }).catch((error: Error) => {
        this.watchMessage = `同步失败：${error.message}`;
      });
    }).catch((error: Error) => {
      this.watchMessage = `保存配置失败：${error.message}`;
    });
  }

  private requestNotifications(): void {
    this.notificationMessage = '正在请求通知授权…';
    this.store.enableNotifications().then((message: string) => {
      this.notificationMessage = message;
    }).catch((error: Error) => {
      this.notificationMessage = `开启通知失败：${error.message}`;
    });
  }

  private openNotificationSettings(): void {
    this.notificationMessage = '正在打开系统通知设置…';
    this.store.openNotificationSettingsPage().then((message: string) => {
      this.notificationMessage = message;
      this.store.refreshNotificationStatus();
    }).catch((error: Error) => {
      this.notificationMessage = `打开通知设置失败：${error.message}`;
    });
  }

  private validateDueSoonMinutes(): boolean {
    const trimmed = this.dueSoonText.trim();
    const parsed = Number(trimmed);
    if (trimmed.length === 0 || !Number.isFinite(parsed) || Math.round(parsed) < 5 || Math.round(parsed) > 1440) {
      this.message = '截止提醒提前量需为 5–1440 分钟';
      return false;
    }
    const normalized = Math.round(parsed);
    this.store.settings.dueSoonMinutes = normalized;
    this.dueSoonText = `${normalized}`;
    return true;
  }

  private saveSettings(toastText: string = ''): void {
    if (this.activeSection === 'reminders' && !this.validateDueSoonMinutes()) {
      return;
    }
    if (this.activeSection === 'appearance') {
      this.store.settings.wallpaperTransparency = this.wallpaperTransparencyDraft;
    }
    this.store.updateSettings().then((message: string) => {
      if (message.length > 0) {
        this.message = message;
      } else {
        this.message = '';
        this.store.showToast(toastText.length > 0 ? toastText : '设置已保存');
      }
    }).catch((error: Error) => {
      this.message = `保存设置失败：${error.message}`;
    });
  }

  private openPortal(): void {
    if (this.store.settings.enableZcstCampusServices) {
      const migrated = migratePortalUrl(this.store.settings.portalUrl);
      if (migrated.length > 0 && !migrated.startsWith('https://')) {
        this.message = '';
        this.store.showToast('请先填写 https:// 信息门户地址');
        return;
      }
      this.store.settings.portalUrl = migrated;
    } else {
      const oaUrl = this.store.settings.schoolOaUrl.trim();
      if (oaUrl.length === 0 || !isValidJwUrl(oaUrl)) {
        this.message = '';
        this.store.showToast('请先填写有效的学校门户地址（http:// 或 https://）');
        return;
      }
      this.store.settings.schoolOaUrl = oaUrl;
    }
    this.store.updateSettings(false).then((err: string) => {
      if (err.length > 0) {
        this.message = err;
        return;
      }
      this.message = '';
      this.onOpenPortal();
    }).catch((error: Error) => {
      this.message = `保存信息门户地址失败：${error.message}`;
    });
  }

  private applyYktBaseUrl(rawUrl: string): void {
    if (this.yktSwitchBusy) {
      return;
    }
    const prevUrl = normalizeYktBaseUrl(this.store.settings.yktBaseUrl);
    this.yktSwitchBusy = true;
    this.yktSiteMessage = '';
    this.store.switchYktBaseUrl(rawUrl).then((err: string) => {
      if (err.length > 0) {
        this.yktSiteMessage = err;
        return;
      }
      const nextUrl = normalizeYktBaseUrl(this.store.settings.yktBaseUrl);
      this.yktBaseUrlInput = nextUrl;
      if (prevUrl !== nextUrl) {
        clearSourceCookies('ykt', prevUrl);
        clearSourceCookies('ykt', nextUrl);
        this.yktSiteMessage = `已切换为${yktSiteTitle(nextUrl)}，请重新登录雨课堂`;
      } else {
        this.yktSiteMessage = `当前站点：${yktSiteTitle(nextUrl)}`;
      }
      this.store.showToast('雨课堂站点已应用');
    }).catch((error: Error) => {
      this.yktSiteMessage = `切换站点失败：${error.message}`;
    }).finally(() => {
      this.yktSwitchBusy = false;
    });
  }

  private yktUniversityLabel(): string {
    return this.store.settings.universityId > 0
      ? `高校 ID：${this.store.settings.universityId}`
      : '高校 ID：自动识别';
  }

  private termSelectYearOptions(): SelectOption[] {
    const base: SelectOption[] = [{ value: '自动识别' }];
    return base.concat(academicYearOptions());
  }

  private termYearSelectedIndex(): number {
    if (this.store.settings.term <= 0) {
      return 0;
    }
    const year = Math.floor(this.store.settings.term / 100);
    return Math.max(1, Math.min(101, 2101 - year));
  }

  private probeKeepAlive(source: string): void {
    if (this.keepAliveBusy) {
      return;
    }
    this.keepAliveBusy = true;
    const task = source === 'jw'
      ? this.store.runJwKeepAlive(true)
      : this.store.runPortalKeepAlive(true);
    task.then((msg: string) => {
      if (msg.length > 0) {
        this.store.showToast(msg);
      }
    }).catch(() => {
    }).finally(() => {
      this.keepAliveBusy = false;
    });
  }

  private goToJwImport(): void {
    const url = this.store.settings.jwUrl.trim();
    if (url.length === 0 || !isValidJwUrl(url)) {
      this.message = '';
      this.store.showToast('请先填写有效的教务地址（http:// 或 https://）');
      return;
    }
    this.store.updateSettings().then((err: string) => {
      if (err.length > 0) {
        this.message = err;
        return;
      }
      this.message = '';
      this.store.selectNavigation('timetable');
      this.store.showToast('请在课表页点击“导入”登录教务');
    }).catch((error: Error) => {
      this.message = `保存教务地址失败：${error.message}`;
    });
  }

  @Builder
  hubGroupLabel(label: string) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.hintTextColor())
      .padding({ left: 6, top: 6, bottom: 4 })
      .width('100%')
  }

  @Builder
  hubRow(section: string, title: string, subtitle: string, icon: Resource) {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(icon)
          .fontSize(19)
          .fontColor([accentPrimary(this.dark())])
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(accentSoftBg(this.dark()))

      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(subtitle)
          .fontSize(12)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 12, right: 16, top: 10, bottom: 10 })
    .onClick(() => this.openSection(section))
  }

  @Builder
  cardHeading(title: string, subtitle: string = '') {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor())
        .width('100%')
      if (subtitle.length > 0) {
        Text(subtitle)
          .fontSize(12)
          .fontColor(this.subTextColor())
          .lineHeight(18)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  softActionButton(label: string, enabled: boolean, action: () => void) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.softButtonFg())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(42)
    .backgroundColor(this.softButtonBg())
    .enabled(enabled)
    .opacity(enabled ? 1 : 0.55)
    .onClick(action)
  }

  @Builder
  presetChip(label: string, active: boolean, onTap: () => void) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(12)
        .fontWeight(active ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(active ? accentPrimary(this.dark()) : this.subTextColor())
        .padding({ left: 14, right: 14 })
    }
    .height(36)
    .backgroundColor(active ? accentSoftBg(this.dark()) : this.inputBackground())
    .margin({ right: 8, bottom: 8 })
    .onClick(onTap)
  }

  @Builder
  platformStatusCapsule(connected: boolean) {
    Row({ space: 5 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(connected ? successPrimary(this.dark()) : this.hintTextColor())
      Text(connected ? '已连接' : '未登录')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(connected ? successPrimary(this.dark()) : this.hintTextColor())
    }
    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
    .borderRadius(12)
    .backgroundColor(connected
      ? (this.dark() ? TodoColors.successSoftDark : TodoColors.successSoft)
      : this.inputBackground())
  }

  @Builder
  logoutButton(source: string, displayName: string) {
    Button({ type: ButtonType.Capsule }) {
      Text(this.confirmLogoutSource === source ? '确认退出？' : '退出')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.confirmLogoutSource === source ? overduePrimary(this.dark()) : this.softButtonFg())
    }
    .layoutWeight(1)
    .height(40)
    .backgroundColor(this.confirmLogoutSource === source
      ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
      : this.softButtonBg())
    .onClick(() => {
      if (this.confirmLogoutSource !== source) {
        this.confirmLogoutSource = source;
        return;
      }
      this.confirmLogoutSource = '';
      if (source === 'ykt') {
        clearSourceCookies('ykt', this.store.settings.yktBaseUrl);
      } else if (source !== 'jw') {
        clearSourceCookies(source);
      }
      this.store.logout(source).then(() => {
        this.store.showToast(`已退出${displayName}`);
      });
    })
  }

  @Builder
  accountCard(source: string, name: string, description: string, badge: string) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Column() {
          Text(badge)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.platformAccentFg(source))
        }
        .width(36)
        .height(36)
        .borderRadius(11)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.platformAccentBg(source))

        Column({ space: 3 }) {
          Text(name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(description)
            .fontSize(11)
            .fontColor(this.hintTextColor())
          if (this.store.hasCredential(source)) {
            Text('已存账密')
              .fontSize(10)
              .fontColor(this.hintTextColor())
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.platformStatusCapsule(this.store.hasSession(source))
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (source === 'ykt') {
        Text(`雨课堂站点 · ${this.yktUniversityLabel()}`)
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(YKT_BASE_URL_PRESETS, (preset: YktBaseUrlPreset) => {
            this.presetChip(
              preset.label,
              normalizeYktBaseUrl(this.store.settings.yktBaseUrl) === preset.url,
              () => this.applyYktBaseUrl(preset.url)
            )
          }, (preset: YktBaseUrlPreset) => preset.url)
        }
        .width('100%')
        Row({ space: 8 }) {
          TextInput({ text: this.yktBaseUrlInput, placeholder: 'https://changjiang.yuketang.cn' })
            .fontColor(this.textColor())
            .placeholderColor(this.hintTextColor())
            .backgroundColor(this.inputBackground())
            .borderRadius(16)
            .fontSize(12)
            .height(40)
            .layoutWeight(1)
            .enabled(!this.yktSwitchBusy)
            .onChange((value: string) => this.yktBaseUrlInput = value)
          Button({ type: ButtonType.Capsule }) {
            Text(this.yktSwitchBusy ? '应用中…' : '应用站点')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(40)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.softButtonBg())
          .enabled(!this.yktSwitchBusy)
          .onClick(() => this.applyYktBaseUrl(this.yktBaseUrlInput))
        }
        .width('100%')
        if (this.yktSiteMessage.length > 0) {
          Text(this.yktSiteMessage)
            .fontSize(11)
            .fontColor(this.yktSiteMessage.indexOf('必须') >= 0 || this.yktSiteMessage.indexOf('失败') >= 0
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(17)
            .width('100%')
        }
      }

      if (source === 'jw') {
        TextInput({ text: this.store.settings.jwUrl, placeholder: 'https://jw.example.edu.cn/' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .onChange((value: string) => this.store.settings.jwUrl = value)
        if (this.store.jwKeepAliveMessage.length > 0) {
          Text(this.store.jwKeepAliveMessage)
            .fontSize(11)
            .fontColor(this.store.jwKeepAliveState === 'expired' || this.store.jwKeepAliveState === 'error'
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .width('100%')
        }
      }

      if (source === 'water') {
        Text('信息门户地址（留空默认）')
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .lineHeight(17)
          .width('100%')
        TextInput({ text: this.store.settings.portalUrl, placeholder: DEFAULT_PORTAL_URL })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .onChange((value: string) => this.store.settings.portalUrl = value)
        if (this.store.portalKeepAliveMessage.length > 0) {
          Text(this.store.portalKeepAliveMessage)
            .fontSize(11)
            .fontColor(this.store.portalKeepAliveState === 'expired' || this.store.portalKeepAliveState === 'error'
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .width('100%')
        }
        Row({ space: 8 }) {
          Button({ type: ButtonType.Capsule }) {
            Text('打开信息门户')
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .layoutWeight(1)
          .height(34)
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.openPortal())
          if (this.store.hasSession('water')) {
            Button({ type: ButtonType.Capsule }) {
              Text(this.keepAliveBusy ? '检测中…' : '立即检测保活')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.softButtonFg())
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .backgroundColor(this.softButtonBg())
            .enabled(!this.keepAliveBusy)
            .onClick(() => this.probeKeepAlive('water'))
          }
        }
        .width('100%')
      }

      Row({ space: 10 }) {
        if (source === 'ykt') {
        Text(`雨课堂站点 · ${this.yktUniversityLabel()}`)
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(YKT_BASE_URL_PRESETS, (preset: YktBaseUrlPreset) => {
            this.presetChip(
              preset.label,
              normalizeYktBaseUrl(this.store.settings.yktBaseUrl) === preset.url,
              () => this.applyYktBaseUrl(preset.url)
            )
          }, (preset: YktBaseUrlPreset) => preset.url)
        }
        .width('100%')
        Row({ space: 8 }) {
          TextInput({ text: this.yktBaseUrlInput, placeholder: 'https://changjiang.yuketang.cn' })
            .fontColor(this.textColor())
            .placeholderColor(this.hintTextColor())
            .backgroundColor(this.inputBackground())
            .borderRadius(16)
            .fontSize(12)
            .height(40)
            .layoutWeight(1)
            .enabled(!this.yktSwitchBusy)
            .onChange((value: string) => this.yktBaseUrlInput = value)
          Button({ type: ButtonType.Capsule }) {
            Text(this.yktSwitchBusy ? '应用中…' : '应用站点')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(40)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.softButtonBg())
          .enabled(!this.yktSwitchBusy)
          .onClick(() => this.applyYktBaseUrl(this.yktBaseUrlInput))
        }
        .width('100%')
        if (this.yktSiteMessage.length > 0) {
          Text(this.yktSiteMessage)
            .fontSize(11)
            .fontColor(this.yktSiteMessage.indexOf('必须') >= 0 || this.yktSiteMessage.indexOf('失败') >= 0
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(17)
            .width('100%')
        }
      }

      if (source === 'jw') {
          Button({ type: ButtonType.Capsule }) {
            Text(this.store.hasSession('jw') ? '前往课表刷新' : '配置并去课表导入')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .layoutWeight(1)
          .height(40)
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.goToJwImport())
          if (this.store.hasSession('jw')) {
            Button({ type: ButtonType.Capsule }) {
              Text(this.keepAliveBusy ? '检测中…' : '立即检测保活')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.softButtonFg())
            }
            .height(40)
            .padding({ left: 12, right: 12 })
            .backgroundColor(this.softButtonBg())
            .enabled(!this.keepAliveBusy)
            .onClick(() => this.probeKeepAlive('jw'))
          }
        } else {
          Button({ type: ButtonType.Capsule }) {
            Text(this.store.hasSession(source) ? '重新登录' : '登录')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.hasSession(source) ? this.softButtonFg() : Color.White)
          }
          .layoutWeight(1)
          .height(40)
          .backgroundColor(this.store.hasSession(source) ? this.softButtonBg() : accentFill(this.dark()))
          .onClick(() => {
            this.confirmLogoutSource = '';
            this.onLogin(source);
          })
        }

        if (this.store.hasSession(source)) {
          this.logoutButton(source, name)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .backgroundColor(this.cardBackground())
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .systemMaterial(this.cardMat())
  }

  @Builder
  hubContent() {
    Column({ space: 14 }) {
      Column({ space: 4 }) {
        this.hubGroupLabel('账号')
        Column() {
          this.hubRow('accounts', '平台账号与资料', this.accountsSummary(), $r('sys.symbol.book_pages'))
        }
        .width('100%')
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)
        .clip(true)
        .backgroundColor(this.cardBackground())
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .systemMaterial(this.cardMat())
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        this.hubGroupLabel('通用')
        Column() {
          this.hubRow('appearance', '外观、沉浸光感与壁纸', this.appearanceSummary(), $r('sys.symbol.sun_max'))
          Divider().strokeWidth(0.5).color(borderHairline(this.dark())).margin({ left: 60, right: 16 })
          this.hubRow('academic', '学期、列表与自动同步', this.academicSummary(), $r('sys.symbol.calendar_badge_clock'))
          Divider().strokeWidth(0.5).color(borderHairline(this.dark())).margin({ left: 60, right: 16 })
          this.hubRow('reminders', '提醒、实况窗与云推送', this.remindersSummary(), $r('sys.symbol.horn_fill'))
          Divider().strokeWidth(0.5).color(borderHairline(this.dark())).margin({ left: 60, right: 16 })
          this.hubRow('watch', '穿戴设备', this.store.watchStatus, $r('sys.symbol.bolt'))
        }
        .width('100%')
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)
        .clip(true)
        .backgroundColor(this.cardBackground())
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .systemMaterial(this.cardMat())
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        this.hubGroupLabel('数据与应用')
        Column() {
          this.hubRow('about', '备份、更新与关于', this.aboutSummary(), $r('sys.symbol.doc_text'))
        }
        .width('100%')
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)
        .clip(true)
        .backgroundColor(this.cardBackground())
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .systemMaterial(this.cardMat())
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  private currentDeviceDisplayLabel(): string {
    const saved = this.store.settings.cloudAccountDeviceName.trim();
    if (saved.length > 0 && saved !== '未知设备') {
      return saved;
    }
    return detectCloudDeviceIdentity(
      this.store.settings.cloudSyncDeviceId,
      '',
      this.store.currentVersion || '1.7'
    ).deviceName;
  }

  @Builder
  accountsSubpage() {
    Column({ space: 12 }) {
      Column({ space: 12 }) {
        this.cardHeading('云账号与头像')

        Row({ space: 12 }) {
          if (this.store.cloudAvatarUri().length > 0) {
            Image(this.store.cloudAvatarUri())
              .width(56)
              .height(56)
              .borderRadius(28)
              .objectFit(ImageFit.Cover)
          } else {
            Text(Array.from(this.store.displayUserName())[0] ?? '学')
              .width(56)
              .height(56)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .textAlign(TextAlign.Center)
              .linearGradient({ angle: 135, colors: [['#2B6BE6', 0], ['#5746CC', 1]] })
              .borderRadius(28)
          }

          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Text(this.store.displayUserName())
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
              if (this.store.isCloudAccountSignedIn()) {
                Text(this.store.settings.cloudAccountRole || 'member')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(999)
                  .backgroundColor(accentSoftBg(this.dark()))
              } else {
                Text('未登录')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hintTextColor())
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(999)
                  .backgroundColor(this.inputBackground())
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.store.isCloudAccountSignedIn()) {
              Text(`${(this.store.settings.cloudSyncUrl || DEFAULT_CLOUD_SERVER_URL).replace(/^https?:\/\//, '')} · ${this.currentDeviceDisplayLabel()}`)
                .fontSize(11.5)
                .fontColor(this.hintTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }

            Row({ space: 8 }) {
              Button({ type: ButtonType.Capsule }) {
                Text('上传头像')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.softButtonFg())
              }
              .height(34)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.softButtonBg())
              .enabled(this.store.isCloudAccountSignedIn() && !this.store.cloudAccountBusy)
              .opacity(this.store.isCloudAccountSignedIn() ? 1 : 0.55)
              .onClick(() => { this.chooseCloudAvatar(); })

              if (this.store.cloudAvatarUri().length > 0) {
                Button({ type: ButtonType.Capsule }) {
                  Text('恢复默认')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(overduePrimary(this.dark()))
                }
                .height(34)
                .padding({ left: 12, right: 12 })
                .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                .enabled(!this.store.cloudAccountBusy)
                .onClick(() => {
                  this.store.deleteCloudAvatar().then((msg: string) => {
                    this.cloudAccountMessage = msg;
                  }).catch((error: Error) => {
                    this.cloudAccountMessage = `恢复默认头像失败：${error.message}`;
                  });
                })
              }
            }

            if (!this.store.isCloudAccountSignedIn()) {
              Text('登录后可同步头像与多端数据')
                .fontSize(11)
                .fontColor(this.hintTextColor())
                .lineHeight(16)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        Divider()
          .strokeWidth(0.5)
          .color(borderHairline(this.dark()))
          .opacity(0.7)

        if (this.store.isCloudAccountSignedIn()) {
          Row({ space: 10 }) {
            this.softActionButton('生成 5 分钟配对码', !this.store.cloudAccountBusy, () => {
              this.store.generateCloudPairCode().then((msg: string) => {
                this.cloudAccountMessage = msg;
              }).catch((error: Error) => {
                this.cloudAccountMessage = `生成配对码失败：${error.message}`;
              });
            })
            this.softActionButton(
              this.cloudDevicesExpanded ? '收起设备管理' : '设备管理',
              !this.store.cloudAccountBusy,
              () => {
                this.cloudDevicesExpanded = !this.cloudDevicesExpanded;
                if (this.cloudDevicesExpanded) {
                  this.cloudRenameInput = this.currentDeviceDisplayLabel();
                  this.store.loadCloudDevices().catch(() => {});
                }
              }
            )
          }
          .width('100%')

          if (this.store.cloudPairCode.length > 0) {
            Column({ space: 4 }) {
              Text(`一次性配对码：${this.store.cloudPairCode}`)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(accentPrimary(this.dark()))
              Text('5 分钟有效，用于新设备免密登录')
                .fontSize(11)
                .fontColor(this.hintTextColor())
            }
            .width('100%')
            .padding(12)
            .borderRadius(14)
            .backgroundColor(this.inputBackground())
            .alignItems(HorizontalAlign.Start)
          }

          if (this.cloudDevicesExpanded) {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                TextInput({ text: this.cloudRenameInput, placeholder: '重命名当前设备' })
                  .fontColor(this.textColor())
                  .placeholderColor(this.hintTextColor())
                  .backgroundColor(this.inputBackground())
                  .borderRadius(14)
                  .fontSize(12)
                  .height(38)
                  .layoutWeight(1)
                  .onChange((value: string) => this.cloudRenameInput = value)
                Button({ type: ButtonType.Capsule }) {
                  Text('重命名')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.softButtonFg())
                }
                .height(38)
                .padding({ left: 14, right: 14 })
                .backgroundColor(this.softButtonBg())
                .enabled(!this.store.cloudAccountBusy && this.cloudRenameInput.trim().length > 0)
                .onClick(() => {
                  this.store.renameCloudDevice(this.store.settings.cloudSyncDeviceId, this.cloudRenameInput)
                    .then((msg: string) => { this.cloudAccountMessage = msg; })
                    .catch((error: Error) => { this.cloudAccountMessage = `重命名失败：${error.message}`; });
                })
              }
              .width('100%')

              ForEach(this.store.cloudAccountDevices, (device: CloudDeviceItem) => {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(device.deviceName || device.deviceId)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.textColor())
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (device.isCurrent) {
                        Text('当前设备')
                          .fontSize(10)
                          .fontColor(accentPrimary(this.dark()))
                          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                          .borderRadius(999)
                          .backgroundColor(accentSoftBg(this.dark()))
                      }
                      if (device.sseOnline) {
                        Text('在线')
                          .fontSize(10)
                          .fontColor(successPrimary(this.dark()))
                          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                          .borderRadius(999)
                          .backgroundColor(this.dark() ? TodoColors.successSoftDark : TodoColors.successSoft)
                      }
                    }
                    Text(`${device.platform || 'unknown'} · ${device.osInfo || '未知系统'} · v${device.appVersion || '-'}`)
                      .fontSize(11)
                      .fontColor(this.hintTextColor())
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  if (!device.isCurrent) {
                    Button({ type: ButtonType.Capsule }) {
                      Text('踢出')
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(overduePrimary(this.dark()))
                    }
                    .height(30)
                    .padding({ left: 10, right: 10 })
                    .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                    .enabled(!this.store.cloudAccountBusy)
                    .onClick(() => {
                      this.store.revokeCloudDevice(device.deviceId).then((msg: string) => {
                        this.cloudAccountMessage = msg;
                      }).catch((error: Error) => {
                        this.cloudAccountMessage = `踢出失败：${error.message}`;
                      });
                    })
                  }
                }
                .width('100%')
                .padding(10)
                .borderRadius(14)
                .backgroundColor(this.inputBackground())
              }, (device: CloudDeviceItem) => device.deviceId)
            }
            .width('100%')
          }

          Row({ space: 10 }) {
            this.softActionButton(
              this.cloudPasswordPanelExpanded ? '收起改密' : '修改密码',
              !this.store.cloudAccountBusy,
              () => {
                this.cloudPasswordPanelExpanded = !this.cloudPasswordPanelExpanded;
              }
            )
            Button({ type: ButtonType.Capsule }) {
              Text('退出云账号')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(overduePrimary(this.dark()))
            }
            .layoutWeight(1)
            .height(42)
            .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
            .enabled(!this.store.cloudAccountBusy)
            .onClick(() => {
              this.store.logoutCloudAccount().then((msg: string) => {
                this.cloudAccountMessage = msg;
                this.cloudPasswordInput = '';
                this.cloudCurrentPwdInput = '';
                this.cloudNewPwdInput = '';
                this.cloudDevicesExpanded = false;
                this.cloudPasswordPanelExpanded = false;
              }).catch((error: Error) => {
                this.cloudAccountMessage = `退出失败：${error.message}`;
              });
            })
          }
          .width('100%')

          if (this.cloudPasswordPanelExpanded) {
            Column({ space: 8 }) {
              TextInput({ text: this.cloudCurrentPwdInput, placeholder: '当前密码（旧令牌升级可留空）' })
                .type(InputType.Password)
                .fontColor(this.textColor())
                .placeholderColor(this.hintTextColor())
                .backgroundColor(this.inputBackground())
                .borderRadius(14)
                .fontSize(12)
                .height(40)
                .onChange((value: string) => this.cloudCurrentPwdInput = value)
              TextInput({ text: this.cloudNewPwdInput, placeholder: '新密码（至少 6 位）' })
                .type(InputType.Password)
                .fontColor(this.textColor())
                .placeholderColor(this.hintTextColor())
                .backgroundColor(this.inputBackground())
                .borderRadius(14)
                .fontSize(12)
                .height(40)
                .onChange((value: string) => this.cloudNewPwdInput = value)
              Row({ space: 10 }) {
                Text('同时吊销其他设备会话')
                  .fontSize(12)
                  .fontColor(this.textColor())
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.cloudRevokeOthers })
                  .onChange((enabled: boolean) => this.cloudRevokeOthers = enabled)
              }
              .width('100%')
              Button({ type: ButtonType.Capsule }) {
                Text('确认修改密码')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .width('100%')
              .height(40)
              .backgroundColor(accentFill(this.dark()))
              .enabled(!this.store.cloudAccountBusy && this.cloudNewPwdInput.length >= 6)
              .onClick(() => {
                this.store.changeCloudPassword(
                  this.cloudCurrentPwdInput,
                  this.cloudNewPwdInput,
                  this.cloudRevokeOthers
                ).then((msg: string) => {
                  this.cloudAccountMessage = msg;
                  if (msg.indexOf('失败') < 0) {
                    this.cloudCurrentPwdInput = '';
                    this.cloudNewPwdInput = '';
                    this.cloudPasswordPanelExpanded = false;
                  }
                }).catch((error: Error) => {
                  this.cloudAccountMessage = `修改密码失败：${error.message}`;
                });
              })
            }
            .width('100%')
          }
        } else if (this.store.cloudPendingRegistration !== null) {
          Column({ space: 8 }) {
            Text(`账号「${this.store.cloudPendingRegistration.username}」注册申请已提交`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
            Text(`服务端：${this.store.cloudPendingRegistration.serverUrl} · 设备：${this.store.cloudPendingRegistration.deviceName || this.store.cloudPendingRegistration.deviceId}`)
              .fontSize(11)
              .fontColor(this.hintTextColor())
            Text('等待审批，通过后自动登录')
              .fontSize(11)
              .fontColor(this.subTextColor())
              .lineHeight(17)
            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule }) {
                Text(this.store.cloudAccountBusy ? '查询中…' : '立即查询审批状态')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor(accentFill(this.dark()))
              .enabled(!this.store.cloudAccountBusy)
              .onClick(() => {
                this.store.checkPendingCloudRegistration(false).then((msg: string) => {
                  this.cloudAccountMessage = msg;
                }).catch((error: Error) => {
                  this.cloudAccountMessage = `查询失败：${error.message}`;
                });
              })

              Button({ type: ButtonType.Capsule }) {
                Text('取消申请')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(overduePrimary(this.dark()))
              }
              .height(40)
              .padding({ left: 14, right: 14 })
              .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
              .enabled(!this.store.cloudAccountBusy)
              .onClick(() => {
                this.store.cancelPendingCloudRegistration().then(() => {
                  this.cloudAccountMessage = '已取消待审批申请';
                }).catch(() => {});
              })
            }
            .width('100%')
          }
          .width('100%')
        } else {
          Text('云服务地址')
            .fontSize(12)
            .fontColor(this.hintTextColor())
            .width('100%')
          TextInput({ text: this.cloudServerUrlInput, placeholder: DEFAULT_CLOUD_SERVER_URL })
            .fontColor(this.textColor())
            .placeholderColor(this.hintTextColor())
            .backgroundColor(this.inputBackground())
            .borderRadius(16)
            .fontSize(12)
            .height(42)
            .enabled(!this.store.cloudAccountBusy)
            .onChange((value: string) => this.cloudServerUrlInput = value)

          Row({ space: 8 }) {
            this.presetChip('账密登录', this.cloudAuthMode === 'login', () => { this.cloudAuthMode = 'login'; })
            this.presetChip('注册申请', this.cloudAuthMode === 'register', () => { this.cloudAuthMode = 'register'; })
            this.presetChip('配对码接入', this.cloudAuthMode === 'pair', () => { this.cloudAuthMode = 'pair'; })
          }
          .width('100%')

          if (this.cloudAuthMode === 'pair') {
            TextInput({ text: this.cloudPairCodeInput, placeholder: '输入其他设备生成的 5 分钟配对码' })
              .fontColor(this.textColor())
              .placeholderColor(this.hintTextColor())
              .backgroundColor(this.inputBackground())
              .borderRadius(16)
              .fontSize(12)
              .height(42)
              .enabled(!this.store.cloudAccountBusy)
              .onChange((value: string) => this.cloudPairCodeInput = value)
            Button({ type: ButtonType.Capsule }) {
              Text(this.store.cloudAccountBusy ? '接入中…' : '使用配对码接入')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .width('100%')
            .height(42)
            .backgroundColor(accentFill(this.dark()))
            .enabled(!this.store.cloudAccountBusy && this.cloudPairCodeInput.trim().length > 0)
            .onClick(() => {
              this.store.exchangeCloudPairCode(this.cloudServerUrlInput, this.cloudPairCodeInput)
                .then((msg: string) => {
                  this.cloudAccountMessage = msg;
                  if (this.store.isCloudAccountSignedIn()) {
                    this.cloudPairCodeInput = '';
                  }
                }).catch((error: Error) => {
                  this.cloudAccountMessage = `配对失败：${error.message}`;
                });
            })
          } else {
            TextInput({ text: this.cloudUsernameInput, placeholder: '用户名' })
              .fontColor(this.textColor())
              .placeholderColor(this.hintTextColor())
              .backgroundColor(this.inputBackground())
              .borderRadius(16)
              .fontSize(12)
              .height(42)
              .enabled(!this.store.cloudAccountBusy)
              .onChange((value: string) => this.cloudUsernameInput = value)
            TextInput({ text: this.cloudPasswordInput, placeholder: this.cloudAuthMode === 'register' ? '密码（至少 6 位）' : '密码' })
              .type(InputType.Password)
              .fontColor(this.textColor())
              .placeholderColor(this.hintTextColor())
              .backgroundColor(this.inputBackground())
              .borderRadius(16)
              .fontSize(12)
              .height(42)
              .enabled(!this.store.cloudAccountBusy)
              .onChange((value: string) => this.cloudPasswordInput = value)

            if (this.cloudAuthMode === 'register') {
              TextInput({ text: this.cloudDisplayNameInput, placeholder: '显示昵称（可选）' })
                .fontColor(this.textColor())
                .placeholderColor(this.hintTextColor())
                .backgroundColor(this.inputBackground())
                .borderRadius(16)
                .fontSize(12)
                .height(42)
                .enabled(!this.store.cloudAccountBusy)
                .onChange((value: string) => this.cloudDisplayNameInput = value)
              TextInput({ text: this.cloudRegisterNoteInput, placeholder: '申请备注（管理员审批可见，可选）' })
                .fontColor(this.textColor())
                .placeholderColor(this.hintTextColor())
                .backgroundColor(this.inputBackground())
                .borderRadius(16)
                .fontSize(12)
                .height(42)
                .enabled(!this.store.cloudAccountBusy)
                .onChange((value: string) => this.cloudRegisterNoteInput = value)

              Button({ type: ButtonType.Capsule }) {
                Text(this.store.cloudAccountBusy ? '提交中…' : '提交注册申请')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .width('100%')
              .height(42)
              .backgroundColor(accentFill(this.dark()))
              .enabled(!this.store.cloudAccountBusy)
              .onClick(() => {
                this.store.registerCloudAccount(
                  this.cloudServerUrlInput,
                  this.cloudUsernameInput,
                  this.cloudPasswordInput,
                  this.cloudDisplayNameInput,
                  this.cloudRegisterNoteInput
                ).then((msg: string) => {
                  this.cloudAccountMessage = msg;
                  if (this.store.isCloudAccountSignedIn() || this.store.cloudPendingRegistration !== null) {
                    this.cloudPasswordInput = '';
                  }
                }).catch((error: Error) => {
                  this.cloudAccountMessage = `注册失败：${error.message}`;
                });
              })
            } else {
              Button({ type: ButtonType.Capsule }) {
                Text(this.store.cloudAccountBusy ? '登录中…' : '登录云账号')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .width('100%')
              .height(42)
              .backgroundColor(accentFill(this.dark()))
              .enabled(!this.store.cloudAccountBusy)
              .onClick(() => {
                this.store.loginCloudAccount(
                  this.cloudServerUrlInput,
                  this.cloudUsernameInput,
                  this.cloudPasswordInput
                ).then((msg: string) => {
                  this.cloudAccountMessage = msg;
                  if (this.store.isCloudAccountSignedIn()) {
                    this.cloudPasswordInput = '';
                  }
                }).catch((error: Error) => {
                  this.cloudAccountMessage = `登录失败：${error.message}`;
                });
              })
            }
          }
        }

        if (this.cloudAccountMessage.length > 0 || this.store.cloudAccountStatus.length > 0) {
          Text(this.cloudAccountMessage.length > 0 ? this.cloudAccountMessage : this.store.cloudAccountStatus)
            .fontSize(11)
            .fontColor((this.cloudAccountMessage || this.store.cloudAccountStatus).indexOf('失败') >= 0
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 6 }) {
        this.cardHeading('学习与校园平台')
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 4 })

      this.accountCard('ykt', yktSiteTitle(this.store.settings.yktBaseUrl), '课程作业、考试进度与公告', '雨')
      if (this.store.settings.enableChaoxing) {
        this.accountCard('chaoxing', '学习通（超星）', '作业、考试与课程未完成任务点', '通')
      }
      if (this.store.settings.enablePigai) {
        this.accountCard('pigai', '批改网（句酷）', '未完成作文', '批')
      }
      if (this.store.settings.enableJwAcademic) {
        this.accountCard('jw', '正方教务系统', '课表导入、考试安排与成绩查询', '教')
      }
      if (this.store.settings.enableZcstCampusServices) {
        this.accountCard('water', '信息门户与统一认证', '信息门户、宿舍水费与统一认证共享会话', '门')
      } else {
        Column({ space: 10 }) {
          this.cardHeading('学校信息门户', '配置本校信息门户或 OA 网页地址后可在侧栏快捷打开')
          TextInput({ text: this.store.settings.schoolOaUrl, placeholder: 'https://portal.example.edu.cn' })
            .fontColor(this.textColor())
            .placeholderColor(this.hintTextColor())
            .backgroundColor(this.inputBackground())
            .borderRadius(16)
            .fontSize(12)
            .height(44)
            .onChange((value: string) => this.store.settings.schoolOaUrl = value)
          Row({ space: 10 }) {
            this.softActionButton('保存地址', true, () => this.saveSettings('门户地址已保存'))
            this.softActionButton('打开信息门户', this.store.settings.schoolOaUrl.trim().length > 0, () => this.openPortal())
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)
        .backgroundColor(this.cardBackground())
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .systemMaterial(this.cardMat())
      }
    }
    .width('100%')
  }

  @Builder
  appearanceSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        Row({ space: 12 }) {
          Column({ space: 4 }) {
            Text('沉浸光感材质')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
            Text('实时磨砂透光，关闭后切为高对比纯色')
              .fontSize(12)
              .fontColor(this.subTextColor())
              .lineHeight(18)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.immersiveGlassEnabled })
            .onChange((value: boolean) => {
              this.store.setImmersiveGlass(value).then((err: string) => {
                this.message = '';
                if (err.length > 0) {
                  this.store.showToast(err);
                } else {
                  this.store.showToast(value ? '已开启沉浸光感材质' : '已切换为纯净高对比模式');
                }
              });
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('主题模式')
        Row({ space: 4 }) {
          ForEach(['浅色', '深色', '跟随系统'], (label: string, index: number) => {
            Button({ type: ButtonType.Capsule }) {
              Text(label)
                .fontSize(13)
                .fontWeight(this.store.settings.themeModeIndex === index ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.store.settings.themeModeIndex === index
                  ? accentPrimary(this.dark()) : this.subTextColor())
            }
            .layoutWeight(1)
            .height(36)
            .backgroundColor(this.store.settings.themeModeIndex === index
              ? (this.dark() ? '#1E2430' : TodoColors.surface)
              : Color.Transparent)
            .shadow(this.store.settings.themeModeIndex === index
              ? { radius: 6, color: this.dark() ? '#28000000' : '#12000000', offsetY: 2 }
              : { radius: 0, color: Color.Transparent })
            .onClick(() => {
              this.store.settings.themeModeIndex = index;
              this.saveSettings(`已切换为${label}模式`);
            })
          }, (label: string) => label)
        }
        .width('100%')
        .padding(4)
        .borderRadius(20)
        .backgroundColor(this.inputBackground())
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('自定义壁纸')
        Row({ space: 10 }) {
          this.softActionButton('选择壁纸', true, () => { this.chooseWallpaper(); })
          this.softActionButton('清除壁纸', this.store.wallpaperUri().length > 0, () => {
            this.store.clearWallpaper().then(() => {
              this.message = '';
              this.store.showToast('壁纸已清除');
            }).catch((error: Error) => {
              this.message = `清除壁纸失败：${error.message}`;
            });
          })
        }
        .width('100%')

        Text(`壁纸透明度 ${Math.round(this.wallpaperTransparencyDraft)}%`)
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        Slider({ value: this.wallpaperTransparencyDraft, min: 0, max: 100, step: 5 })
          .selectedColor(accentPrimary(this.dark()))
          .trackColor(this.dark() ? '#40FFFFFF' : '#2E000000')
          .onChange((value: number, mode: SliderChangeMode) => {
            this.wallpaperTransparencyDraft = value;
            if (mode === SliderChangeMode.End) {
              this.store.settings.wallpaperTransparency = value;
              this.saveSettings();
            }
          })
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())
    }
    .width('100%')
  }

  @Builder
  academicSubpage() {
    Column({ space: 12 }) {
      Column({ space: 12 }) {
        this.cardHeading('校园模式与功能模块', '按本校需求开启或隐藏平台与工具入口')
        Row({ space: 8 }) {
          this.presetChip('通用高校模式', this.store.settings.campusProfile !== 'zcst', () => {
            this.store.applyCampusProfile('general').then((err: string) => {
              if (err.length > 0) {
                this.message = err;
              } else {
                this.store.showToast('已切换为通用高校模式');
              }
            });
          })
          this.presetChip('珠科（ZCST）模式', this.store.settings.campusProfile === 'zcst', () => {
            this.store.applyCampusProfile('zcst').then((err: string) => {
              if (err.length > 0) {
                this.message = err;
              } else {
                this.store.showToast('已切换为珠科模式');
              }
            });
          })
        }
        .width('100%')

        Row() {
          Text('学习通（超星）')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.enableChaoxing })
            .onChange((value: boolean) => {
              this.store.settings.enableChaoxing = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('批改网（句酷）')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.enablePigai })
            .onChange((value: boolean) => {
              this.store.settings.enablePigai = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('正方教务与考试成绩')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.enableJwAcademic })
            .onChange((value: boolean) => {
              this.store.settings.enableJwAcademic = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('宿舍水电费查询')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.enableUtilityModule })
            .onChange((value: boolean) => {
              this.store.settings.enableUtilityModule = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('珠科统一认证与信息门户')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.enableZcstCampusServices })
            .onChange((value: boolean) => {
              this.store.settings.enableZcstCampusServices = value;
              this.saveSettings();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('学期设置')
        Row({ space: 8 }) {
          Select(this.termSelectYearOptions())
            .value(this.store.settings.term <= 0
              ? '自动识别'
              : `${Math.floor(this.store.settings.term / 100)}–${Math.floor(this.store.settings.term / 100) + 1}`)
            .selected(this.termYearSelectedIndex())
            .fontColor(this.textColor())
            .selectedOptionFontColor(accentPrimary(this.dark()))
            .optionFontColor(this.textColor())
            .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
            .menuBackgroundBlurStyle(cardBlur(this.immersive()))
            .layoutWeight(1)
            .onSelect((index: number) => {
              if (index <= 0) {
                this.store.settings.term = 0;
                this.saveSettings('已设为自动识别当前学期');
                return;
              }
              const sem = this.store.settings.term > 0
                ? Math.max(1, Math.min(3, this.store.settings.term % 100)) : 1;
              this.store.settings.term = (2101 - index) * 100 + sem;
              this.saveSettings('学年已更新');
            })
          if (this.store.settings.term > 0) {
            Select([{ value: '第 1 学期' }, { value: '第 2 学期' }, { value: '第 3 学期' }])
              .value(`第 ${Math.max(1, Math.min(3, this.store.settings.term % 100))} 学期`)
              .selected(Math.max(0, Math.min(2, this.store.settings.term % 100 - 1)))
              .fontColor(this.textColor())
              .selectedOptionFontColor(accentPrimary(this.dark()))
              .optionFontColor(this.textColor())
              .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
              .menuBackgroundBlurStyle(cardBlur(this.immersive()))
              .onSelect((index: number) => {
                this.store.settings.term = Math.floor(this.store.settings.term / 100) * 100 + index + 1;
                this.saveSettings('学期已更新');
              })
          }
        }
        .width('100%')

        Row({ space: 8 }) {
          this.presetChip('自动识别学期', this.store.settings.term <= 0, () => {
            this.store.settings.term = 0;
            this.saveSettings('已设为自动识别当前学期');
          })
        }
        .width('100%')

        Text('第一周周一')
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .lineHeight(17)
          .width('100%')

        Row({ space: 8 }) {
          this.softActionButton(this.store.settings.termStartDate || '选择学期开始日期', true, () => this.chooseTermStart())
          if (this.store.settings.termStartDate) {
            this.softActionButton('清除', true, () => {
              this.store.settings.termStartDate = '';
              this.saveSettings('已清除开学日期');
            })
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('自动同步间隔', '同步间隔（分钟，0 为关闭）')
        Flex({ wrap: FlexWrap.Wrap }) {
          this.presetChip('关闭', this.store.settings.autoRefreshMinutes === 0, () => {
            this.store.settings.autoRefreshMinutes = 0;
            this.saveSettings('已关闭自动同步');
          })
          this.presetChip('15 分钟', this.store.settings.autoRefreshMinutes === 15, () => {
            this.store.settings.autoRefreshMinutes = 15;
            this.saveSettings('自动同步：每 15 分钟');
          })
          this.presetChip('30 分钟', this.store.settings.autoRefreshMinutes === 30, () => {
            this.store.settings.autoRefreshMinutes = 30;
            this.saveSettings('自动同步：每 30 分钟');
          })
          this.presetChip('60 分钟', this.store.settings.autoRefreshMinutes === 60, () => {
            this.store.settings.autoRefreshMinutes = 60;
            this.saveSettings('自动同步：每 60 分钟');
          })
        }
        .width('100%')

        TextInput({ text: `${this.store.settings.autoRefreshMinutes}`, placeholder: '自定义间隔（分钟）' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .type(InputType.Number)
          .onChange((value: string) => this.store.settings.autoRefreshMinutes = Number(value) || 0)

        if (this.store.backgroundSyncStatus.length > 0) {
          Text(this.store.backgroundSyncStatus)
            .fontSize(11)
            .fontColor(this.store.backgroundSyncStatus.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('待办列表偏好')
        Row() {
          Text('隐藏本地已勾选作业')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.hideLocallyDone })
            .onChange((value: boolean) => {
              this.store.settings.hideLocallyDone = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('分组方式')
            .fontSize(13)
            .fontColor(this.textColor())
          Blank()
          Select([{ value: '不分组' }, { value: '按来源' }, { value: '按课程' }, { value: '按优先级' }])
            .value(['不分组', '按来源', '按课程', '按优先级'][this.store.settings.listGroupModeIndex])
            .fontColor(this.textColor())
            .selectedOptionFontColor(accentPrimary(this.dark()))
            .optionFontColor(this.textColor())
            .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
            .menuBackgroundBlurStyle(cardBlur(this.immersive()))
            .onSelect((index: number) => {
              this.store.settings.listGroupModeIndex = index;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('排序方式')
            .fontSize(13)
            .fontColor(this.textColor())
          Blank()
          Select([{ value: '按时间' }, { value: '按优先级' }])
            .value(['按时间', '按优先级'][this.store.settings.listSortModeIndex])
            .fontColor(this.textColor())
            .selectedOptionFontColor(accentPrimary(this.dark()))
            .optionFontColor(this.textColor())
            .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
            .menuBackgroundBlurStyle(cardBlur(this.immersive()))
            .onSelect((index: number) => {
              this.store.settings.listSortModeIndex = index;
              this.saveSettings();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())
    }
    .width('100%')
  }

  @Builder
  remindersSubpage() {
    Column({ space: 12 }) {
      Column({ space: 12 }) {
        this.cardHeading('课程实况窗')
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('上课前倒计时、课中计时和下课提醒')
              .fontSize(13)
              .fontColor(this.textColor())
            Text(this.store.liveViewStatus.length > 0 ? this.store.liveViewStatus : '显示在系统状态栏、通知中心和锁屏')
              .fontSize(11)
              .fontColor(this.store.liveViewStatus.length > 0 ? overduePrimary(this.dark()) : this.hintTextColor())
              .lineHeight(17)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.courseLiveViewEnabled })
            .onChange((value: boolean) => {
              this.store.settings.courseLiveViewEnabled = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          Button('预览课前样式', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.softButtonFg())
            .backgroundColor(this.softButtonBg())
            .enabled(this.store.settings.courseLiveViewEnabled)
            .opacity(this.store.settings.courseLiveViewEnabled ? 1 : 0.55)
            .onClick(() => {
              this.liveViewHint = '正在启动课前样式预览…';
              this.store.previewCourseLiveView('upcoming').then((message: string) => {
                this.liveViewHint = message;
              }).catch((error: Error) => {
                this.liveViewHint = `实况窗预览失败：${error.message}`;
              });
            })

          Button('预览课中样式', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.softButtonFg())
            .backgroundColor(this.softButtonBg())
            .enabled(this.store.settings.courseLiveViewEnabled)
            .opacity(this.store.settings.courseLiveViewEnabled ? 1 : 0.55)
            .onClick(() => {
              this.liveViewHint = '正在启动课中样式预览…';
              this.store.previewCourseLiveView('current').then((message: string) => {
                this.liveViewHint = message;
              }).catch((error: Error) => {
                this.liveViewHint = `实况窗预览失败：${error.message}`;
              });
            })
        }
        .width('100%')

        Button('立即结束预览', { type: ButtonType.Capsule })
          .width('100%')
          .height(42)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.softButtonFg())
          .backgroundColor(this.softButtonBg())
          .enabled(this.store.settings.courseLiveViewEnabled)
          .opacity(this.store.settings.courseLiveViewEnabled ? 1 : 0.55)
          .onClick(() => {
            this.liveViewHint = '正在结束实况窗预览…';
            this.store.stopCourseLiveViewPreview().then((message: string) => {
              this.liveViewHint = message;
            }).catch((error: Error) => {
              this.liveViewHint = `结束实况窗预览失败：${error.message}`;
            });
          })

        if (this.liveViewHint.length > 0 && this.liveViewHint !== this.store.liveViewStatus) {
          Text(this.liveViewHint)
            .fontSize(11)
            .fontColor(this.liveViewHint.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('上课与待办提醒')
        Text('上课提醒提前量（分钟，0 表示关闭）')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')

        Flex({ wrap: FlexWrap.Wrap }) {
          this.presetChip('不提醒', this.store.settings.classReminderMinutes === 0, () => {
            this.store.settings.classReminderMinutes = 0;
            this.saveSettings('已关闭课前提醒');
          })
          this.presetChip('10 分钟', this.store.settings.classReminderMinutes === 10, () => {
            this.store.settings.classReminderMinutes = 10;
            this.saveSettings('课前提醒：提前 10 分钟');
          })
          this.presetChip('15 分钟', this.store.settings.classReminderMinutes === 15, () => {
            this.store.settings.classReminderMinutes = 15;
            this.saveSettings('课前提醒：提前 15 分钟');
          })
          this.presetChip('30 分钟', this.store.settings.classReminderMinutes === 30, () => {
            this.store.settings.classReminderMinutes = 30;
            this.saveSettings('课前提醒：提前 30 分钟');
          })
        }
        .width('100%')

        TextInput({ text: `${this.store.settings.classReminderMinutes}`, placeholder: '自定义课前提醒分钟数' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .type(InputType.Number)
          .onChange((value: string) => this.store.settings.classReminderMinutes = Number(value) || 0)

        Text('开启云推送后，后台也可发送课前提醒与实况窗更新。')
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .lineHeight(17)
          .width('100%')

        Divider().color(borderHairline(this.dark()))

        Row() {
          Text('截止前提醒')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.notifyDueSoon })
            .onChange((value: boolean) => {
              this.store.settings.notifyDueSoon = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Text('截止提醒提前量（分钟，5–1440）')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        TextInput({ text: this.dueSoonText })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .type(InputType.Number)
          .onChange((value: string) => { this.dueSoonText = value; })
          .onBlur(() => { this.validateDueSoonMinutes(); })

        Row() {
          Text('发现新作业时提醒')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.notifyOnNewHomework })
            .onChange((value: boolean) => {
              this.store.settings.notifyOnNewHomework = value;
              this.saveSettings();
            })
        }
        .width('100%')

        Row() {
          Text('每日汇总逾期事项')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.notifyOverdue })
            .onChange((value: boolean) => {
              this.store.settings.notifyOverdue = value;
              this.saveSettings();
            })
        }
        .width('100%')

        TextInput({ text: this.store.settings.overdueDigestTime, placeholder: '摘要时间（HH:mm）' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .onChange((value: string) => this.store.settings.overdueDigestTime = value)
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 10 }) {
        this.cardHeading('系统通知与华为 Push Kit')
        Row({ space: 8 }) {
          Text(this.store.notificationStatusChecked
            ? (this.store.notificationEnabled ? '通知状态：已开启' : '通知状态：未开启')
            : '通知状态：未知')
            .fontSize(12)
            .fontColor(this.store.notificationEnabled ? accentPrimary(this.dark()) : this.hintTextColor())
            .layoutWeight(1)
          Button({ type: ButtonType.Capsule }) {
            Text('刷新状态')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(36)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.store.refreshNotificationStatus())
        }
        .width('100%')

        if (!this.store.notificationEnabled) {
          Button({ type: ButtonType.Capsule }) {
            Text('开启系统通知')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .width('100%')
          .height(42)
          .backgroundColor(accentFill(this.dark()))
          .onClick(() => this.requestNotifications())
        }

        Button({ type: ButtonType.Capsule }) {
          Text('打开通知设置')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.softButtonFg())
        }
        .width('100%')
        .height(42)
        .backgroundColor(this.softButtonBg())
        .onClick(() => this.openNotificationSettings())

        if (this.notificationMessage.length > 0) {
          Text(this.notificationMessage)
            .fontSize(11)
            .fontColor(this.notificationMessage.indexOf('失败') >= 0 || this.notificationMessage.indexOf('拒绝') >= 0
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }

        Divider().color(borderHairline(this.dark()))

        Row({ space: 8 }) {
          Text(this.pushStatusText())
            .fontSize(12)
            .fontColor(this.store.pushTokenStatus === 2 ? accentPrimary(this.dark()) : this.hintTextColor())
            .layoutWeight(1)
          Button({ type: ButtonType.Capsule }) {
            Text('刷新')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(36)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.refreshPush())
        }
        .width('100%')

        if (this.store.pushTokenStatus === 2 && this.store.pushTokenMasked.length > 0) {
          Text(`Token 末4位：${this.store.pushTokenMasked}`)
            .fontSize(12)
            .fontColor(this.textColor())
            .width('100%')
          Button({ type: ButtonType.Capsule }) {
            Text('复制调试 Token')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .width('100%')
          .height(42)
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.copyPush())
          Text('仅用于 AGC 调试，请勿分享')
            .fontSize(11)
            .fontColor(this.hintTextColor())
            .lineHeight(18)
            .width('100%')
        }

        if (this.store.pushTokenMessage.length > 0) {
          Text(this.store.pushTokenMessage)
            .fontSize(11)
            .fontColor(overduePrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 10 }) {
        this.cardHeading(
          '云端事项与课程通知',
          '通过自建或官方 HTTPS 服务推送后台提醒与实况窗'
        )
        TextInput({ text: this.store.settings.cloudPushUrl, placeholder: 'https://sync.pigeon-lin.top（或自建地址）' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .enabled(!this.store.settings.cloudPushEnabled && !this.store.cloudPushBusy)
          .onChange((value: string) => this.store.settings.cloudPushUrl = value)

        TextInput({ text: this.store.cloudPushApiKey, placeholder: '服务端 API 密钥（至少 32 字符）' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .type(InputType.Password)
          .enabled(!this.store.settings.cloudPushEnabled && !this.store.cloudPushBusy)
          .onChange((value: string) => this.store.cloudPushApiKey = value)

        if (this.store.isCloudAccountSignedIn() && !this.store.settings.cloudPushEnabled) {
          Button({ type: ButtonType.Capsule }) {
            Text('填入当前云账号服务与令牌')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .width('100%')
          .height(36)
          .backgroundColor(this.softButtonBg())
          .enabled(!this.store.cloudPushBusy)
          .onClick(() => {
            this.store.useCloudAccountForPush();
            this.pushMessage = '已填入当前云账号服务地址与令牌';
          })
        }

        Text('推送类别（pushCategory）')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
          this.cloudPushCategoryChip('自动', 'auto')
          this.cloudPushCategoryChip('华为直连', 'huawei_direct')
          this.cloudPushCategoryChip('华为中继', 'huawei_relay')
          this.cloudPushCategoryChip('仅 SSE', 'sse_only')
          this.cloudPushCategoryChip('Webhook', 'webhook')
          this.cloudPushCategoryChip('Android 拉取', 'android_pull')
        }
        .width('100%')

        TextInput({ text: this.store.settings.cloudPushProfile, placeholder: '华为推送配置（可选，如 release / debug，留空默认）' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(40)
          .enabled(!this.store.cloudPushBusy)
          .onChange((value: string) => this.store.settings.cloudPushProfile = value)

        if (this.store.settings.cloudPushEnabled) {
          Row({ space: 10 }) {
            Text('允许服务端后台轮询推送')
              .fontSize(12)
              .fontColor(this.textColor())
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.cloudPushPollingActive })
              .enabled(!this.store.cloudPushBusy)
              .onChange((enabled: boolean) => this.cloudPushPollingActive = enabled)
          }
          .width('100%')

          Button({ type: ButtonType.Capsule }) {
            Text('更新设备推送策略')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .width('100%')
          .height(40)
          .backgroundColor(accentFill(this.dark()))
          .enabled(!this.store.cloudPushBusy)
          .onClick(() => {
            this.store.updateCloudPushSettings(
              this.cloudPushPollingActive,
              this.store.settings.cloudPushCategory,
              this.store.settings.cloudPushProfile
            ).then((message: string) => {
              this.pushMessage = message;
            }).catch((error: Error) => {
              this.pushMessage = `更新策略失败：${error.message}`;
            });
          })

          Button({ type: ButtonType.Capsule }) {
            Text('停用云推送并删除服务端记录')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(overduePrimary(this.dark()))
          }
          .width('100%')
          .height(42)
          .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
          .enabled(!this.store.cloudPushBusy)
          .onClick(() => this.disableCloudPush())

          Button({ type: ButtonType.Capsule }) {
            Text(this.store.cloudPushBusy ? '正在检查…' : '立即检查云端提醒')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .width('100%')
          .height(42)
          .backgroundColor(this.softButtonBg())
          .enabled(!this.store.cloudPushBusy)
          .onClick(() => this.pollCloudPush())
        } else if (this.cloudPushConfirmVisible) {
          Column({ space: 10 }) {
            Text(`确认上传并启用云推送？将把已登录平台 Cookie、Push Token、课表、待办及提醒规则发送至：${this.store.settings.cloudPushUrl.trim() || '未填写服务端地址'}（账号密码不会上传）。`)
              .fontSize(12)
              .fontColor(this.dark() ? TodoColors.warningTextDark : TodoColors.warningText)
              .lineHeight(18)
              .width('100%')
            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule }) {
                Text('取消')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.subTextColor())
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor(this.inputBackground())
              .onClick(() => {
                this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
                  this.cloudPushConfirmVisible = false;
                });
              })

              Button({ type: ButtonType.Capsule }) {
                Text('确认上传并启用')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor(accentFill(this.dark()))
              .enabled(!this.store.cloudPushBusy)
              .onClick(() => this.enableCloudPush())
            }
            .width('100%')
          }
          .width('100%')
          .padding(12)
          .borderWidth(1)
          .borderColor(this.dark() ? TodoColors.warningBorderDark : TodoColors.warningBorder)
          .borderRadius(16)
          .backgroundColor(this.dark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground)
          .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
        } else {
          Button({ type: ButtonType.Capsule }) {
            Text('授权上传并启用云推送')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .width('100%')
          .height(42)
          .backgroundColor(accentFill(this.dark()))
          .enabled(!this.store.cloudPushBusy)
          .onClick(() => {
            this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
              this.cloudPushConfirmVisible = true;
            });
          })
        }

        Text(this.pushMessage.length > 0 ? this.pushMessage : this.store.cloudPushStatus)
          .fontSize(11)
          .fontColor((this.pushMessage.length > 0 ? this.pushMessage : this.store.cloudPushStatus).indexOf('失败') >= 0
            ? overduePrimary(this.dark())
            : (this.pushMessage.length > 0 ? accentPrimary(this.dark()) : this.hintTextColor()))
          .lineHeight(18)
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())
    }
    .width('100%')
  }

  @Builder
  watchSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        this.cardHeading('GT6 手表伴随端', '通过 Wear Engine 同步今日课程与待办')
        Text(this.watchMessage.length > 0 ? this.watchMessage : this.store.watchStatus)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor((this.watchMessage.length > 0 ? this.watchMessage : this.store.watchStatus).indexOf('失败') >= 0
            ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
          .lineHeight(18)
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 10 }) {
        this.cardHeading('手表端应用')
        Text('手表端包名')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        TextInput({ text: this.store.settings.watchBundleName, placeholder: 'com.CompanyName.UniversityTodos' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .onChange((value: string) => this.store.settings.watchBundleName = value)

        Text('手表端签名证书 SHA256 指纹（64 位，不带冒号）')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .lineHeight(18)
          .width('100%')
        TextInput({ text: this.store.settings.watchFingerprint, placeholder: '请输入手表端证书指纹' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .onChange((value: string) => this.store.settings.watchFingerprint = value)

        Button({ type: ButtonType.Capsule }) {
          Text(this.store.watchBusy ? '正在同步…' : '保存并同步到 GT6')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .width('100%')
        .height(42)
        .backgroundColor(accentFill(this.dark()))
        .enabled(!this.store.watchBusy)
        .onClick(() => this.synchronizeWatch())
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())
    }
    .width('100%')
  }

  @Builder
  aboutSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Row({ space: 8 }) {
              Text('自建事项云同步')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textColor())
              Row({ space: 5 }) {
                Circle({ width: 7, height: 7 })
                  .fill(this.cloudSyncDotColor())
                Text(this.store.cloudSyncStateLabel)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
              }
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(999)
              .backgroundColor(this.softButtonBg())
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.cloudSyncEnabled })
            .enabled(!this.store.cloudSyncBusy)
            .onChange((enabled: boolean) => {
              this.store.setCloudSyncEnabled(enabled).catch((error: Error) => {
                this.cloudSyncMessage = `切换云同步失败：${error.message}`;
              });
            })
        }
        .width('100%')

        Text('同步服务地址')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        TextInput({ text: this.store.settings.cloudSyncUrl, placeholder: DEFAULT_CLOUD_SERVER_URL })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .enabled(!this.store.cloudSyncBusy)
          .onChange((value: string) => this.store.settings.cloudSyncUrl = value)

        if (this.store.settings.cloudSyncUrl.trim().length === 0) {
          Button({ type: ButtonType.Capsule }) {
            Text('填入官方默认地址 (sync.pigeon-lin.top)')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(32)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.softButtonBg())
          .enabled(!this.store.cloudSyncBusy)
          .onClick(() => {
            this.store.settings.cloudSyncUrl = DEFAULT_CLOUD_SERVER_URL;
          })
        }

        Text('同步 Token（至少 32 位）')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        TextInput({ text: this.store.cloudSyncToken, placeholder: '粘贴服务端 SYNC_TOKEN' })
          .type(InputType.Password)
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .enabled(!this.store.cloudSyncBusy)
          .onChange((value: string) => this.store.cloudSyncToken = value)

        Text('定期同步间隔')
          .fontSize(12)
          .fontColor(this.hintTextColor())
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
          this.cloudSyncIntervalChip('关闭', 0)
          this.cloudSyncIntervalChip('1 分钟', 1)
          this.cloudSyncIntervalChip('5 分钟', 5)
          this.cloudSyncIntervalChip('15 分钟', 15)
          this.cloudSyncIntervalChip('30 分钟', 30)
        }
        .width('100%')

        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('自建待办与状态')
              .fontSize(12)
              .fontColor(this.textColor())
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.cloudSyncManualTodos })
            .enabled(!this.store.cloudSyncBusy)
            .onChange((enabled: boolean) => {
              this.store.setCloudSyncScope(enabled, this.store.settings.cloudSyncPeriodSchedules).catch(() => {});
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('课程时间表与开学日')
              .fontSize(12)
              .fontColor(this.textColor())
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.cloudSyncPeriodSchedules })
            .enabled(!this.store.cloudSyncBusy)
            .onChange((enabled: boolean) => {
              this.store.setCloudSyncScope(this.store.settings.cloudSyncManualTodos, enabled, this.store.settings.cloudSyncOnNewItem).catch(() => {});
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('实时接收变更并立即同步')
              .fontSize(12)
              .fontColor(this.textColor())
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.cloudSyncOnNewItem })
            .enabled(!this.store.cloudSyncBusy)
            .onChange((enabled: boolean) => {
              this.store.setCloudSyncScope(this.store.settings.cloudSyncManualTodos, this.store.settings.cloudSyncPeriodSchedules, enabled).catch(() => {});
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          Button({ type: ButtonType.Capsule }) {
            Text(this.store.cloudSyncBusy ? '同步中…' : '测试并保存')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(accentFill(this.dark()))
          .enabled(!this.store.cloudSyncBusy)
          .onClick(() => {
            this.cloudSyncMessage = '';
            this.store.saveAndTestCloudSync().then((result: string) => {
              this.cloudSyncMessage = result;
            }).catch((error: Error) => {
              this.cloudSyncMessage = `保存失败：${error.message}`;
            });
          })

          Button({ type: ButtonType.Capsule }) {
            Text('立即同步')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(this.softButtonBg())
          .enabled(!this.store.cloudSyncBusy)
          .onClick(() => {
            this.cloudSyncMessage = '';
            this.store.syncCloud(false).then((result: string) => {
              this.cloudSyncMessage = result;
            }).catch((error: Error) => {
              this.cloudSyncMessage = `同步失败：${error.message}`;
            });
          })
        }
        .width('100%')

        Row({ space: 10 }) {
          TextInput({ text: this.cloudSyncPairingInput, placeholder: '粘贴 utodo-sync://v1?... 快捷配对链接' })
            .fontColor(this.textColor())
            .placeholderColor(this.hintTextColor())
            .backgroundColor(this.inputBackground())
            .borderRadius(16)
            .fontSize(12)
            .height(40)
            .layoutWeight(1)
            .enabled(!this.store.cloudSyncBusy)
            .onChange((value: string) => this.cloudSyncPairingInput = value)

          Button({ type: ButtonType.Capsule }) {
            Text('导入')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .height(40)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.softButtonBg())
          .enabled(!this.store.cloudSyncBusy && this.cloudSyncPairingInput.trim().length > 0)
          .onClick(() => {
            const raw = this.cloudSyncPairingInput;
            this.store.importCloudSyncPairingUri(raw).then((result: string) => {
              this.cloudSyncMessage = result;
              if (result.indexOf('无效') < 0 && result.indexOf('失败') < 0) {
                this.cloudSyncPairingInput = '';
              }
            }).catch((error: Error) => {
              this.cloudSyncMessage = `导入失败：${error.message}`;
            });
          })
        }
        .width('100%')

        Row({ space: 10 }) {
          this.softActionButton('复制配对链接', !this.store.cloudSyncBusy, () => {
            this.store.copyCloudSyncPairingUri().then((result: string) => {
              this.cloudSyncMessage = result;
            }).catch((error: Error) => {
              this.cloudSyncMessage = `复制失败：${error.message}`;
            });
          })
          this.softActionButton('重拉全量', !this.store.cloudSyncBusy, () => {
            this.store.resetCloudSyncCursor().then((result: string) => {
              this.cloudSyncMessage = result;
            }).catch((error: Error) => {
              this.cloudSyncMessage = `重拉失败：${error.message}`;
            });
          })
          this.softActionButton('断开清空', !this.store.cloudSyncBusy, () => {
            this.store.disconnectCloudSync().then((result: string) => {
              this.cloudSyncMessage = result;
            }).catch((error: Error) => {
              this.cloudSyncMessage = `断开失败：${error.message}`;
            });
          })
        }
        .width('100%')

        if (this.cloudSyncMessage.length > 0) {
          Text(this.cloudSyncMessage)
            .fontSize(11)
            .fontColor(this.cloudSyncMessage.indexOf('失败') >= 0 || this.cloudSyncMessage.indexOf('无效') >= 0
              ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        } else if (this.store.cloudSyncStatus.length > 0 && this.store.cloudSyncStatus !== '未启用') {
          Text(this.store.cloudSyncStatus)
            .fontSize(11)
            .fontColor(this.store.cloudSyncStatus.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : this.hintTextColor())
            .lineHeight(18)
            .width('100%')
        } else if (this.store.cloudSyncMetaText.length > 0) {
          Text(this.store.cloudSyncMetaText)
            .fontSize(11)
            .fontColor(this.hintTextColor())
            .lineHeight(18)
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 10 }) {
        this.cardHeading(
          '数据备份',
          '脱敏导入/导出（不含密码与 Cookie）'
        )
        Row({ space: 10 }) {
          Button({ type: ButtonType.Capsule }) {
            Text('导出备份')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(accentFill(this.dark()))
          .enabled(!this.backupBusy)
          .onClick(() => {
            this.backupBusy = true;
            this.message = '正在导出备份…';
            this.store.exportBackup().then((result: string) => {
              this.message = result;
              this.backupBusy = false;
            }).catch((error: Error) => {
              this.message = `导出失败：${error.message}`;
              this.backupBusy = false;
            });
          })

          Button({ type: ButtonType.Capsule }) {
            Text('导入备份')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.softButtonFg())
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(this.softButtonBg())
          .enabled(!this.backupBusy)
          .onClick(() => {
            this.backupBusy = true;
            this.message = '正在导入备份…';
            this.store.importBackup().then((result: string) => {
              this.message = result;
              this.backupBusy = false;
            }).catch((error: Error) => {
              this.message = `导入失败：${error.message}`;
              this.backupBusy = false;
            });
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 10 }) {
        this.cardHeading('使用帮助', '5 步了解平台绑定、课表水电、全站搜索、信息门户与三端云同步')
        Row() {
          this.softActionButton('打开新手引导', true, () => this.onTutorial())
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('应用更新')
        Row({ space: 10 }) {
          Text('启动时自动检查更新')
            .fontSize(13)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.autoCheckUpdates })
            .onChange((enabled: boolean) => {
              this.store.settings.autoCheckUpdates = enabled;
              this.saveSettings();
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          this.softActionButton(this.store.updateBusy ? '处理中…' : '检查更新', !this.store.updateBusy,
            () => { this.checkForUpdates(); })
          this.softActionButton('GitCode 发布页', true, () => {
            this.store.openUpdateReleasePage().catch((error: Error) => this.message = error.message);
          })
        }
        .width('100%')

        Row({ space: 8 }) {
          this.softActionButton('GitHub 仓库', true, () => {
            this.store.openGitHubRepoPage().catch((error: Error) => this.message = error.message);
          })
        }
        .width('100%')

        if (this.store.updateMessage.length > 0) {
          Text(this.store.updateMessage)
            .fontSize(12)
            .fontColor(this.hintTextColor())
            .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 12 }) {
        this.cardHeading('教务适配规则')
        Text(this.store.academicRulesStatus)
          .fontSize(12.5)
          .fontColor(this.hintTextColor())
          .width('100%')

        Row({ space: 8 }) {
          this.softActionButton(this.store.academicRulesBusy ? '检查中…' : '检查规则更新',
            !this.store.academicRulesBusy, () => {
              this.store.checkAcademicRulesUpdate().then((msg: string) => {
                if (msg.length > 0) {
                  this.message = msg;
                }
              }).catch((error: Error) => this.message = error.message);
            })
          this.softActionButton('恢复默认', !this.store.academicRulesBusy, () => {
            this.store.resetAcademicRules().then((msg: string) => {
              if (msg.length > 0) {
                this.message = msg;
              }
            }).catch((error: Error) => this.message = error.message);
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())

      Column({ space: 8 }) {
        this.cardHeading('UniversityToDo')
        Text(this.appVersionLabel())
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .width('100%')
        Text('应用名称：UniversityToDo')
          .fontSize(13)
          .fontColor(this.textColor())
          .width('100%')
        Text('开发者：Linpigeon、Max')
          .fontSize(13)
          .fontColor(this.textColor())
          .width('100%')
        Text('公司 / 运营主体：老牧师')
          .fontSize(13)
          .fontColor(this.textColor())
          .width('100%')
        Text(`上次同步：${this.store.lastSyncedAt > 0 ? new Date(this.store.lastSyncedAt).toLocaleString() : '尚未同步'}`)
          .fontSize(12)
          .fontColor(this.subTextColor())
          .width('100%')

        Row({ space: 10 }) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(14)
                .fontColor([this.softButtonFg()])
              Text('《用户协议》')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.softButtonFg())
            }
          }
          .layoutWeight(1)
          .height(40)
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.openLegalDoc('agreement'))

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.shield_checkered'))
                .fontSize(14)
                .fontColor([this.softButtonFg()])
              Text('《隐私政策》')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.softButtonFg())
            }
          }
          .layoutWeight(1)
          .height(40)
          .backgroundColor(this.softButtonBg())
          .onClick(() => this.openLegalDoc('privacy'))
        }
        .width('100%')
        .padding({ top: 4 })
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .backgroundColor(this.cardBackground())
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .systemMaterial(this.cardMat())
    }
    .width('100%')
  }

  build() {
    Stack() {
      Column() {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18)
            .fontColor([this.textColor()])
        }
        .width(38)
        .height(38)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText(this.activeSection.length > 0 ? '返回设置主页' : '返回')
        .onClick(() => this.handleBackAction())

        Text(this.sectionTitleText())
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (this.activeSection.length > 0) {
          Button({ type: ButtonType.Capsule }) {
            Text('保存设置')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .height(36)
          .padding({ left: 16, right: 16 })
          .backgroundColor(accentFill(this.dark()))
          .onClick(() => this.saveSettings('设置已保存'))
        } else {
          Row({ space: 8 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.questionmark_circle'))
                .fontSize(17)
                .fontColor([this.textColor()])
            }
            .width(36)
            .height(36)
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .accessibilityText('新手向导')
            .accessibilityDescription('新手向导')
            .onClick(() => this.onTutorial())

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(17)
                .fontColor([this.textColor()])
            }
            .width(36)
            .height(36)
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .accessibilityText('全站搜索')
            .accessibilityDescription('全站搜索')
            .onClick(() => this.store.beginGlobalSearch(''))
          }
        }
      }
      .width('100%')
      .padding({ left: 14, right: 16, top: 14, bottom: 10 })

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11)
          .fontColor(this.message.indexOf('失败') >= 0 || this.message.indexOf('超时') >= 0
            ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
          .width('100%')
          .padding({ left: 18, right: 18, bottom: 8 })
          .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }

      Scroll() {
        Column({ space: 12 }) {
          if (this.activeSection === '') {
            Column() {
              this.hubContent()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else if (this.activeSection === 'accounts') {
            Column() {
              this.accountsSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else if (this.activeSection === 'appearance') {
            Column() {
              this.appearanceSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else if (this.activeSection === 'academic') {
            Column() {
              this.academicSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else if (this.activeSection === 'reminders') {
            Column() {
              this.remindersSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else if (this.activeSection === 'watch') {
            Column() {
              this.watchSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          } else {
            Column() {
              this.aboutSubpage()
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 2, bottom: 108 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 24 })
        .onActionEnd((event: GestureEvent) => {
          if (this.activeSection.length === 0 || this.legalDocVisible) {
            return;
          }
          const dx = event.offsetX;
          const dy = event.offsetY;
          if (dx > 90 && Math.abs(dx) > Math.abs(dy) * 1.5) {
            this.handleBackAction();
          }
        })
    )

      if (this.legalDocVisible) {
        Column() {
          LegalDocumentView({
            dark: this.dark(),
            immersive: this.immersive(),
            initialDoc: this.legalDocKind,
            onClose: () => this.closeLegalDoc()
          })
        }
        .width('100%')
        .height('100%')
        .padding({ bottom: 82 })
        .backgroundColor(sheetBg(this.dark(), this.immersive()))
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
