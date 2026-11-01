import { AppStore } from '../viewmodel/AppStore';
import { TodoColors } from './Theme';
import { clearSourceCookies } from './AccountLoginView';
import { glassColor, glassMaterial } from './Glass';

@Component
export struct SettingsView {
  @ObjectLink store: AppStore;
  onBack: () => void = () => {};
  onLogin: (source: string) => void = () => {};
  @State private tab: number = 0;
  @State private message: string = '';
  @State private notificationMessage: string = '';
  @State private calendarMessage: string = '';
  @State private pushMessage: string = '';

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

  aboutToAppear(): void {
    this.store.refreshNotificationStatus();
    this.store.refreshCalendarPermissionStatus();
  }

  private selectTab(index: number): void {
    if (index < 0 || index > 3) {
      return;
    }
    this.tab = index;
    if (index === 2) {
      this.store.refreshNotificationStatus();
      this.store.refreshCalendarPermissionStatus();
    }
  }

  private requestNotifications(): void {
    this.notificationMessage = '正在请求通知授权…';
    this.store.enableNotifications().then((message: string) => {
      this.notificationMessage = message;
    }).catch((error: Error) => {
      this.notificationMessage = `开启通知失败：${error.message}`;
    });
  }

  private requestCalendarPermission(): void {
    this.calendarMessage = '正在请求日历权限…';
    this.store.enableCalendarReminders().then((message: string) => {
      this.calendarMessage = message;
    }).catch((error: Error) => {
      this.calendarMessage = `请求日历权限失败：${error.message}`;
    });
  }

