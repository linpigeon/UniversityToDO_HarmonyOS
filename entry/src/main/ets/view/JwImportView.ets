import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { looksLikeLoginPage } from '../service/ZhengfangParser';
import { TodoColors } from './Theme';

const CAPTURE_SCRIPT: string = 'document.documentElement.outerHTML';

@Component
export struct JwImportView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  @State private loading: boolean = true;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private message: string = '';
  @State private messageError: boolean = false;

  private textColor(): string {
    return this.store.isDark() ? TodoColors.textDark : TodoColors.text;
  }

  private hostLabel(): string {
    const url = this.store.settings.jwUrl;
    const match = /^https:\/\/([^/]+)/i.exec(url);
    return match !== null ? match[1] : url;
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
        this.store.importSchedule(html).then((text: string) => {
          this.busy = false;
          this.message = text;
          this.messageError = !text.startsWith('导入完成');
        }).catch((reason: Error) => {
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
        .onClick(() => this.onClose())
        Column({ space: 3 }) {
          Text('导入教务课表')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(this.hostLabel())
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 10, right: 14, top: 10, bottom: 8 })

      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(TodoColors.accent)
          Text('正在加载页面…')
            .fontSize(11)
            .fontColor(TodoColors.tertiary)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
      }

      Web({ src: this.store.settings.jwUrl, controller: this.controller })
        .layoutWeight(1)
        .width('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onPageBegin(() => {
          this.loading = true;
          this.ready = false;
          this.busy = false;
        })
        .onPageEnd(() => {
          this.loading = false;
          this.ready = true;
          this.busy = false;
        })

      Column({ space: 8 }) {
        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(11)
            .fontColor(this.messageError ? TodoColors.overdue : TodoColors.accent)
            .width('100%')
            .lineHeight(17)
        }
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
              .fontSize(14)
              .fontColor([Color.White])
            Text(this.busy ? '抓取中…' : '抓取当前页课表')
              .fontSize(13)
              .fontColor(Color.White)
          }
          .height(40)
        }
        .width('100%')
        .backgroundColor(this.busy ? TodoColors.tertiary : TodoColors.accent)
        .borderRadius(8)
        .enabled(!this.busy)
        .accessibilityText('抓取当前页课表')
        .onClick(() => this.capture())
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
  }
}
