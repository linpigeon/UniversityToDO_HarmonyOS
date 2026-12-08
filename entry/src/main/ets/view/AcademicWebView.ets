import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { AcademicService } from '../service/AcademicService';
import { WebSessionService } from '../service/WebSessionService';
import { TodoColors, accentFill, accentPrimary, overduePrimary, textPrimary, textSecondary } from './Theme';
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
import { captureAccountIdentity } from '../service/AccountIdentity';

@Component
export struct AcademicWebView {
  @ObjectLink store: AppStore;
  @Prop bottomPadding: number = 82;
  mode: string = 'exam';
  year: number = 2026;
  semester: number = 1;
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private timer: number = -1;
  private closeTimer: number = -1;
  private disposed: boolean = false;
  private attempts: number = 0;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private message: string = '请登录教务系统，然后读取全部学期数据';

  aboutToAppear(): void {
    WebSessionService.restore([this.store.settings.jwUrl], this.store.sessionForWeb('jw'));
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.busy = false;
    this.stopTimer();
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

  private url(): string {
    return this.mode === 'exam'
      ? AcademicService.examUrl(this.store.settings.jwUrl)
      : AcademicService.gradeUrl(this.store.settings.jwUrl);
  }

  private title(): string {
    return this.mode === 'exam' ? '教务考试信息' : '教务成绩与学分';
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

  private start(): void {
    if (!this.ready || this.busy) {
      if (!this.ready) {
        this.message = '教务页面尚未加载完成，请稍候';
      }
      return;
    }
    this.busy = true;
    this.attempts = 0;
    this.message = this.mode === 'exam' ? '正在读取全部学期考试信息…' : '正在读取全部学期成绩与统计…';
    try {
      const script = this.mode === 'exam'
        ? AcademicService.buildExamScript(this.year, this.semester, this.store.settings.jwUrl)
        : AcademicService.buildGradeScript(this.year, this.semester, this.store.settings.jwUrl);
      this.controller.runJavaScript(script, (error: BusinessError) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.fail(`启动教务查询失败：${error.message}`);
          return;
        }
        this.poll();
      });
    } catch (_) {
      this.fail('当前教务页面无法执行查询脚本，请重新登录后重试');
    }
  }

  private poll(): void {
    this.stopTimer();
    if (this.disposed || !this.busy) {
      return;
    }
    this.attempts++;
    if (this.attempts > 400) {
      this.fail('教务查询超时，请确认已登录并进入对应查询页面');
      return;
    }
    this.timer = setTimeout(() => {
      if (this.disposed || !this.busy) {
        return;
      }
      try {
        this.controller.runJavaScript(AcademicService.readResultScript, (error: BusinessError, raw: string) => {
          if (this.disposed) {
            return;
          }
          const text = (raw ?? '').trim();
          if (error || text.length === 0 || text === '""') {
            this.poll();
            return;
          }
          this.applyResult(raw);
        });
      } catch (_) {
        this.poll();
      }
    }, 300);
  }

  private applyResult(raw: string): void {
    if (this.disposed) {
      return;
    }
    if (this.mode === 'exam') {
      const result = AcademicService.parseExamResult(raw, this.year, this.semester);
      if (result.done !== true || result.ok !== true) {
        this.fail(result.message ?? '考试信息读取失败');
        return;
      }
      const items = (result.examItems ?? []).sort((left, right): number =>
        left.startAt !== right.startAt ? left.startAt - right.startAt : left.courseName.localeCompare(right.courseName));
      this.store.saveExamItems(items, this.year, this.semester).then((message: string) => {
        if (this.disposed) {
          return;
        }
        if (message.length > 0) {
          this.fail(message);
          return;
        }
        this.stopTimer();
        this.busy = false;
        this.message = items.length === 0 ? '全部学期暂无考试安排' : `已获取 ${items.length} 场考试`;
        this.closeTimer = setTimeout(() => {
          if (!this.disposed) {
            this.onClose();
          }
        }, 500);
      }).catch((err: Error) => {
        if (!this.disposed) {
          this.fail(`保存考试信息失败：${err.message}`);
        }
      });
      return;
    }
    const result = AcademicService.parseGradeResult(raw, this.year, this.semester);
    if (result.done !== true || result.ok !== true) {
      this.fail(result.message ?? '成绩读取失败');
      return;
    }
    const grades = result.gradeItems ?? [];
    const stats = AcademicService.computeStats(result.allGradeItems ?? []);
    stats.minimumGraduationCredits = result.minimumGraduationCredits ?? 0;
    stats.plannedCourseCount = result.plannedCourseCount ?? 0;
    this.store.saveGradeData(grades, stats, this.year, this.semester).then((message: string) => {
      if (this.disposed) {
        return;
      }
      if (message.length > 0) {
        this.fail(message);
        return;
      }
      this.stopTimer();
      this.busy = false;
      this.message = `已读取 ${grades.length} 门课程成绩`;
      this.closeTimer = setTimeout(() => {
        if (!this.disposed) {
          this.onClose();
        }
      }, 500);
    }).catch((err: Error) => {
      if (!this.disposed) {
        this.fail(`保存成绩失败：${err.message}`);
      }
    });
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
        Text(this.title())
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 8, right: 14, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      Column() {
        Web({ src: this.url(), controller: this.controller })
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
            captureAccountIdentity(this.controller, this.store, 'jw');
          })
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)

      Column({ space: 8 }) {
        Text(this.message)
          .fontSize(11)
          .fontColor(this.message.indexOf('失败') >= 0 || this.message.indexOf('超时') >= 0
            ? overduePrimary(this.dark()) : textSecondary(this.dark()))
          .width('100%')
          .lineHeight(17)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .borderRadius(12)
          .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        Row({ space: 10 }) {
          Button('暂不读取', { type: ButtonType.Capsule })
            .height(42)
            .padding({ left: 16, right: 16 })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .onClick(() => this.onClose())
          Button(this.busy ? '读取中…' : (this.mode === 'exam' ? '读取全部考试' : '读取全部成绩与统计'), { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.busy ? textSecondary(this.dark()) : Color.White)
            .backgroundColor(this.busy ? controlBg(this.dark(), this.immersive()) : accentFill(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.start())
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
    .padding({ bottom: this.bottomPadding })
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }
}
