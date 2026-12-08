import { curves } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { looksLikeLoginPage } from '../service/ZhengfangParser';
import { WebSessionService } from '../service/WebSessionService';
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
import { captureAccountIdentity } from '../service/AccountIdentity';
import { jwLoginScript } from '../service/JwLoginScript';

const CAPTURE_SCRIPT: string = 'document.documentElement.outerHTML';

@Component
export struct JwImportView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private disposed: boolean = false;
  private closeTimer: number = -1;
  private importing: boolean = false;
  @State private loading: boolean = true;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private message: string = '';
  @State private messageError: boolean = false;
  @State private credentialOpen: boolean = false;
  @State private credentialBusy: boolean = false;
  @State private accountInput: string = '';
  @State private passwordInput: string = '';

  aboutToAppear(): void {
    WebSessionService.restore([this.store.settings.jwUrl], this.store.hasSession('jw') ? this.store.sessionForWeb('jw') : '');
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.busy = false;
    this.passwordInput = '';
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
    const cookie = WebSessionService.capture([this.store.settings.jwUrl]);
    if (cookie.length > 0) {
      this.store.adoptSession('jw', cookie).catch(() => {});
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

  private hostLabel(): string {
    const url = this.store.settings.jwUrl;
    const match = /^https:\/\/([^/]+)/i.exec(url);
    return match !== null ? match[1] : url;
  }

  private hostName(): string {
    const url = this.store.settings.jwUrl.trim();
    const match = /^https:\/\/([^/:?#]+)/i.exec(url);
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
    if (!this.ready) {
      this.message = '页面尚未加载完成，请稍候再试';
      this.messageError = true;
      return;
    }
    this.busy = true;
    this.message = '正在抓取当前页…';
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
        const html = result ?? '';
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
        this.store.importSchedule(html).then((text: string) => {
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
        Button(this.credentialOpen ? '收起账密' : '账密管理', { type: ButtonType.Capsule })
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
      .padding({ left: 10, right: 14, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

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
              Button('填充到页面', { type: ButtonType.Capsule })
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

      Column() {
        Web({ src: this.store.settings.jwUrl, controller: this.controller })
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
        Row({ space: 10 }) {
          Button('暂不导入', { type: ButtonType.Capsule })
            .height(42)
            .padding({ left: 16, right: 16 })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .onClick(() => this.onClose())
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                .fontSize(14)
                .fontColor([this.busy ? textSecondary(this.dark()) : Color.White])
              Text(this.busy ? '抓取中…' : '抓取当前页课表')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.busy ? textSecondary(this.dark()) : Color.White)
            }
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(this.busy ? controlBg(this.dark(), this.immersive()) : accentFill(this.dark()))
          .enabled(!this.busy)
          .accessibilityText('抓取当前页课表')
          .onClick(() => this.capture())
        }
        .width('100%')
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
