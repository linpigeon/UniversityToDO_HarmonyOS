import { curves } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { WaterService } from '../service/WaterService';
import { WebSessionService } from '../service/WebSessionService';
import { CAMPUS_SSO_URLS, isPollutedSsoUrl } from '../service/CookieJar';
import { WaterBill } from '../model/Utility';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  overduePrimary,
  textPrimary,
  textSecondary
} from './Theme';
import {
  cardBg,
  cardBlur,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  sheetBlur,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';
import { waterLoginScript } from '../service/WaterLoginScript';

@Component
export struct WaterWebView {
  @ObjectLink store: AppStore;
  @Prop bottomPadding: number = 82;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private timer: number = -1;
  private closeTimer: number = -1;
  private disposed: boolean = false;
  private attempts: number = 0;
  private allBills: WaterBill[] = [];
  private lastRaw: string = '';
  private historyPages: number = 0;
  private historyWaits: number = 0;
  private seenPageSigs: Set<string> = new Set<string>();
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private credentialOpen: boolean = false;
  @State private credentialBusy: boolean = false;
  @State private accountInput: string = '';
  @State private passwordInput: string = '';
  @State private message: string = '';

  aboutToAppear(): void {
    WebSessionService.restore(CAMPUS_SSO_URLS, this.store.sessionForWeb('water'));
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.busy = false;
    this.passwordInput = '';
    this.stopTimer();
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
    let currentUrl = '';
    try {
      currentUrl = this.controller.getUrl() ?? '';
    } catch (_) {
    }
    const cookie = WebSessionService.captureIncremental(
      CAMPUS_SSO_URLS,
      this.store.sessionForWeb('water'),
      currentUrl,
      isPollutedSsoUrl,
      'https://mapp.zcst.edu.cn'
    );
    if (cookie.length > 0) {
      this.store.adoptSession('water', cookie).catch(() => {});
      WebSessionService.flush();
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

  private saveCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.saveCredential('water', this.accountInput, this.passwordInput).then(() => {
      this.passwordInput = '';
      this.message = '统一认证账密已保存到本机安全存储';
    }).catch((error: Error) => this.message = `保存失败：${error.message}`)
      .finally(() => this.credentialBusy = false);
  }

  private removeCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.removeCredential('water').then(() => {
      this.accountInput = '';
      this.passwordInput = '';
      this.message = '已删除保存的统一认证账密';
    }).catch((error: Error) => this.message = `删除失败：${error.message}`)
      .finally(() => this.credentialBusy = false);
  }

  private directLogin(): void {
    if (this.credentialBusy || this.busy) return;
    if (!this.ready) {
      this.message = '页面尚未加载完成，请稍候';
      return;
    }
    this.credentialBusy = true;
    this.store.readCredential('water').then((credential) => {
      if (this.disposed || !this.ready) return;
      if (credential === null) throw new Error('请先保存统一认证账密');
      try {
        this.controller.runJavaScript(waterLoginScript(credential.account, credential.password),
          (error: BusinessError, result: string) => {
            if (this.disposed) return;
            if (error) {
              this.message = `登录失败：${error.message}`;
            } else if ((result ?? '').indexOf('submitted') >= 0) {
              this.message = '已提交登录；如需验证码请在页面继续';
            } else {
              this.message = '请先进入学校统一认证登录页，或手动完成登录';
            }
          });
      } catch (_) {
        if (!this.disposed) {
          this.message = '当前页面无法执行填充脚本，请手动登录';
        }
      }
    }).catch((error: Error) => {
      if (!this.disposed) {
        this.message = `登录失败：${error.message}`;
      }
    }).finally(() => {
      if (!this.disposed) {
        this.credentialBusy = false;
      }
    });
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private fail(message: string): void {
    this.stopTimer();
    this.busy = false;
    this.message = message;
  }

  private read(): void {
    if (!this.ready || this.busy) {
      if (!this.ready) {
        this.message = '页面尚未加载完成，请稍候';
      }
      return;
    }
    this.busy = true;
    this.attempts = 0;
    this.allBills = [];
    this.lastRaw = '';
    this.historyPages = 0;
    this.historyWaits = 0;
    this.seenPageSigs.clear();
    this.message = '正在读取最近一期水费账单…';
    try {
      this.controller.runJavaScript(WaterService.resetScript, () => {
        if (!this.disposed && this.busy) {
          this.poll();
        }
      });
    } catch (_) {
      this.poll();
    }
  }

  private shouldFetchMoreCurrentTerm(pageBills: WaterBill[]): boolean {
    if (this.store.settings.showWaterHistory || this.historyPages >= 20 || pageBills.length === 0) {
      return false;
    }
    const semesterStart = WaterService.normalizeDate(this.store.settings.termStartDate);
    if (semesterStart.length === 0) {
      return false;
    }
    let hasParseable = false;
    for (const bill of pageBills) {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      if (billDate.length === 0) {
        continue;
      }
      hasParseable = true;
      if (billDate < semesterStart) {
        return false;
      }
    }
    return hasParseable;
  }

  private poll(): void {
    this.stopTimer();
    if (this.disposed || !this.busy) {
      return;
    }
    this.attempts++;
    if (this.attempts > 160) {
      this.fail('水费查询超时，请确认统一认证已完成');
      return;
    }
    try {
      this.controller.runJavaScript(WaterService.readyScript, (error: BusinessError, state: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.fail(`读取水费页面失败：${error.message}`);
          return;
        }
        const normalized = (state ?? '').trim().replace(/^"|"$/g, '');
        if (normalized === 'login') {
          this.message = '请在当前页面完成统一认证登录，之后会自动继续读取';
          this.timer = setTimeout(() => this.poll(), 500);
          return;
        }
        if (normalized !== 'ready') {
          this.message = normalized === 'paging' ? '正在切换到最近账期…' : '等待水费表格加载…';
          this.timer = setTimeout(() => this.poll(), 400);
          return;
        }
        this.readTable();
      });
    } catch (_) {
      this.timer = setTimeout(() => this.poll(), 500);
    }
  }

  private readTable(): void {
    if (this.disposed) {
      return;
    }
    try {
      this.controller.runJavaScript(WaterService.readAllDataTablesScript, (dtError: BusinessError, dtRaw: string) => {
        if (this.disposed) {
          return;
        }
        const dtBills = dtError ? [] : WaterService.parsePage(dtRaw ?? '');
        try {
          this.controller.runJavaScript(WaterService.readTableScript, (error: BusinessError, raw: string) => {
            if (this.disposed) {
              return;
            }
            if (error && dtBills.length === 0) {
              this.fail(`读取水费表格失败：${error.message}`);
              return;
            }
            const domBills = error ? [] : WaterService.parsePage(raw ?? '');
            if (dtBills.length > 0 && dtBills.length > domBills.length) {
              this.allBills = dtBills;
              this.finish();
              return;
            }
            const bills = dtBills.length >= domBills.length && dtBills.length > 0 ? dtBills : domBills;
            if (bills.length === 0) {
              this.fail('未读取到水费记录，请确认账单页已加载');
              return;
            }
            this.allBills = bills;
            this.lastRaw = raw ?? '';
            if (this.lastRaw.length > 0) {
              this.seenPageSigs.add(this.lastRaw);
            }
            this.historyPages = 0;
            this.historyWaits = 0;
            if (this.store.settings.showWaterHistory || this.shouldFetchMoreCurrentTerm(bills)) {
              this.message = this.store.settings.showWaterHistory
                ? '正在读取往期水费…'
                : '正在读取本学期更多水费…';
              this.previousPage();
              return;
            }
            this.finish();
          });
        } catch (_) {
          if (dtBills.length > 0) {
            this.allBills = dtBills;
            this.finish();
          } else {
            this.fail('当前页面无法读取水费表格');
          }
        }
      });
    } catch (_) {
      this.fail('当前页面无法读取水费表格');
    }
  }

  private previousPage(): void {
    if (this.disposed) {
      return;
    }
    if (this.historyPages >= 100) {
      this.finish();
      return;
    }
    try {
      this.controller.runJavaScript(WaterService.previousPageScript, (error: BusinessError, state: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.finish();
          return;
        }
        const normalized = (state ?? '').trim().replace(/^"|"$/g, '');
        if (normalized !== 'previous') {
          this.finish();
          return;
        }
        this.historyPages++;
        this.historyWaits = 0;
        this.timer = setTimeout(() => this.readPreviousPage(), 500);
      });
    } catch (_) {
      this.finish();
    }
  }

  private readPreviousPage(): void {
    if (this.disposed) {
      return;
    }
    try {
      this.controller.runJavaScript(WaterService.readTableScript, (error: BusinessError, raw: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.finish();
          return;
        }
        const current = raw ?? '';
        if (current === this.lastRaw || this.seenPageSigs.has(current)) {
          if (this.historyWaits < 15) {
            this.historyWaits++;
            this.timer = setTimeout(() => this.readPreviousPage(), 400);
            return;
          }
          this.finish();
          return;
        }
        this.seenPageSigs.add(current);
        const parsed = WaterService.parsePage(current);
        this.allBills = this.allBills.concat(parsed);
        this.lastRaw = current;
        this.message = this.store.settings.showWaterHistory
          ? `正在读取往期水费，已收集 ${this.allBills.length} 条…`
          : `正在读取本学期水费，已收集 ${this.allBills.length} 条…`;
        if (!this.store.settings.showWaterHistory && !this.shouldFetchMoreCurrentTerm(parsed)) {
          this.finish();
          return;
        }
        this.previousPage();
      });
    } catch (_) {
      this.finish();
    }
  }

  private finish(): void {
    if (this.disposed) {
      return;
    }
    const semesterStart = WaterService.normalizeDate(this.store.settings.termStartDate);
    const mergedAll = WaterService.mergeBills(
      this.allBills
        .concat(this.store.waterCache.latestBills)
        .concat(this.store.waterCache.historyBills)
    );
    const split = WaterService.splitCurrentAndHistory(mergedAll, semesterStart);
    const latest = split.current;
    const historyToSave = split.history;
    this.store.saveWaterBills(latest, historyToSave).then((message: string) => {
      if (this.disposed) {
        return;
      }
      if (message.length > 0) {
        this.fail(message);
        return;
      }
      this.stopTimer();
      this.busy = false;
      const onlyHistory = latest.length === 0 && historyToSave.length > 0 && semesterStart.length > 0;
      this.message = onlyHistory
        ? `已读取 ${historyToSave.length} 条往期账单，本学期（${semesterStart} 起）暂无新账单`
        : `已读取 ${latest.length} 条本学期、${historyToSave.length} 条往期水费`;
      this.closeTimer = setTimeout(() => {
        if (!this.disposed) {
          this.onClose();
        }
      }, onlyHistory ? 1200 : 500);
    }).catch((reason: Error) => {
      if (!this.disposed) {
        this.fail(`保存水费失败：${reason.message}`);
      }
    });
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(17)
            .fontColor([this.textColor()])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('返回')
        .onClick(() => this.onClose())
        Text('查询水费')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Button(this.credentialOpen ? '收起' : '账密', { type: ButtonType.Capsule })
          .height(32)
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
              this.credentialOpen = !this.credentialOpen;
            });
          })
      }
      .width('100%')
      .padding({ left: 8, right: 14, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      if (this.credentialOpen) {
        Column() {
          Column({ space: 8 }) {
            Text('账密仅加密存本机')
              .fontSize(10)
              .fontColor(textSecondary(this.dark()))
              .width('100%')
            Row({ space: 8 }) {
              TextInput({ text: this.accountInput, placeholder: '统一认证学工号' })
                .layoutWeight(1)
                .height(40)
                .fontSize(12)
                .fontColor(this.textColor())
                .placeholderColor(textSecondary(this.dark()))
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(16)
                .onChange((value: string) => this.accountInput = value)
              TextInput({ text: this.passwordInput, placeholder: '密码' })
                .layoutWeight(1)
                .height(40)
                .fontSize(12)
                .fontColor(this.textColor())
                .placeholderColor(textSecondary(this.dark()))
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(16)
                .type(InputType.Password)
                .onChange((value: string) => this.passwordInput = value)
            }
            .width('100%')
            Row({ space: 8 }) {
              Button('保存账密', { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(36)
                .fontSize(11.5)
                .fontColor(accentPrimary(this.dark()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                .enabled(!this.credentialBusy)
                .onClick(() => this.saveCredential())
              Button('自动登录', { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(36)
                .fontSize(11.5)
                .fontColor(Color.White)
                .backgroundColor(accentFill(this.dark()))
                .enabled(!this.credentialBusy)
                .onClick(() => this.directLogin())
              Button('删除', { type: ButtonType.Capsule })
                .height(36)
                .fontSize(11.5)
                .fontColor(overduePrimary(this.dark()))
                .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                .padding({ left: 14, right: 14 })
                .enabled(!this.credentialBusy)
                .onClick(() => this.removeCredential())
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .borderRadius(20)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }

      Column() {
        Web({ src: WaterService.pageUrl, controller: this.controller })
          .width('100%')
          .height('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .geolocationAccess(false)
          .onLoadIntercept((event) => {
            const raw = (event?.data?.getRequestUrl() ?? '').trim().toLowerCase();
            const allowed = raw.startsWith('https://') || raw === 'about:blank' ||
              raw === 'http://i.chaoxing.com' || raw.startsWith('http://i.chaoxing.com/');
            return !allowed;
          })
          .onSslErrorEvent((event) => {
            event.handler.handleCancel();
            this.message = '页面安全证书校验失败，已阻止加载';
          })
          .onPageBegin(() => {
            this.ready = false;
          })
          .onPageEnd(() => {
            if (this.disposed) return;
            this.ready = true;
          })
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)

      Column({ space: 8 }) {
        if (this.message.length > 0 && !this.message.startsWith('正在读取')) {
          Text(this.message)
            .fontSize(11)
            .fontColor(textSecondary(this.dark()))
            .width('100%')
            .lineHeight(17)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(12)
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        }
        Button(this.busy ? '读取中…' : '读取水费', { type: ButtonType.Capsule })
          .width('100%')
          .height(42)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.busy ? textSecondary(this.dark()) : Color.White)
          .backgroundColor(this.busy ? controlBg(this.dark(), this.immersive()) : accentFill(this.dark()))
          .enabled(!this.busy)
          .onClick(() => this.read())
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 16 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomPadding })
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }
}
