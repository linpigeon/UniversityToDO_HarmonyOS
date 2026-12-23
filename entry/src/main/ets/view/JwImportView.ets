import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { isValidJwUrl } from '../model/AppSettings';
import { looksLikeLoginPage } from '../service/ZhengfangParser';
import { WebSessionService } from '../service/WebSessionService';
import { extractOrigin, isPollutedJwUrl } from '../service/CookieJar';
import {
  loadBundledSchoolIndex,
  SchoolAdapterEntry,
  SchoolIndexData,
  SchoolIndexEntry,
  searchSchools
} from '../service/SchoolIndexService';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  accentSoftBg,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary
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
import { captureAccountIdentity } from '../service/AccountIdentity';
import { jwLoginScript } from '../service/JwLoginScript';
import { AdaptFeedbackRequest, redactHtmlAndUrl, submitAdaptFeedback } from '../service/AdaptFeedbackService';

const CAPTURE_SCRIPT: string =
  '(function(){function collect(w){var out=[];try{if(w.document&&w.document.documentElement){' +
  'out.push(w.document.documentElement.outerHTML);}}catch(e){}try{for(var i=0;i<w.frames.length;i++){' +
  'var sub=collect(w.frames[i]);for(var j=0;j<sub.length;j++){out.push(sub[j]);}}}catch(e){}return out;}' +
  'return JSON.stringify({url:String(window.location.href||\'\'),html:collect(window).join(\'\\n<!--__UTODO_FRAME__-->\\n\')});})()';

