import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { TodoColors } from './Theme';
import { cookieValue } from '../service/NetworkClient';

function loginUrl(source: string): string {
  if (source === 'ykt') return 'https://changjiang.yuketang.cn/web?ykt_ai_login';
  if (source === 'chaoxing') return 'https://passport2.chaoxing.com/login?loginType=4&newversion=true&refer=http://i.chaoxing.com';
  return 'https://www.pigai.org/';
}

function sourceName(source: string): string {
  if (source === 'ykt') return '长江雨课堂';
  if (source === 'chaoxing') return '学习通';
  return '批改网';
}

function validCookie(source: string, cookie: string): boolean {
  if (source === 'ykt') return cookieValue(cookie, 'sessionid').length > 0;
  if (source === 'chaoxing') return cookieValue(cookie, '_uid').length > 0;
  return cookie.trim().length > 0;
}

export function clearSourceCookies(source: string): void {
  try {
    const url = loginUrl(source);
    if (source === 'ykt') {
      webview.WebCookieManager.configCookieSync(url, 'sessionid=; Max-Age=0');
      webview.WebCookieManager.configCookieSync(url, 'csrftoken=; Max-Age=0');
    } else if (source === 'chaoxing') {
      webview.WebCookieManager.configCookieSync(url, '_uid=; Max-Age=0');
    } else {
      webview.WebCookieManager.configCookieSync(url, '_JKU=; Max-Age=0');
      webview.WebCookieManager.configCookieSync(url, 'PHPSESSID=; Max-Age=0');
    }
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
  @State private cookieInput: string = '';
  @State private message: string = '';

  build() {
    Column() {
      Row({ space: 8 }) {
        Button('返回')
          .fontSize(12)
          .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onClose())
        Text(`登录${sourceName(this.source)}`)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
          .layoutWeight(1)
        Button(this.useCookie ? '官方页面' : 'Cookie 登录')
          .fontSize(11)
          .fontColor(TodoColors.accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.useCookie = !this.useCookie)
      }
      .width('100%')
      .padding(10)

      if (this.useCookie) {
        Column({ space: 14 }) {
          Text('从浏览器开发者工具复制该平台请求的完整 Cookie 请求头。Cookie 只保存在本机应用数据中。')
            .fontSize(12)
            .fontColor(TodoColors.tertiary)
            .lineHeight(20)
            .width('100%')
          TextArea({ text: this.cookieInput, placeholder: '粘贴完整 Cookie' })
            .width('100%')
            .height(180)
            .fontSize(12)
            .onChange((value: string) => this.cookieInput = value)
          Button('保存并登录')
            .width('100%')
            .fontColor(Color.White)
            .backgroundColor(TodoColors.accent)
            .onClick(() => this.capture(this.cookieInput))
        }
        .layoutWeight(1)
        .width('100%')
        .padding(20)
      } else {
        Web({ src: loginUrl(this.source), controller: this.controller })
          .layoutWeight(1)
          .width('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
        Button('我已完成登录，保存会话')
          .width('92%')
          .fontColor(Color.White)
          .backgroundColor(TodoColors.accent)
          .borderRadius(6)
          .margin(10)
          .onClick(() => {
            try {
              this.capture(webview.WebCookieManager.fetchCookieSync(loginUrl(this.source)));
            } catch (_) {
              this.message = '暂时无法读取 Cookie，请确认页面加载完成后重试';
            }
          })
      }
      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11)
          .fontColor(this.message.indexOf('成功') >= 0 ? TodoColors.accent : TodoColors.overdue)
          .padding({ left: 12, right: 12, bottom: 10 })
          .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
  }

  private capture(cookie: string): void {
    if (!validCookie(this.source, cookie)) {
      this.message = this.source === 'pigai'
        ? '没有读到会话 Cookie，请先在官方页面登录'
        : 'Cookie 中缺少有效登录字段，请完成登录或重新复制';
      return;
    }
    this.store.adoptSession(this.source, cookie).then(() => {
      this.message = '登录成功，正在同步…';
      return this.store.synchronize();
    }).then(() => this.onClose()).catch((error: Error) => {
      this.message = `会话保存失败：${error.message}`;
    });
  }
}
