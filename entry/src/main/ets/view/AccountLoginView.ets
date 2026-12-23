import { curves } from '@kit.ArkUI';
import { captureAccountIdentity } from '../service/AccountIdentity';
import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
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
import { cookieValue } from '../service/NetworkClient';
import { WaterService } from '../service/WaterService';
import { waterLoginScript } from '../service/WaterLoginScript';
import { WebSessionService } from '../service/WebSessionService';
import { DEFAULT_YKT_BASE_URL, normalizeYktBaseUrl } from '../model/AppSettings';
import { CAMPUS_SSO_URLS, isPollutedSsoUrl } from '../service/CookieJar';

export function yktSiteTitle(yktBaseUrl: string): string {
  const base = normalizeYktBaseUrl(yktBaseUrl);
  if (base.indexOf('changjiang.yuketang.cn') >= 0) {
    return '长江雨课堂';
  }
  if (base.indexOf('pro.yuketang.cn') >= 0) {
    return '荷塘雨课堂';
  }
  if (base.indexOf('huanghe.yuketang.cn') >= 0) {
    return '黄河雨课堂';
  }
  return '雨课堂';
}

function loginUrls(source: string, yktBaseUrl: string = DEFAULT_YKT_BASE_URL): string[] {
  if (source === 'water') return CAMPUS_SSO_URLS;
  return [loginUrl(source, yktBaseUrl)];
}

function loginUrl(source: string, yktBaseUrl: string = DEFAULT_YKT_BASE_URL): string {
  if (source === 'water') return WaterService.pageUrl;
  if (source === 'ykt') return `${normalizeYktBaseUrl(yktBaseUrl)}/web?ykt_ai_login`;
  if (source === 'chaoxing') return 'https://passport2.chaoxing.com/login?loginType=4&newversion=true&refer=https://i.chaoxing.com';
  return 'https://www.pigai.org/';
}

function sourceName(source: string, yktBaseUrl: string = DEFAULT_YKT_BASE_URL): string {
  if (source === 'water') return '统一认证';
  if (source === 'ykt') return yktSiteTitle(yktBaseUrl);
  if (source === 'chaoxing') return '学习通';
  return '批改网';
}

function validCookie(source: string, cookie: string): boolean {
  if (source === 'ykt') return cookieValue(cookie, 'sessionid').length > 0;
  if (source === 'chaoxing') return cookieValue(cookie, '_uid').length > 0;
  return cookie.trim().length > 0;
}

export function clearSourceCookies(source: string, yktBaseUrl: string = DEFAULT_YKT_BASE_URL): void {
  try {
    const urls = loginUrls(source, yktBaseUrl);
    if (source === 'water') {
      WebSessionService.clear(urls);
      return;
    }
    const url = urls[0];
    if (source === 'ykt') {
      const base = normalizeYktBaseUrl(yktBaseUrl);
      webview.WebCookieManager.configCookieSync(url, 'sessionid=; Max-Age=0; Path=/');
      webview.WebCookieManager.configCookieSync(url, 'csrftoken=; Max-Age=0; Path=/');
      webview.WebCookieManager.configCookieSync(base, 'sessionid=; Max-Age=0; Path=/');
      webview.WebCookieManager.configCookieSync(base, 'csrftoken=; Max-Age=0; Path=/');
    } else if (source === 'chaoxing') {
      webview.WebCookieManager.configCookieSync(url, '_uid=; Max-Age=0; Path=/');
      webview.WebCookieManager.configCookieSync('https://i.chaoxing.com', '_uid=; Max-Age=0; Path=/');
    } else {
      webview.WebCookieManager.configCookieSync(url, '_JKU=; Max-Age=0; Path=/');
      webview.WebCookieManager.configCookieSync(url, 'PHPSESSID=; Max-Age=0; Path=/');
    }
    WebSessionService.flush();
  } catch (_) {
  }
}

@Component
export struct AccountLoginView {
  @ObjectLink store: AppStore;
  source: string = 'ykt';
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  @State private useCookie: boolean = false;
  @State private useCredential: boolean = false;
  @State private accountInput: string = '';
  @State private passwordInput: string = '';
  @State private credentialBusy: boolean = false;
  @State private cookieInput: string = '';
  @State private message: string = '';
  private pendingWaterAccount: string = '';
  private pendingWaterPassword: string = '';
  private disposed: boolean = false;

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private currentLoginUrl(): string {
    return loginUrl(this.source, this.store.settings.yktBaseUrl);
  }