  private openCalendarPermissionSettings(): void {
    this.calendarMessage = '正在打开日历权限设置…';
    this.store.openCalendarPermissionSettings().then((message: string) => {
      this.calendarMessage = message;
    }).catch((error: Error) => {
      this.calendarMessage = `打开日历权限设置失败：${error.message}`;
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

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
  }

  private saveSettings(): void {
    this.message = '正在保存…';
    this.store.updateSettings().then((message: string) => {
      this.message = message.length > 0 ? message : '设置已保存';
    }).catch((error: Error) => {
      this.message = `保存设置失败：${error.message}`;
    });
  }

  @Builder
  sectionTitle(value: string) {
    Text(value)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.textColor())
      .width('100%')
      .margin({ top: 10, bottom: 4 })
  }

  @Builder
  accountRow(source: string, name: string, description: string) {
    Column({ space: 9 }) {
      Row() {
        Column({ space: 4 }) {
          Text(name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(description)
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(this.store.hasSession(source) ? '已登录' : '未登录')
          .fontSize(11)
          .fontColor(this.store.hasSession(source) ? TodoColors.accent : TodoColors.tertiary)
      }
      .width('100%')
      Row({ space: 10 }) {
        Button(this.store.hasSession(source) ? '重新登录' : '登录')
          .layoutWeight(1)
          .fontSize(12)
          .fontColor(Color.White)
          .backgroundColor(TodoColors.accent)
          .borderRadius(12)
          .systemMaterial(glassMaterial(this.store.isDark()))
          .onClick(() => this.onLogin(source))
        if (this.store.hasSession(source)) {
          Button('退出')
            .layoutWeight(1)
            .fontSize(12)
            .fontColor(this.textColor())
            .backgroundColor(glassColor(this.store.isDark()))
            .borderRadius(12)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => {
              clearSourceCookies(source);
              this.store.logout(source);
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(glassColor(this.store.isDark()))
    .borderRadius(16)
    .shadow({ radius: 10, color: this.store.isDark() ? '#16000000' : '#0D000000', offsetY: 3 })
    .systemMaterial(glassMaterial(this.store.isDark()))
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 2 }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(16)
              .fontColor([this.textColor()])
            Text('返回')
              .fontSize(12)
              .fontColor(this.textColor())
          }
          .padding({ left: 4, right: 8 })
          .height(32)
        }
        .backgroundColor(Color.Transparent)
        .borderRadius(8)
        .accessibilityText('返回')
        .onClick(() => this.onBack())
        Text('设置')
          .fontSize(23)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
        Blank()
        Button('保存设置')
          .fontSize(12)
          .fontColor(Color.White)
          .backgroundColor(TodoColors.accent)
          .borderRadius(12)
          .systemMaterial(glassMaterial(this.store.isDark()))
          .onClick(() => this.saveSettings())
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 14, bottom: 10 })

      Row({ space: 6 }) {
        ForEach(['账号', '偏好', '提醒', '关于'], (label: string, index: number) => {
          Button(label)
            .layoutWeight(1)
            .fontSize(12)
            .fontColor(this.tab === index ? TodoColors.accent : this.textColor())
            .backgroundColor(this.tab === index
              ? (this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft) : Color.Transparent)
            .borderRadius(10)
            .systemMaterial(glassMaterial(this.store.isDark()))
            .onClick(() => this.selectTab(index))
        }, (label: string) => label)
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(glassColor(this.store.isDark()))
      .borderRadius(14)
      .margin({ left: 16, right: 16, bottom: 10 })

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11)
          .fontColor(this.message.indexOf('失败') >= 0 || this.message.indexOf('超时') >= 0
            ? TodoColors.overdue : TodoColors.accent)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }

      Scroll() {
        Column({ space: 12 }) {
          if (this.tab === 0) {
            this.sectionTitle('平台账号')
            Text('登录在官方页面内完成，应用只保存会话 Cookie，不保存账号密码。未登录也可使用全部本地功能。')
              .fontSize(12)
              .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
              .lineHeight(20)
              .width('100%')
            this.accountRow('ykt', '长江雨课堂', '课程作业、考试进度与公告')
            this.accountRow('chaoxing', '学习通（超星）', '作业、考试与课程未完成任务点')
            this.accountRow('pigai', '批改网（句酷）', '未完成作文')
            this.sectionTitle('教务系统（课表导入）')
            Text('填写学校正方教务的登录页 https 地址。保存后在课表页点“导入”打开页面，登录并切到课表查询页再抓取。只保存网址，不保存账号密码。')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
              .lineHeight(18)
              .width('100%')
            TextInput({ text: this.store.settings.jwUrl, placeholder: 'https://jw.example.edu.cn/' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .fontSize(12)
              .onChange((value: string) => this.store.settings.jwUrl = value)
          } else if (this.tab === 1) {
            this.sectionTitle('个人资料')
            TextInput({ text: this.store.settings.customUserName, placeholder: '显示名称' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .onChange((value: string) => this.store.settings.customUserName = value)
            TextInput({ text: this.store.settings.customUserSubtitle, placeholder: '学校 / 学号' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .onChange((value: string) => this.store.settings.customUserSubtitle = value)
            this.sectionTitle('外观')
            Row() {
              Text('主题')
                .fontSize(13)
                .fontColor(this.textColor())
              Blank()
              Select([{ value: '浅色' }, { value: '深色' }, { value: '跟随系统' }])
                .value(['浅色', '深色', '跟随系统'][this.store.settings.themeModeIndex])
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
                .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
                .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
                .onSelect((index: number) => {
                  this.store.settings.themeModeIndex = index;
                  this.saveSettings();
                })
            }
            .width('100%')
            this.sectionTitle('列表')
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
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
                .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
                .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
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
                .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
                .selectedOptionFontColor(this.store.systemDark ? TodoColors.accentDark : TodoColors.accent)
                .optionFontColor(this.store.systemDark ? TodoColors.textDark : TodoColors.text)
                .menuBackgroundColor(this.store.systemDark ? TodoColors.surfaceDark : TodoColors.surface)
                .onSelect((index: number) => {
                  this.store.settings.listSortModeIndex = index;
                  this.saveSettings();
                })
            }
            .width('100%')
            this.sectionTitle('同步')
            Text('前台及系统后台调度同步（分钟，0 表示关闭，其余为 5–1440，后台最短 20 分钟）')
              .fontSize(12)
              .fontColor(TodoColors.tertiary)
              .width('100%')
            TextInput({ text: `${this.store.settings.autoRefreshMinutes}` })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .type(InputType.Number)
              .onChange((value: string) => this.store.settings.autoRefreshMinutes = Number(value) || 0)
            if (this.store.backgroundSyncStatus.length > 0) {
              Text(this.store.backgroundSyncStatus)
                .fontSize(11)
                .fontColor(this.store.backgroundSyncStatus.indexOf('失败') >= 0 ? TodoColors.overdue : TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            }
            this.sectionTitle('学期')
            Text('学期第一周周一（YYYY-MM-DD），用于计算当前周和今日课程。')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
              .width('100%')
            TextInput({ text: this.store.settings.termStartDate, placeholder: '例如：2026-09-07' })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .onChange((value: string) => this.store.settings.termStartDate = value)
          } else if (this.tab === 2) {
            this.sectionTitle('系统通知')
            Row({ space: 8 }) {
              Text(this.store.notificationStatusChecked
                ? (this.store.notificationEnabled ? '通知状态：已开启' : '通知状态：未开启')
                : '通知状态：未知')
                .fontSize(12)
                .fontColor(this.store.notificationEnabled ? TodoColors.accent : TodoColors.tertiary)
                .layoutWeight(1)
              Button('刷新状态')
                .fontSize(11)
                .fontColor(TodoColors.accent)
                .backgroundColor(Color.Transparent)
                .onClick(() => this.store.refreshNotificationStatus())
            }
            .width('100%')
            if (this.store.notificationEnabled) {
              Text('系统通知已开启，提醒将由系统后台代理在到点时触发。')
                .fontSize(11)
                .fontColor(TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            } else {
              Button('开启系统通知')
                .fontSize(12)
                .fontColor(Color.White)
                .backgroundColor(TodoColors.accent)
                .borderRadius(6)
                .width('100%')
                .onClick(() => this.requestNotifications())
            }
            Button('打开通知设置')
              .fontSize(12)
              .fontColor(TodoColors.accent)
              .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
              .borderRadius(6)
              .width('100%')
              .onClick(() => this.openNotificationSettings())
            if (this.notificationMessage.length > 0) {
              Text(this.notificationMessage)
                .fontSize(11)
                .fontColor(this.notificationMessage.indexOf('失败') >= 0 || this.notificationMessage.indexOf('拒绝') >= 0
                  ? TodoColors.overdue : TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            }
            this.sectionTitle('日历提醒（备用）')
            Row({ space: 8 }) {
              Text(this.store.calendarPermissionChecked
                ? (this.store.calendarPermissionGranted ? '日历权限：已开启' : '日历权限：未开启')
                : '日历权限：未知')
                .fontSize(12)
                .fontColor(this.store.calendarPermissionGranted ? TodoColors.accent : TodoColors.tertiary)
                .layoutWeight(1)
              Button('刷新状态')
                .fontSize(11)
                .fontColor(TodoColors.accent)
                .backgroundColor(Color.Transparent)
                .onClick(() => this.store.refreshCalendarPermissionStatus())
            }
            .width('100%')
            Text('当系统后台代理提醒不可用时，提醒会写入应用专属本地日历“大学事项”；仅在该日历内读写，不读取或修改其他日历。')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
              .lineHeight(18)
              .width('100%')
            if (!this.store.calendarPermissionGranted) {
              Button('开启日历提醒')
                .fontSize(12)
                .fontColor(Color.White)
                .backgroundColor(TodoColors.accent)
                .borderRadius(6)
                .width('100%')
                .onClick(() => this.requestCalendarPermission())
              Button('打开日历权限设置')
                .fontSize(12)
                .fontColor(TodoColors.accent)
                .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
                .borderRadius(6)
                .width('100%')
                .onClick(() => this.openCalendarPermissionSettings())
            }
            if (this.store.calendarReminderActive) {
              Text('系统日历提醒已开启（设备未开放后台代理提醒）')
                .fontSize(11)
                .fontColor(TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            }
            if (this.calendarMessage.length > 0) {
              Text(this.calendarMessage)
                .fontSize(11)
                .fontColor(this.calendarMessage.indexOf('失败') >= 0 || this.calendarMessage.indexOf('未') >= 0
                  ? TodoColors.overdue : TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            }
            this.sectionTitle('华为 Push Kit')
            Row({ space: 8 }) {
              Text(this.pushStatusText())
                .fontSize(12)
                .fontColor(this.store.pushTokenStatus === 2 ? TodoColors.accent : TodoColors.tertiary)
                .layoutWeight(1)
              Button('刷新')
                .fontSize(11)
                .fontColor(TodoColors.accent)
                .backgroundColor(Color.Transparent)
                .onClick(() => this.refreshPush())
            }
            .width('100%')
            if (this.store.pushTokenStatus === 2 && this.store.pushTokenMasked.length > 0) {
              Text(`Token 末4位：${this.store.pushTokenMasked}`)
                .fontSize(12)
                .fontColor(this.textColor())
                .width('100%')
              Button('复制调试 Token')
                .fontSize(12)
                .fontColor(TodoColors.accent)
                .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
                .borderRadius(6)
                .width('100%')
                .onClick(() => this.copyPush())
              Text('仅用于 AGC 调试测试，请勿分享给他人；当前版本不上传服务端。')
                .fontSize(11)
                .fontColor(TodoColors.tertiary)
                .lineHeight(18)
                .width('100%')
            }
            if (this.store.pushTokenMessage.length > 0) {
              Text(this.store.pushTokenMessage)
                .fontSize(11)
                .fontColor(TodoColors.overdue)
                .lineHeight(18)
                .width('100%')
            }
            if (this.pushMessage.length > 0) {
              Text(this.pushMessage)
                .fontSize(11)
                .fontColor(this.pushMessage.indexOf('失败') >= 0 ? TodoColors.overdue : TodoColors.accent)
                .lineHeight(18)
                .width('100%')
            }
            this.sectionTitle('截止提醒')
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
            Text('提前量（分钟，5–1440）')
              .fontSize(12)
              .fontColor(TodoColors.tertiary)
              .width('100%')
            TextInput({ text: `${this.store.settings.dueSoonMinutes}` })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .type(InputType.Number)
              .onChange((value: string) => this.store.settings.dueSoonMinutes = Number(value) || 60)
            this.sectionTitle('作业提醒')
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
            this.sectionTitle('逾期摘要')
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
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .onChange((value: string) => this.store.settings.overdueDigestTime = value)
            this.sectionTitle('上课提醒')
            Text('提前量（分钟，0 表示关闭）')
              .fontSize(12)
              .fontColor(TodoColors.tertiary)
              .width('100%')
            TextInput({ text: `${this.store.settings.classReminderMinutes}` })
              .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
              .placeholderColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.tertiary)
              .type(InputType.Number)
              .onChange((value: string) => this.store.settings.classReminderMinutes = Number(value) || 0)
            Text('提醒依赖系统后台代理能力。若系统未授权，应用内倒计时仍可使用。')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
              .lineHeight(19)
              .width('100%')
          } else {
            this.sectionTitle('大学事项综合待办')
            Text('HarmonyOS 原生版 · v1.0.0')
              .fontSize(13)
              .fontColor(TodoColors.accent)
              .width('100%')
            Text('聚合雨课堂、学习通、批改网的作业与公告，同时提供自建待办、课表、搜索、星标和截止提醒。')
              .fontSize(13)
              .fontColor(this.textColor())
              .lineHeight(22)
              .width('100%')
            Text(`上次同步：${this.store.lastSyncedAt > 0 ? new Date(this.store.lastSyncedAt).toLocaleString() : '尚未同步'}`)
              .fontSize(12)
              .fontColor(TodoColors.tertiary)
              .width('100%')
            Text('第三方平台接口为网页端非公开契约，站点变更可能影响同步。平台作业勾选只改变本地视图，不会篡改远端作答状态。')
              .fontSize(11)
              .fontColor(TodoColors.tertiary)
              .lineHeight(19)
              .width('100%')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 18, right: 18, bottom: 32 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 24 })
        .onActionEnd((event: GestureEvent) => {
          const dx = event.offsetX;
          const dy = event.offsetY;
          if (Math.abs(dx) < 90 || Math.abs(dx) <= Math.abs(dy) * 1.5) {
            return;
          }
          this.selectTab(dx < 0 ? this.tab + 1 : this.tab - 1);
        })
    )
    .linearGradient({
      angle: 145,
      colors: this.store.isDark()
        ? [['#172033', 0], ['#232323', 0.55], ['#241E2D', 1]]
        : [['#EAF3FF', 0], ['#FAF9F8', 0.55], ['#F6F1FC', 1]]
    })
  }
}