@Component
export struct JwImportView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private disposed: boolean = false;
  private closeTimer: number = -1;
  private importing: boolean = false;
  private schoolIndex: SchoolIndexData = new SchoolIndexData();
  @State private activeJwUrl: string = '';
  @State private urlInput: string = '';
  @State private loading: boolean = false;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private feedbackBusy: boolean = false;
  @State private message: string = '';
  @State private messageError: boolean = false;
  @State private credentialOpen: boolean = false;
  @State private schoolPickerOpen: boolean = false;
  @State private schoolSearchQuery: string = '';
  @State private schoolCategoryFilter: string = '';
  @State private schoolResults: SchoolIndexEntry[] = [];
  @State private credentialBusy: boolean = false;
  @State private accountInput: string = '';
  @State private passwordInput: string = '';

  aboutToAppear(): void {
    this.activeJwUrl = this.store.settings.jwUrl.trim();
    this.urlInput = this.activeJwUrl;
    if (this.activeJwUrl.length > 0) {
      this.loading = true;
      WebSessionService.restore([this.activeJwUrl], this.store.hasSession('jw') ? this.store.sessionForWeb('jw') : '');
    } else {
      this.schoolPickerOpen = true;
    }
    this.schoolIndex = loadBundledSchoolIndex(getContext(this) as common.UIAbilityContext);
    this.refreshSchoolSearch();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.busy = false;
    this.passwordInput = '';
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
    let currentUrl = '';
    try {
      currentUrl = this.controller.getUrl() ?? '';
    } catch (_) {
    }
    const baseUrl = this.activeJwUrl.length > 0 ? this.activeJwUrl : this.store.settings.jwUrl;
    if (baseUrl.trim().length > 0) {
      const cookie = WebSessionService.captureIncremental(
        [baseUrl],
        this.store.sessionForWeb('jw'),
        currentUrl,
        isPollutedJwUrl,
        extractOrigin(baseUrl)
      );
      if (cookie.length > 0) {
        this.store.adoptSession('jw', cookie).catch(() => {});
        WebSessionService.flush();
      }
    }
  }

  private refreshSchoolSearch(): void {
    this.schoolResults = searchSchools(this.schoolIndex, this.schoolSearchQuery, this.schoolCategoryFilter).slice(0, 80);
  }

  private applyJwUrl(rawUrl: string): void {
    const trimmed = rawUrl.trim();
    if (!isValidJwUrl(trimmed)) {
      this.message = '请输入有效的教务系统地址（http:// 或 https://）';
      this.messageError = true;
      return;
    }
    this.message = '';
    this.messageError = false;
    this.activeJwUrl = trimmed;
    this.urlInput = trimmed;
    this.store.settings.jwUrl = trimmed;
    this.store.updateSettings(false).catch(() => {});
    this.schoolPickerOpen = false;
    this.loading = true;
    this.ready = false;
    WebSessionService.restore([trimmed], this.store.hasSession('jw') ? this.store.sessionForWeb('jw') : '');
    try {
      this.controller.loadUrl(trimmed);
    } catch (_) {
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

  private hostLabel(): string {
    const url = this.activeJwUrl.length > 0 ? this.activeJwUrl : '未选择学校教务地址';
    const match = /^https?:\/\/([^/]+)/i.exec(url);
    return match !== null ? match[1] : url;
  }

  private sendAdaptFeedback(): void {
    if (this.feedbackBusy || this.busy) {
      return;
    }
    this.feedbackBusy = true;
    this.message = '正在本地脱敏并上传页面样本…';
    this.messageError = false;
    try {
      this.controller.runJavaScript(CAPTURE_SCRIPT, (error: BusinessError, result: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.feedbackBusy = false;
          this.message = `抓取页面失败：${error.message}`;
          this.messageError = true;
          return;
        }
        let html = result ?? '';
        let pageUrl = '';
        try {
          let decoded: Object = JSON.parse(html) as Object;
          if (typeof decoded === 'string') {
            decoded = JSON.parse(decoded) as Object;
          }
          if (decoded !== null && typeof decoded === 'object' && !Array.isArray(decoded)) {
            const obj = decoded as Record<string, Object | null>;
            if (typeof obj['html'] === 'string') {
              html = obj['html'] as string;
            }
            if (typeof obj['url'] === 'string') {
              pageUrl = obj['url'] as string;
            }
          }
        } catch (_) {
        }
        if (pageUrl.trim().length === 0) {
          try {
            pageUrl = this.controller.getUrl() ?? '';
          } catch (_) {
          }
        }
        if (pageUrl.trim().length === 0) {
          pageUrl = this.activeJwUrl;
        }
        if (html.trim().length < 50) {
          this.feedbackBusy = false;
          this.message = '当前页面内容过少，请打开教务课表页后再点击反馈';
          this.messageError = true;
          return;
        }
        const redacted = redactHtmlAndUrl(html, pageUrl, false);
        const req = new AdaptFeedbackRequest();
        req.schoolName = this.hostLabel();
        req.category = 'schedule';
        req.pageUrl = redacted.sanitizedUrl;
        req.parserNote = 'HarmonyOS JwImportView';
        req.appVersion = this.store.currentVersion;
        req.platform = 'HarmonyOS';
        req.frameCount = redacted.frameCount;
        req.redactionSummary = redacted.summary;
        req.html = redacted.sanitizedHtml;
        submitAdaptFeedback(req).then((resp) => {
          if (this.disposed) {
            return;
          }
          if (resp.ok) {
            this.message = resp.ticketNo.length > 0 ? `已发送反馈 ✓ ${resp.ticketNo}` : '已发送反馈 ✓';
            this.messageError = false;
          } else {
            this.message = resp.error.length > 0 ? resp.error : '反馈提交失败';
            this.messageError = true;
          }
        }).catch((err: Error) => {
          if (!this.disposed) {
            this.message = `反馈提交失败：${err.message}`;
            this.messageError = true;
          }
        }).finally(() => {
          if (!this.disposed) {
            this.feedbackBusy = false;
          }
        });
      });
    } catch (err) {
      this.feedbackBusy = false;
      this.message = `执行页面抓取失败：${err instanceof Error ? err.message : String(err)}`;
      this.messageError = true;
    }
  }

  private hostName(): string {
    const url = this.activeJwUrl.trim();
    const match = /^https?:\/\/([^/:?#]+)/i.exec(url);
    return match !== null ? match[1].toLowerCase() : '';
  }

  private saveCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.saveCredential('jw', this.accountInput, this.passwordInput).then(() => {
      this.passwordInput = '';
      this.message = '教务账密已保存到本机安全存储';
      this.messageError = false;
    }).catch((error: Error) => {
      this.message = `保存失败：${error.message}`;
      this.messageError = true;
    }).finally(() => this.credentialBusy = false);
  }

  private removeCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.removeCredential('jw').then(() => {
      this.accountInput = '';
      this.passwordInput = '';
      this.message = '已删除保存的教务账密';
      this.messageError = false;
    }).catch((error: Error) => {
      this.message = `删除失败：${error.message}`;
      this.messageError = true;
    }).finally(() => this.credentialBusy = false);
  }

  private fillCredential(): void {
    if (this.credentialBusy) return;
    if (!this.ready) {
      this.message = '页面尚未加载完成，请稍候再试';
      this.messageError = true;
      return;
    }
    this.credentialBusy = true;
    this.store.readCredential('jw').then((credential) => {
      if (this.disposed || !this.ready) return;
      if (credential === null) throw new Error('请先保存教务账密');
      try {
        this.controller.runJavaScript(jwLoginScript(credential.account, credential.password, this.hostName()),
          (error: BusinessError, result: string) => {
            if (this.disposed) return;
            if (error) {
              this.message = `填充失败：${error.message}`;
              this.messageError = true;
            } else {
              this.message = (result ?? '').indexOf('filled') >= 0 ? '已填充，请在页面确认并登录' : '未找到登录表单，请先进入教务登录页';
              this.messageError = (result ?? '').indexOf('filled') < 0;
            }
          });
      } catch (_) {
        if (!this.disposed) {
          this.message = '当前页面无法执行填充脚本，请稍后重试';
          this.messageError = true;
        }
      }
    }).catch((error: Error) => {
      if (!this.disposed) {
        this.message = error.message;
        this.messageError = true;
      }
    }).finally(() => {
      if (!this.disposed) {
        this.credentialBusy = false;
      }
    });
  }

  private capture(): void {
    if (this.busy) {
      return;
    }
    if (!this.ready || this.activeJwUrl.trim().length === 0) {
      this.message = '请先选择学校或加载教务课表页后再抓取';
      this.messageError = true;
      return;
    }
    this.busy = true;
    this.message = '';
    this.messageError = false;
    try {
      this.controller.runJavaScript(CAPTURE_SCRIPT, (error: BusinessError, result: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.busy = false;
          this.message = `抓取失败：${error.message}`;
          this.messageError = true;
          return;
        }
        let html = result ?? '';
        let pageUrl = '';
        try {
          let decoded: Object = JSON.parse(html) as Object;
          if (typeof decoded === 'string') {
            decoded = JSON.parse(decoded) as Object;
          }
          if (decoded !== null && typeof decoded === 'object' && !Array.isArray(decoded)) {
            const obj = decoded as Record<string, Object | null>;
            if (typeof obj['html'] === 'string') {
              html = obj['html'] as string;
            }
            if (typeof obj['url'] === 'string') {
              pageUrl = obj['url'] as string;
            }
          }
        } catch (_) {
        }
        if (pageUrl.trim().length === 0) {
          try {
            pageUrl = this.controller.getUrl() ?? '';
          } catch (_) {
          }
        }
        if (pageUrl.trim().length === 0) {
          pageUrl = this.activeJwUrl;
        }
        if (html.trim().length < 200) {
          this.busy = false;
          this.message = '抓到的页面内容为空，请确认课表页已加载完成';
          this.messageError = true;
          return;
        }
        if (looksLikeLoginPage(html)) {
          this.busy = false;
          this.message = '当前页面仍是登录页，请先登录并切到课表查询页再抓取';
          this.messageError = true;
          return;
        }
        this.importing = true;
        this.store.importSchedule(html, pageUrl).then((text: string) => {
          this.importing = false;
          if (this.disposed) {
            return;
          }
          this.busy = false;
          this.message = text;
          this.messageError = !text.startsWith('导入完成');
        }).catch((reason: Error) => {
          this.importing = false;
          if (this.disposed) {
            return;
          }
          this.busy = false;
          this.message = `导入失败：${reason.message}`;
          this.messageError = true;
        });
      });
    } catch (error) {
      this.busy = false;
      this.message = '当前页面无法执行脚本，请重新加载后再试';
      this.messageError = true;
    }
  }

  @Builder
  categoryChip(label: string, key: string) {
    Button({ type: ButtonType.Capsule }) {
      Text(label)
        .fontSize(11)
        .fontWeight(this.schoolCategoryFilter === key ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.schoolCategoryFilter === key ? Color.White : accentPrimary(this.dark()))
        .padding({ left: 10, right: 10 })
    }
    .height(28)
    .backgroundColor(this.schoolCategoryFilter === key
      ? accentFill(this.dark())
      : softAccentGlassBg(this.dark(), this.immersive()))
    .onClick(() => {
      this.schoolCategoryFilter = key;
      this.refreshSchoolSearch();
    })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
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
        Column({ space: 3 }) {
          Text('导入教务课表')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(this.hostLabel())
            .fontSize(10)
            .fontColor(textSecondary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button(this.schoolPickerOpen ? '收起校库' : '选学校', { type: ButtonType.Capsule })
          .height(32)
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.schoolPickerOpen ? Color.White : accentPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(this.schoolPickerOpen
            ? accentFill(this.dark())
            : softAccentGlassBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
              this.schoolPickerOpen = !this.schoolPickerOpen;
              if (this.schoolPickerOpen) {
                this.credentialOpen = false;
              }
            });
          })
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
              if (this.credentialOpen) {
                this.schoolPickerOpen = false;
              }
            });
          })
      }
      .width('100%')
      .padding({ left: 10, right: 14, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      if (this.schoolPickerOpen) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            TextInput({ text: this.urlInput, placeholder: '输入或粘贴教务 URL (http:// 或 https://)' })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontColor(this.textColor())
              .placeholderColor(textSecondary(this.dark()))
              .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
              .borderRadius(14)
              .onChange((value: string) => this.urlInput = value)
            Button('前往', { type: ButtonType.Capsule })
              .height(38)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .padding({ left: 14, right: 14 })
              .onClick(() => this.applyJwUrl(this.urlInput))
          }
          .width('100%')

          TextInput({ text: this.schoolSearchQuery, placeholder: `搜索全国 ${this.schoolIndex.schools.length} 所高校 / 教务…` })
            .width('100%')
            .height(38)
            .fontSize(12)
            .fontColor(this.textColor())
            .placeholderColor(textSecondary(this.dark()))
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
            .borderRadius(14)
            .onChange((value: string) => {
              this.schoolSearchQuery = value;
              this.refreshSchoolSearch();
            })

          Row({ space: 6 }) {
            this.categoryChip('全部', '')
            this.categoryChip('本/专科', 'undergrad')
            this.categoryChip('研究生', 'postgrad')
            this.categoryChip('通用', 'general')
          }
          .width('100%')

          List({ space: 6 }) {
            ForEach(this.schoolResults, (school: SchoolIndexEntry) => {
              ListItem() {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Text(school.initialBadge())
                      .width(24)
                      .height(24)
                      .borderRadius(12)
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(accentPrimary(this.dark()))
                      .textAlign(TextAlign.Center)
                      .backgroundColor(accentSoftBg(this.dark()))
                    Text(school.name)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.textColor())
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .width('100%')

                  ForEach(school.adapters, (adapter: SchoolAdapterEntry) => {
                    Row({ space: 6 }) {
                      Column({ space: 2 }) {
                        Row({ space: 6 }) {
                          Text(adapter.adapterName)
                            .fontSize(11.5)
                            .fontColor(textSecondary(this.dark()))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .flexShrink(1)
                          Text(adapter.sourceBadge())
                            .fontSize(10)
                            .fontColor(accentPrimary(this.dark()))
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(999)
                            .backgroundColor(accentSoftBg(this.dark()))
                        }
                        .width('100%')
                        if (adapter.hasImportUrl()) {
                          Text(adapter.importUrl)
                            .fontSize(10)
                            .fontColor(textTertiary(this.dark()))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)

                      Button(adapter.hasImportUrl() ? '使用' : '无网址', { type: ButtonType.Capsule })
                        .height(28)
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(adapter.hasImportUrl() ? Color.White : textTertiary(this.dark()))
                        .backgroundColor(adapter.hasImportUrl()
                          ? accentFill(this.dark())
                          : subSurfaceBg(this.dark(), this.immersive()))
                        .padding({ left: 10, right: 10 })
                        .enabled(adapter.hasImportUrl())
                        .onClick(() => this.applyJwUrl(adapter.importUrl))
                    }
                    .width('100%')
                    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                    .borderRadius(10)
                    .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                  }, (adapter: SchoolAdapterEntry) => `${school.id}-${adapter.adapterId}-${adapter.importUrl}`)
                }
                .width('100%')
                .padding(10)
                .borderRadius(14)
                .backgroundColor(cardBg(this.dark(), this.immersive()))
              }
            }, (school: SchoolIndexEntry) => `${school.id}-${school.name}`)
          }
          .width('100%')
          .height(260)
          .scrollBar(BarState.Auto)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 10 })
        .backgroundColor(sheetBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }

      if (this.credentialOpen) {
        Column() {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              TextInput({ text: this.accountInput, placeholder: '教务账号' })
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
              TextInput({ text: this.passwordInput, placeholder: '教务密码' })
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
              Button('填充', { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(36)
                .fontSize(11.5)
                .fontColor(Color.White)
                .backgroundColor(accentFill(this.dark()))
                .enabled(!this.credentialBusy)
                .onClick(() => this.fillCredential())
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

      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(accentPrimary(this.dark()))
          Text('正在加载页面…')
            .fontSize(11)
            .fontColor(textSecondary(this.dark()))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }

      Stack({ alignContent: Alignment.BottomEnd }) {
        Web({ src: this.activeJwUrl.length > 0 ? this.activeJwUrl : 'about:blank', controller: this.controller })
          .width('100%')
          .height('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .geolocationAccess(false)
          .onLoadIntercept((event) => {
            const raw = (event?.data?.getRequestUrl() ?? '').trim().toLowerCase();
            const allowHttp = this.activeJwUrl.toLowerCase().startsWith('http://');
            const allowed = raw.startsWith('https://') || raw === 'about:blank' ||
              (allowHttp && raw.startsWith('http://')) ||
              raw === 'http://i.chaoxing.com' || raw.startsWith('http://i.chaoxing.com/');
            return !allowed;
          })
          .onSslErrorEvent((event) => {
            event.handler.handleCancel();
            this.message = '页面安全证书校验失败，已阻止加载';
            this.messageError = true;
          })
          .onPageBegin(() => {
            this.loading = true;
            this.ready = false;
            if (!this.importing) {
              this.busy = false;
            }
          })
          .onPageEnd(() => {
            if (this.disposed) return;
            this.loading = false;
            this.ready = true;
            if (!this.importing) {
              this.busy = false;
            }
            captureAccountIdentity(this.controller, this.store, 'jw');
          })

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            if (this.feedbackBusy) {
              LoadingProgress()
                .width(12)
                .height(12)
                .color('#1F2329')
            } else {
              SymbolGlyph($r('sys.symbol.paperplane'))
                .fontSize(12)
                .fontColor(['#1F2329'])
            }
            Text(this.feedbackBusy ? '发送中…' : '一键申请反馈')
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1F2329')
          }
          .padding({ left: 12, right: 12 })
        }
        .height(34)
        .backgroundColor(Color.White)
        .shadow({ radius: 12, color: 'rgba(15, 23, 42, 0.16)', offsetX: 0, offsetY: 3 })
        .margin({ right: 14, bottom: 14 })
        .enabled(!this.feedbackBusy && !this.busy)
        .onClick(() => this.sendAdaptFeedback())
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)

      Column({ space: 8 }) {
        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(11)
            .fontColor(this.messageError ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
            .width('100%')
            .lineHeight(17)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(12)
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
        }
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
              .fontSize(14)
              .fontColor([this.busy ? textSecondary(this.dark()) : Color.White])
            Text(this.busy ? '抓取中…' : '抓取课表')
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.busy ? textSecondary(this.dark()) : Color.White)
          }
        }
        .width('100%')
        .height(42)
        .backgroundColor(this.busy ? controlBg(this.dark(), this.immersive()) : accentFill(this.dark()))
        .enabled(!this.busy)
        .accessibilityText('抓取课表')
        .onClick(() => this.capture())
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 16 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }
}
