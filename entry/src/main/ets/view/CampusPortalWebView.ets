import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { CAMPUS_SSO_URLS, extractHost, isPollutedSsoUrl, resolvePortalUrl } from '../service/CookieJar';
import { WebSessionService } from '../service/WebSessionService';
import {
  TodoColors,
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
  subSurfaceBg
} from './Glass';

@Component
export struct CampusPortalWebView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private disposed: boolean = false;
  @State private loading: boolean = true;
  @State private message: string = '';

  aboutToAppear(): void {
    WebSessionService.restore(CAMPUS_SSO_URLS, this.store.sessionForWeb('water'));
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.syncPortalSession();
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

  private portalUrl(): string {
    const resolved = this.store.effectivePortalUrl();
    return resolved.length > 0 ? resolved : resolvePortalUrl(this.store.settings.portalUrl);
  }

  private currentOrPortalUrl(): string {
    try {
      const current = (this.controller.getUrl() ?? '').trim();
      if (current.startsWith('https://') || current.startsWith('http://')) {
        return current;
      }
    } catch (_) {
    }
    return this.portalUrl();
  }

  private hostLabel(): string {
    const host = extractHost(this.portalUrl());
    return host.length > 0 ? host : 'my.zcst.edu.cn';
  }

  private syncPortalSession(): void {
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

        Column({ space: 2 }) {
          Text('信息门户')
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

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .fontColor([this.textColor()])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('刷新')
        .onClick(() => {
          this.message = '';
          try {
            this.controller.refresh();
          } catch (_) {
          }
        })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_up_right'))
            .fontSize(16)
            .fontColor([this.textColor()])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('用系统浏览器打开')
        .onClick(() => {
          this.store.openLink(this.currentOrPortalUrl()).catch(() => {});
        })
      }
      .width('100%')
      .padding({ left: 10, right: 12, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(accentPrimary(this.dark()))
          Text('加载中…')
            .fontSize(11)
            .fontColor(textSecondary(this.dark()))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
      }

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11)
          .fontColor(overduePrimary(this.dark()))
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
      }

      Column() {
        Web({ src: this.portalUrl(), controller: this.controller })
          .width('100%')
          .height('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .geolocationAccess(false)
          .onLoadIntercept((event) => {
            const raw = (event?.data?.getRequestUrl() ?? '').trim().toLowerCase();
            const allowHttp = this.portalUrl().toLowerCase().startsWith('http://');
            const allowed = raw.startsWith('https://') || (allowHttp && raw.startsWith('http://')) ||
              raw === 'about:blank';
            return !allowed;
          })
          .onSslErrorEvent((event) => {
            event.handler.handleCancel();
            this.message = '页面安全证书校验失败，已阻止加载';
          })
          .onPageBegin(() => {
            this.loading = true;
          })
          .onPageEnd(() => {
            if (this.disposed) {
              return;
            }
            this.loading = false;
            this.syncPortalSession();
          })
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }
}