  aboutToAppear(): void {
    if (this.source === 'water') {
      WebSessionService.restore(loginUrls(this.source), this.store.sessionForWeb('water'));
    } else if (this.source === 'ykt' && !this.store.hasSession('ykt')) {
      const normalized = normalizeYktBaseUrl(this.store.settings.yktBaseUrl);
      if (normalized === DEFAULT_YKT_BASE_URL) {
        clearSourceCookies('ykt');
      } else {
        clearSourceCookies('ykt', normalized);
      }
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.pendingWaterAccount = '';
    this.pendingWaterPassword = '';
    this.passwordInput = '';
  }

  private switchMode(credential: boolean, cookie: boolean): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.useCredential = credential;
      this.useCookie = cookie;
      this.message = '';
    });
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(17)
            .fontColor([textPrimary(this.dark())])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('返回')
        .onClick(() => this.onClose())
        Text(`登录${sourceName(this.source, this.store.settings.yktBaseUrl)}`)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)
        Button(this.useCredential ? '官方页面' : '账密登录', { type: ButtonType.Capsule })
          .height(32)
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            this.switchMode(!this.useCredential, false);
          })
        Button(this.useCookie ? '官方页面' : 'Cookie 登录', { type: ButtonType.Capsule })
          .height(32)
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            this.switchMode(false, !this.useCookie);
          })
      }
      .width('100%')
      .padding(10)
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      if (this.useCredential) {
        Scroll() {
          Column({ space: 14 }) {
            Column({ space: 14 }) {
              Text(this.source === 'ykt' ? '账密仅加密存本机；请在官方页面完成登录' : '账密仅加密存本机；需验证码请用官方页面')
                .fontSize(12)
                .fontColor(textSecondary(this.dark()))
                .lineHeight(20)
                .width('100%')
              TextInput({ text: this.accountInput, placeholder: '账号' })
                .height(44)
                .fontColor(textPrimary(this.dark()))
                .placeholderColor(textSecondary(this.dark()))
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(16)
                .onChange((value: string) => this.accountInput = value)
                .enabled(!this.credentialBusy)
              TextInput({ text: this.passwordInput, placeholder: '密码' })
                .height(44)
                .fontColor(textPrimary(this.dark()))
                .placeholderColor(textSecondary(this.dark()))
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(16)
                .type(InputType.Password)
                .onChange((value: string) => this.passwordInput = value)
                .enabled(!this.credentialBusy)
              Button('保存账密', { type: ButtonType.Capsule })
                .width('100%')
                .height(42)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor(accentFill(this.dark()))
                .enabled(!this.credentialBusy)
                .onClick(() => this.saveCredential())
              if (this.source !== 'ykt') {
                Button('自动登录', { type: ButtonType.Capsule })
                  .width('100%')
                  .height(42)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                  .enabled(!this.credentialBusy)
                  .onClick(() => this.directLogin())
              }
              Button('删除账密', { type: ButtonType.Capsule })
                .width('100%')
                .height(42)
                .fontSize(14)
                .fontColor(overduePrimary(this.dark()))
                .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
                .enabled(!this.credentialBusy)
                .onClick(() => this.removeCredential())
            }
            .width('100%')
            .padding(18)
            .backgroundColor(cardBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(20)

            if (this.message.length > 0) {
              Text(this.message)
                .fontSize(11)
                .fontColor(this.message.indexOf('成功') >= 0 ? accentPrimary(this.dark()) : overduePrimary(this.dark()))
                .padding({ left: 6, right: 6 })
                .width('100%')
                .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            }
          }
          .width('100%')
          .padding(16)
        }
        .layoutWeight(1)
        .width('100%')
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      } else if (this.useCookie) {
        Column({ space: 14 }) {
          Column({ space: 14 }) {
            Text('粘贴平台完整 Cookie（仅存本机）')
              .fontSize(12)
              .fontColor(textSecondary(this.dark()))
              .lineHeight(20)
              .width('100%')
            TextArea({ text: this.cookieInput, placeholder: '粘贴完整 Cookie' })
              .width('100%')
              .height(180)
              .fontSize(12)
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textSecondary(this.dark()))
              .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(16)
              .padding(14)
              .onChange((value: string) => this.cookieInput = value)
            Button('保存并登录', { type: ButtonType.Capsule })
              .width('100%')
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .onClick(() => this.capture(this.cookieInput))
          }
          .width('100%')
          .padding(18)
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .borderRadius(20)

          if (this.message.length > 0) {
            Text(this.message)
              .fontSize(11)
              .fontColor(this.message.indexOf('成功') >= 0 ? accentPrimary(this.dark()) : overduePrimary(this.dark()))
              .padding({ left: 6, right: 6 })
              .width('100%')
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
          }
        }
        .layoutWeight(1)
        .width('100%')
        .padding(16)
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      } else {
        Column() {
          Column() {
            Web({ src: this.currentLoginUrl(), controller: this.controller })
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
              .onPageEnd(() => {
                if (this.disposed) return;
                if (this.source !== 'water') {
                  captureAccountIdentity(this.controller, this.store, this.source);
                } else if (this.pendingWaterAccount.length > 0) {
                  this.fillWaterCredential();
                }
              })
          }
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)

          Column({ space: 8 }) {
            if (this.message.length > 0) {
              Text(this.message)
                .fontSize(11)
                .fontColor(this.message.indexOf('成功') >= 0 ? accentPrimary(this.dark()) : overduePrimary(this.dark()))
                .width('100%')
                .lineHeight(17)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(12)
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            }
            Button('完成登录并保存', { type: ButtonType.Capsule })
              .width('100%')
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .onClick(() => {
                try {
                  if (this.source === 'water') {
                    let currentUrl = '';
                    try {
                      currentUrl = this.controller.getUrl() ?? '';
                    } catch (_) {
                    }
                    if (currentUrl.trim().length > 0 && isPollutedSsoUrl(currentUrl)) {
                      this.message = '当前仍在统一认证登录页，请先完成登录再保存会话';
                      return;
                    }
                    const cookie = WebSessionService.captureIncremental(
                      CAMPUS_SSO_URLS,
                      this.store.sessionForWeb('water'),
                      currentUrl,
                      isPollutedSsoUrl,
                      'https://mapp.zcst.edu.cn'
                    );
                    this.capture(cookie);
                    WebSessionService.flush();
                  } else {
                    const cookie = webview.WebCookieManager.fetchCookieSync(this.currentLoginUrl());
                    this.capture(cookie);
                  }
                } catch (_) {
                  this.message = '暂时无法读取 Cookie，请确认页面加载完成后重试';
                }
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 14 })
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        }
        .layoutWeight(1)
        .width('100%')
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }

  private saveCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.saveCredential(this.source, this.accountInput, this.passwordInput).then(() => {
      this.passwordInput = '';
      this.message = '账密已保存到本机安全存储';
    }).catch((error: Error) => this.message = `保存失败：${error.message}`)
      .finally(() => this.credentialBusy = false);
  }

  private directLogin(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    if (this.source === 'water') {
      this.message = '正在打开统一认证登录页…';
      this.store.readCredential('water').then((credential) => {
        if (credential === null) throw new Error('请先保存统一认证账密');
        this.pendingWaterAccount = credential.account;
        this.pendingWaterPassword = credential.password;
        this.useCredential = false;
        this.message = '页面加载后将自动填充账密';
      }).catch((error: Error) => this.message = `登录失败：${error.message}`)
        .finally(() => this.credentialBusy = false);
      return;
    }
    this.message = '正在登录并同步…';
    this.store.directLogin(this.source).then(() => {
      this.message = '登录成功';
      this.onClose();
    }).catch((error: Error) => this.message = `登录失败：${error.message}`)
      .finally(() => this.credentialBusy = false);
  }

  private fillWaterCredential(): void {
    const account = this.pendingWaterAccount;
    const password = this.pendingWaterPassword;
    try {
      this.controller.runJavaScript(waterLoginScript(account, password),
        (error: BusinessError, result: string) => {
          if (this.disposed) {
            return;
          }
          if (error) {
            this.message = `登录失败：${error.message}`;
          } else if ((result ?? '').indexOf('submitted') >= 0) {
            this.pendingWaterAccount = '';
            this.pendingWaterPassword = '';
            this.message = '已提交登录；如需验证码请在页面继续';
          } else {
            this.message = '请先进入学校统一认证登录页，再使用已保存账密登录';
          }
        });
    } catch (_) {
      this.message = '自动填充失败，请手动在页面输入账密';
    }
  }

  private removeCredential(): void {
    if (this.credentialBusy) return;
    this.credentialBusy = true;
    this.store.removeCredential(this.source).then(() => {
      this.accountInput = '';
      this.passwordInput = '';
      this.message = '已删除保存的账密';
    }).catch((error: Error) => this.message = `删除失败：${error.message}`)
      .finally(() => this.credentialBusy = false);
  }

  private capture(cookie: string): void {
    if (!validCookie(this.source, cookie)) {
      this.message = this.source === 'pigai'
        ? '没有读到会话 Cookie，请先在官方页面登录'
        : 'Cookie 中缺少有效登录字段，请完成登录或重新复制';
      return;
    }
    if (this.source === 'ykt') {
      this.message = '登录成功，正在同步…';
      this.store.adoptYktSessionAndRefresh(cookie)
        .then(() => this.onClose())
        .catch((error: Error) => {
          this.message = `会话保存失败：${error.message}`;
        });
      return;
    }
    this.store.adoptSession(this.source, cookie).then(() => {
      if (this.source === 'water') {
        this.message = '登录成功';
        return;
      }
      this.message = '登录成功，正在同步…';
      return this.store.synchronize();
    }).then(() => this.onClose()).catch((error: Error) => {
      this.message = `会话保存失败：${error.message}`;
    });
  }
}
