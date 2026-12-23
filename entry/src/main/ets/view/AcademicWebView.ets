import { BusinessError } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AppStore } from '../viewmodel/AppStore';
import { AcademicService } from '../service/AcademicService';
import { AcademicRulesService } from '../service/AcademicRulesService';
import { AdaptFeedbackRequest, redactHtmlAndUrl, submitAdaptFeedback } from '../service/AdaptFeedbackService';
import { isLikelyZhengfangUrl, parseExamsAuto, parseGradesAuto } from '../service/UniversalAcademicParser';
import { WebSessionService } from '../service/WebSessionService';
import { extractOrigin, isPollutedJwUrl } from '../service/CookieJar';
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
  @State private feedbackBusy: boolean = false;
  @State private message: string = '';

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
    let currentUrl = '';
    try {
      currentUrl = this.controller.getUrl() ?? '';
    } catch (_) {
    }
    const cookie = WebSessionService.captureIncremental(
      [this.store.settings.jwUrl],
      this.store.sessionForWeb('jw'),
      currentUrl,
      isPollutedJwUrl,
      extractOrigin(this.store.settings.jwUrl)
    );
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
    const baseJw = this.store.settings.jwUrl.trim();
    const rule = AcademicRulesService.findAcademicScriptForUrl(baseJw);
    if (rule !== null) {
      const targetPath = this.mode === 'exam' ? rule.examPagePath.trim() : rule.gradePagePath.trim();
      if (targetPath.length > 0) {
        if (targetPath.startsWith('http://') || targetPath.startsWith('https://')) {
          return targetPath;
        }
        const originMatch = /^https?:\/\/[^/]+/i.exec(baseJw);
        if (originMatch !== null) {
          return `${originMatch[0]}${targetPath.startsWith('/') ? targetPath : `/${targetPath}`}`;
        }
      }
    }
    if (isLikelyZhengfangUrl(baseJw)) {
      return this.mode === 'exam'
        ? AcademicService.examUrl(baseJw)
        : AcademicService.gradeUrl(baseJw);
    }
    return baseJw.length > 0 ? baseJw : 'about:blank';
  }

  private title(): string {
    return this.mode === 'exam' ? '获取考试' : '获取成绩';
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

  private captureHtmlAndUrl(callback: (pageUrl: string, html: string, errMsg: string) => void): void {
    try {
      this.controller.runJavaScript(AcademicService.captureFramesScript(), (error: BusinessError, raw: string) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          callback('', '', error.message);
          return;
        }
        let html = raw ?? '';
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
          pageUrl = this.store.settings.jwUrl.trim();
        }
        callback(pageUrl, html, '');
      });
    } catch (err) {
      callback('', '', err instanceof Error ? err.message : String(err));
    }
  }

  private runUniversalFallback(): void {
    this.captureHtmlAndUrl((pageUrl: string, html: string, errMsg: string) => {
      if (this.disposed) {
        return;
      }
      if (errMsg.length > 0 || html.trim().length < 30) {
        this.fail(errMsg.length > 0 ? `通用页面读取失败：${errMsg}` : '当前页面内容为空，请先进入查询页面');
        return;
      }
      if (this.mode === 'exam') {
        const parsed = parseExamsAuto(pageUrl, html, this.year, this.semester);
        if (parsed.items.length === 0) {
          this.fail(parsed.diagnosticMessage);
          return;
        }
        const sorted = parsed.items.sort((left, right): number =>
          left.startAt !== right.startAt ? left.startAt - right.startAt : left.courseName.localeCompare(right.courseName));
        this.store.saveExamItems(sorted, this.year, this.semester).then((msg: string) => {
          if (this.disposed) return;
          if (msg.length > 0) {
            this.fail(msg);
            return;
          }
          this.stopTimer();
          this.busy = false;
          this.message = `已获取 ${sorted.length} 场考试（${parsed.sourceLabel}）`;
          this.closeTimer = setTimeout(() => {
            if (!this.disposed) {
              this.onClose();
            }
          }, 500);
        }).catch((err: Error) => {
          if (!this.disposed) this.fail(`保存考试信息失败：${err.message}`);
        });
        return;
      }
      const parsedGrades = parseGradesAuto(pageUrl, html, this.year, this.semester);
      if (parsedGrades.items.length === 0) {
        this.fail(parsedGrades.diagnosticMessage);
        return;
      }
      this.store.saveGradeData(parsedGrades.items, parsedGrades.stats, this.year, this.semester).then((msg: string) => {
        if (this.disposed) return;
        if (msg.length > 0) {
          this.fail(msg);
          return;
        }
        this.stopTimer();
        this.busy = false;
        this.message = `已读取 ${parsedGrades.items.length} 门课程成绩（${parsedGrades.sourceLabel}）`;
        this.closeTimer = setTimeout(() => {
          if (!this.disposed) {
            this.onClose();
          }
        }, 500);
      }).catch((err: Error) => {
        if (!this.disposed) this.fail(`保存成绩失败：${err.message}`);
      });
    });
  }

  private sendAdaptFeedback(): void {
    if (this.feedbackBusy || this.busy) {
      return;
    }
    this.feedbackBusy = true;
    this.message = '正在本地脱敏并上传页面样本…';
    this.captureHtmlAndUrl((pageUrl: string, html: string, errMsg: string) => {
      if (this.disposed) {
        return;
      }
      if (errMsg.length > 0 || html.trim().length < 50) {
        this.feedbackBusy = false;
        this.message = errMsg.length > 0 ? `抓取页面失败：${errMsg}` : '当前页面内容过少，请打开查询页面后再反馈';
        return;
      }
      const redacted = redactHtmlAndUrl(html, pageUrl, this.mode === 'grade');
      const hostMatch = /^https?:\/\/([^/]+)/i.exec(redacted.sanitizedUrl);
      const req = new AdaptFeedbackRequest();
      req.schoolName = hostMatch !== null ? hostMatch[1] : this.store.settings.schoolOaUrl;
      req.category = this.mode === 'exam' ? 'exams' : 'grades';
      req.pageUrl = redacted.sanitizedUrl;
      req.parserNote = `HarmonyOS AcademicWebView(${this.mode})`;
      req.appVersion = this.store.currentVersion;
      req.platform = 'HarmonyOS';
      req.frameCount = redacted.frameCount;
      req.redactionSummary = redacted.summary;
      req.html = redacted.sanitizedHtml;
      submitAdaptFeedback(req).then((resp) => {
        if (this.disposed) return;
        if (resp.ok) {
          this.message = resp.ticketNo.length > 0 ? `已发送反馈 ✓ ${resp.ticketNo}` : '已发送反馈 ✓';
        } else {
          this.message = `反馈提交失败：${resp.error.length > 0 ? resp.error : '服务端异常'}`;
        }
      }).catch((err: Error) => {
        if (!this.disposed) {
          this.message = `反馈提交失败：${err.message}`;
        }
      }).finally(() => {
        if (!this.disposed) {
          this.feedbackBusy = false;
        }
      });
    });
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
    let currentUrl = '';
    try {
      currentUrl = this.controller.getUrl() ?? '';
    } catch (_) {
    }
    const targetUrl = currentUrl.trim().length > 0 ? currentUrl : this.store.settings.jwUrl;
    const rule = AcademicRulesService.findAcademicScriptForUrl(targetUrl) ??
      AcademicRulesService.findAcademicScriptForUrl(this.store.settings.jwUrl);
    const customScript = rule !== null
      ? (this.mode === 'exam' ? rule.examScript.trim() : rule.gradeScript.trim())
      : '';
    if (customScript.length > 0) {
      try {
        this.controller.runJavaScript(customScript, (error: BusinessError) => {
          if (this.disposed) return;
          if (error) {
            this.runUniversalFallback();
            return;
          }
          this.poll();
        });
      } catch (_) {
        this.runUniversalFallback();
      }
      return;
    }
    if (!isLikelyZhengfangUrl(targetUrl) && !isLikelyZhengfangUrl(this.store.settings.jwUrl)) {
      this.runUniversalFallback();
      return;
    }
    try {
      const script = this.mode === 'exam'
        ? AcademicService.buildExamScript(this.year, this.semester, this.store.settings.jwUrl)
        : AcademicService.buildGradeScript(this.year, this.semester, this.store.settings.jwUrl);
      this.controller.runJavaScript(script, (error: BusinessError) => {
        if (this.disposed) {
          return;
        }
        if (error) {
          this.runUniversalFallback();
          return;
        }
        this.poll();
      });
    } catch (_) {
      this.runUniversalFallback();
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
        this.runUniversalFallback();
        return;
      }
      const items = (result.examItems ?? []).sort((left, right): number =>
        left.startAt !== right.startAt ? left.startAt - right.startAt : left.courseName.localeCompare(right.courseName));
      if (items.length === 0) {
        this.runUniversalFallback();
        return;
      }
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
      this.runUniversalFallback();
      return;
    }
    const grades = result.gradeItems ?? [];
    if (grades.length === 0) {
      this.runUniversalFallback();
      return;
    }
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

      Stack({ alignContent: Alignment.BottomEnd }) {
        Web({ src: this.url(), controller: this.controller })
          .width('100%')
          .height('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .geolocationAccess(false)
          .onLoadIntercept((event) => {
            const raw = (event?.data?.getRequestUrl() ?? '').trim().toLowerCase();
            const allowHttp = this.store.settings.jwUrl.trim().toLowerCase().startsWith('http://');
            const allowed = raw.startsWith('https://') || raw === 'about:blank' ||
              (allowHttp && raw.startsWith('http://')) ||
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
        if (this.message.length > 0 && !this.message.startsWith('正在读取')) {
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
        }
        Button(this.busy ? '读取中…' : (this.mode === 'exam' ? '读取考试' : '读取成绩'), { type: ButtonType.Capsule })
          .width('100%')
          .height(42)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.busy ? textSecondary(this.dark()) : Color.White)
          .backgroundColor(this.busy ? controlBg(this.dark(), this.immersive()) : accentFill(this.dark()))
          .enabled(!this.busy)
          .onClick(() => this.start())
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
