import { AppStore } from '../viewmodel/AppStore';
import { CourseSummary } from '../model/Course';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  successPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  sheetBlur,
  sheetMaterial,
  softAccentGlassBg
} from './Glass';

@Component
export struct CourseDetailView {
  @ObjectLink store: AppStore;
  @Prop course: CourseSummary = new CourseSummary();
  @Prop showBack: boolean = false;

  private openSafeUrl(rawUrl: string): void {
    const trimmed = rawUrl.trim();
    const lower = trimmed.toLowerCase();
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      this.store.openLink(trimmed).catch(() => {});
    }
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 10 }) {
        if (this.showBack) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(18)
              .fontColor([textPrimary(this.store.isDark())])
          }
          .width(38)
          .height(38)
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
          .accessibilityText('返回')
          .onClick(() => this.store.selectCourse(null))
        }
        Blank()
        Text('课程详情')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(textTertiary(this.store.isDark()))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          // 课程标题卡
          Column({ space: 10 }) {
            Text('学习通网课')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.isDark() ? TodoColors.chaoxingFgDark : TodoColors.chaoxingFg)
              .backgroundColor(this.store.isDark() ? TodoColors.chaoxingBgDark : TodoColors.chaoxingBg)
              .borderRadius(999)
              .padding({ left: 9, right: 9, top: 3, bottom: 3 })

            Text(this.course.name)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.store.isDark()))
              .width('100%')
              .lineHeight(30)

            if (this.course.className.length > 0) {
              Text(this.course.className)
                .fontSize(13.5)
                .fontColor(textSecondary(this.store.isDark()))
                .width('100%')
            }
          }
          .width('100%')
          .padding(18)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))

          // 任务点状态卡
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text('未完成任务点')
                .fontSize(12)
                .fontColor(textTertiary(this.store.isDark()))
              Blank()
              Text(this.course.pendingCount > 0 ? '待学习' : '已全部完成')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.course.pendingCount > 0
                  ? accentPrimary(this.store.isDark())
                  : successPrimary(this.store.isDark()))
                .backgroundColor(this.course.pendingCount > 0
                  ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
                  : (this.store.isDark() ? TodoColors.successSoftDark : TodoColors.successSoft))
                .borderRadius(999)
                .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            }
            .width('100%')

            Text(this.course.pendingCount > 0 ? `${this.course.pendingCount} 项` : '0 项')
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.course.pendingCount > 0
                ? accentPrimary(this.store.isDark())
                : successPrimary(this.store.isDark()))

            Text('任务点按课程汇总，避免几十个小节淹没作业列表。具体任务请在学习通课程页完成。')
              .fontSize(13.5)
              .fontColor(textSecondary(this.store.isDark()))
              .lineHeight(22)
              .width('100%')
          }
          .width('100%')
          .padding(18)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(cardBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundBlurStyle(cardBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .borderRadius(TodoRadius.xl)
          .systemMaterial(cardMaterial(this.store.isDark(), this.store.useImmersiveGlass()))

          Button('打开学习通课程', { type: ButtonType.Capsule })
            .width('100%')
            .height(40)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.store.isDark()))
            .onClick(() => this.openSafeUrl(
              `https://mooc1-2.chaoxing.com/visit/stucoursemiddle?courseid=${this.course.courseId}&clazzid=${this.course.clazzId}&vc=1&cpi=${this.course.personId}`))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 32 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(!this.showBack
      ? Color.Transparent
      : (this.store.useImmersiveGlass()
        ? sheetBg(this.store.isDark(), true)
        : (this.store.isDark() ? TodoColors.pageBgDark : TodoColors.pageBg)))
    .backgroundBlurStyle(this.showBack ? sheetBlur(this.store.useImmersiveGlass()) : BlurStyle.NONE,
      glassBlurOptions(this.store.isDark()))
    .systemMaterial(this.showBack ? sheetMaterial(this.store.isDark(), this.store.useImmersiveGlass()) : undefined)
  }
}
