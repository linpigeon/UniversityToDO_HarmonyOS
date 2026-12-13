import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { curves, uiMaterial } from '@kit.ArkUI';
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
import { clearSourceCookies } from './AccountLoginView';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  immersiveHardwareHint,
  sheetBg,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';
import { LegalDocKind, LegalDocumentView } from './LegalDocumentView';
import { academicYearOptions, parseTermDate, termDateText } from '../service/AcademicPicker';

@Component
export struct SettingsView {
  @ObjectLink store: AppStore;
  onBack: () => void = () => {};
  onLogin: (source: string) => void = () => {};
  onTutorial: () => void = () => {};

  @Link @Watch('onActiveSectionChanged') activeSection: string;
  @State private message: string = '';
  @State private notificationMessage: string = '';
  @State private pushMessage: string = '';
  @State private watchMessage: string = '';
  @State private liveViewHint: string = '';
  @State private wallpaperTransparencyDraft: number = 0;
  @State private dueSoonText: string = '60';
  @State private backupBusy: boolean = false;
  @State private confirmLogoutSource: string = '';
  @State private cloudPushConfirmVisible: boolean = false;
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
    this.store.refreshNotificationStatus();
  }

  private onActiveSectionChanged(): void {
    if (this.activeSection.length === 0) {
      this.confirmLogoutSource = '';
      this.cloudPushConfirmVisible = false;
      this.legalDocVisible = false;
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
    return this.appVersionLabel();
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
      this.confirmLogoutSource = '';
      this.cloudPushConfirmVisible = false;
      this.dueSoonText = `${this.store.settings.dueSoonMinutes}`;
      this.wallpaperTransparencyDraft = this.store.settings.wallpaperTransparency;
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

  private async chooseWallpaper(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['图片|.jpg,.jpeg,.png,.webp'];
      const documentPicker = new picker.DocumentViewPicker(getContext(this) as common.UIAbilityContext);
      const uris = await documentPicker.select(options);
      if (uris.length === 0) return;
      await this.store.chooseWallpaper(uris[0]);
      this.message = '壁纸已保存';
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
          this.message = '请选择学期第一周的星期一';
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
    this.message = '正在保存…';
    this.store.updateSettings().then((message: string) => {
      this.message = message.length > 0 ? message : '设置已保存';
      if (message.length === 0 && toastText.length > 0) {
        this.store.showToast(toastText);
      }
    }).catch((error: Error) => {
      this.message = `保存设置失败：${error.message}`;
    });
  }

  private goToJwImport(): void {
    const url = this.store.settings.jwUrl.trim();
    if (url.length === 0 || !url.startsWith('https://')) {
      this.message = '请先填写以 https:// 开头的正方教务登录页地址';
      this.store.showToast('请先填写 https:// 教务地址');
      return;
    }
    this.store.updateSettings().then((err: string) => {
      if (err.length > 0) {
        this.message = err;
        return;
      }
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
      if (source !== 'jw') {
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
          Text(`账密：${this.store.hasCredential(source) ? '已保存' : '未保存'} · Cookie：${this.store.hasSession(source) ? '已保存' : '未保存'}`)
            .fontSize(10)
            .fontColor(this.hintTextColor())
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.platformStatusCapsule(this.store.hasSession(source))
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (source === 'jw') {
        Text('填写学校正方教务的登录页 https 地址。保存后在课表页点“导入”或考试成绩页打开登录。')
          .fontSize(11)
          .fontColor(this.hintTextColor())
          .lineHeight(17)
          .width('100%')
        TextInput({ text: this.store.settings.jwUrl, placeholder: 'https://jw.example.edu.cn/' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .fontSize(12)
          .height(44)
          .onChange((value: string) => this.store.settings.jwUrl = value)
      }

      Row({ space: 10 }) {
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

  @Builder
  accountsSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        this.cardHeading('个人资料', '用于侧边栏与设置页展示的自定义名称与学校学号信息。')
        TextInput({ text: this.store.settings.customUserName, placeholder: '显示名称' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .onChange((value: string) => this.store.settings.customUserName = value)
        TextInput({ text: this.store.settings.customUserSubtitle, placeholder: '学校 / 学号' })
          .fontColor(this.textColor())
          .placeholderColor(this.hintTextColor())
          .backgroundColor(this.inputBackground())
          .borderRadius(16)
          .height(44)
          .onChange((value: string) => this.store.settings.customUserSubtitle = value)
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
        this.cardHeading('学习与校园平台', '所有平台登录均为可选项，无需登录即可使用本地待办、本地课表与提醒功能。默认通过官方页面登录并保存加密会话，也可在登录页使用账密或 Cookie 登录。')
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 4 })

      this.accountCard('ykt', '长江雨课堂', '课程作业、考试进度与公告', '雨')
      this.accountCard('chaoxing', '学习通（超星）', '作业、考试与课程未完成任务点', '通')
      this.accountCard('pigai', '批改网（句酷）', '未完成作文', '批')
      this.accountCard('jw', '正方教务系统', '课表导入、考试安排与成绩查询', '教')
      this.accountCard('water', '学校统一认证', '宿舍水费账单与统一认证会话', '水')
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
            Text('开启后卡片、悬浮底栏与抽屉呈现实时磨砂透光质感；关闭后切为高对比度纯净不透明实底')
              .fontSize(12)
              .fontColor(this.subTextColor())
              .lineHeight(18)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.immersiveGlassEnabled })
            .onChange((value: boolean) => {
              this.store.setImmersiveGlass(value).then((err: string) => {
                if (err.length > 0) {
                  this.message = err;
                  this.store.showToast(err);
                } else {
                  this.store.showToast(value ? '已开启沉浸光感材质' : '已切换为纯净高对比模式');
                }
              });
            })
        }
        .width('100%')

        Text(immersiveHardwareHint())
          .fontSize(11)
          .fontColor(this.hintTextColor())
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
        this.cardHeading('主题模式', '选择应用界面的明暗外观，实时生效。')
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
        this.cardHeading('自定义壁纸', '设置应用全局背景壁纸并调节透明度。')
        Row({ space: 10 }) {
          this.softActionButton('选择壁纸', true, () => { this.chooseWallpaper(); })
          this.softActionButton('清除壁纸', this.store.wallpaperUri().length > 0, () => {
            this.store.clearWallpaper().then(() => {
              this.message = '壁纸已清除';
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
        this.cardHeading('学期设置', '当前课表所属学年、学期及第一周周一日期。')
        Row({ space: 8 }) {
          Select(academicYearOptions())
            .value(`${Math.floor(this.store.settings.term / 100)}–${Math.floor(this.store.settings.term / 100) + 1}`)
            .selected(2100 - Math.floor(this.store.settings.term / 100))
            .fontColor(this.textColor())
            .selectedOptionFontColor(accentPrimary(this.dark()))
            .optionFontColor(this.textColor())
            .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
            .menuBackgroundBlurStyle(cardBlur(this.immersive()))
            .layoutWeight(1)
            .onSelect((index: number) => {
              this.store.settings.term = (2100 - index) * 100 +
                Math.max(1, Math.min(3, this.store.settings.term % 100));
              this.saveSettings('学年已更新');
            })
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
        .width('100%')

        Text('学期第一周周一，用于计算当前周、今日课程和本学期水费。')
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
        this.cardHeading('自动同步间隔', '前台及系统后台调度同步（分钟，0 表示关闭，其余为 5–1440，后台最短 20 分钟）。')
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
        this.cardHeading('待办列表偏好', '控制作业视图的隐藏、分组与排序方式。')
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
          Select([{ value: '不分组' }, { value: '按来源' }, { value: '按课程' }, { value: '按优先程度' }])
            .value(['不分组', '按来源', '按课程', '按优先程度'][this.store.settings.listGroupModeIndex])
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
                this.message = message;
              }).catch((error: Error) => {
                const errText = `实况窗预览失败：${error.message}`;
                this.liveViewHint = errText;
                this.message = errText;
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
                this.message = message;
              }).catch((error: Error) => {
                const errText = `实况窗预览失败：${error.message}`;
                this.liveViewHint = errText;
                this.message = errText;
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
              this.message = message;
            }).catch((error: Error) => {
              const errText = `结束实况窗预览失败：${error.message}`;
              this.liveViewHint = errText;
              this.message = errText;
            });
          })

        if (this.liveViewHint.length > 0) {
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
        this.cardHeading('上课与待办提醒', '课前提醒提前量支持快捷预设或自定义分钟数。')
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

        Text('上课前提醒由云端通过华为 Push Kit 发送；课程实况窗仍由本机维护。')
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

        if (this.store.notificationEnabled) {
          Text('系统通知已开启，云端可通过华为 Push Kit 发送提醒。')
            .fontSize(11)
            .fontColor(accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        } else {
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
          Text('仅用于 AGC 调试测试，请勿分享给他人。只有主动启用云推送时才会上传到下方配置的服务端。')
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
          '启用后，应用会把 Push Token、平台 Cookie、课表、待办、完成状态和提醒规则上传到你指定的 HTTPS 服务端，由服务端通过华为 Push Kit 发送作业、截止、逾期、上课及水电提醒。账密不会上传。'
        )
        TextInput({ text: this.store.settings.cloudPushUrl, placeholder: 'https://push.example.com' })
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

        if (this.store.settings.cloudPushEnabled) {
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

        Text(this.store.cloudPushStatus)
          .fontSize(11)
          .fontColor(this.store.cloudPushStatus.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : this.hintTextColor())
          .lineHeight(18)
          .width('100%')

        if (this.pushMessage.length > 0) {
          Text(this.pushMessage)
            .fontSize(11)
            .fontColor(this.pushMessage.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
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
    }
    .width('100%')
  }

  @Builder
  watchSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        this.cardHeading('GT6 手表伴随端', '通过 Wear Engine 同步今日课程与待办。手表完成事项只改变本地勾选状态，不会修改远端平台。')
        Text(this.store.watchStatus)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.watchStatus.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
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

        if (this.watchMessage.length > 0) {
          Text(this.watchMessage)
            .fontSize(11)
            .fontColor(this.watchMessage.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }

        Text('需先在 AGC 申请 Wear Engine，并配置 module.json5 的 client_id。手表“连接”页还需填写手机端证书指纹。同步内容仅包含课程、待办标题和截止时间，不包含 Cookie 或账号密码。')
          .fontSize(11)
          .fontColor(this.hintTextColor())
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
  aboutSubpage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        this.cardHeading(
          '数据备份',
          '跨设备备份包含设置、待办、课表、成绩和水电费缓存，不包含 Cookie、账号密码或 Push Token。支持导入 Windows/Android 的非敏感 JSON 备份，加密会话会安全跳过。'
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
        this.cardHeading('使用帮助', '了解学期设置、平台登录和课表导入。')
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
          Column({ space: 4 }) {
            Text('启动时自动检查更新')
              .fontSize(13)
              .fontColor(this.textColor())
            Text('优先应用市场，GitCode / GitHub 作为备用；安装由系统确认。')
              .fontSize(11)
              .fontColor(this.hintTextColor())
              .lineHeight(17)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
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
        Text('聚合雨课堂、学习通、批改网的作业与公告，同时提供自建待办、课表、搜索、星标和截止提醒。')
          .fontSize(13)
          .fontColor(this.subTextColor())
          .lineHeight(22)
          .width('100%')
        Text(`上次同步：${this.store.lastSyncedAt > 0 ? new Date(this.store.lastSyncedAt).toLocaleString() : '尚未同步'}`)
          .fontSize(12)
          .fontColor(this.subTextColor())
          .width('100%')
        Text('第三方平台接口为网页端非公开契约，站点变更可能影响同步。平台作业勾选只改变本地视图，不会篡改远端作答状态。')
          .fontSize(11)
          .fontColor(this.subTextColor())
          .lineHeight(19)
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
