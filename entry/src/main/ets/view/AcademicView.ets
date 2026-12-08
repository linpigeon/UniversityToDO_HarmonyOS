import { AppStore } from '../viewmodel/AppStore';
import { ExamInfo, GradeInfo } from '../model/Academic';
import { academicYearOptions } from '../service/AcademicPicker';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  borderHairline,
  overduePrimary,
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
  navBg,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';
import { AcademicWebView } from './AcademicWebView';

class GradeBucket {
  label: string = '';
  color: string = '';
  count: number = 0;

  constructor(label: string, color: string, count: number) {
    this.label = label;
    this.color = color;
    this.count = count;
  }
}

@Component
export struct AcademicView {
  @ObjectLink store: AppStore;
  @Prop bottomPadding: number = 82;
  onBack: () => void = () => {};
  @State private tab: number = 0;
  @Link webOpen: boolean;
  @State private message: string = '';

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private overdueSoft(): string {
    return this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft;
  }

  private surfaceSub(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private openAcademicWeb(): void {
    if (!this.store.settings.jwUrl.startsWith('https://')) {
      this.message = '请先在设置 → 账号中填写教务系统 HTTPS 登录地址';
      return;
    }
    this.message = '';
    this.webOpen = true;
  }

  private stepAcademicYear(delta: number): void {
    const next = Math.max(2000, Math.min(2100, this.store.academicYear + delta));
    this.store.setAcademicSelection(next, this.store.academicSemester);
  }

  private shortDateText(value: number): string {
    if (value <= 0) {
      return '待定';
    }
    const date = new Date(value);
    const week = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'][date.getDay()];
    return `${date.getMonth() + 1}月${date.getDate()}日 ${week}`;
  }

  private timeText(value: number): string {
    const date = new Date(value);
    return `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`;
  }

  private examCountdownText(startAt: number, endAt: number): string {
    if (startAt <= 0) {
      return '时间待定';
    }
    const now = Date.now();
    if (endAt > 0 && now > endAt) {
      return '已结束';
    }
    const todayStart = new Date();
    todayStart.setHours(0, 0, 0, 0);
    const examDayStart = new Date(startAt);
    examDayStart.setHours(0, 0, 0, 0);
    const diffDays = Math.round((examDayStart.getTime() - todayStart.getTime()) / 86400000);
    if (diffDays < 0) {
      return '已结束';
    }
    if (diffDays === 0) {
      return '今天';
    }
    if (diffDays === 1) {
      return '明天';
    }
    return `还有 ${diffDays} 天`;
  }

  private isExamFinished(endAt: number): boolean {
    return endAt > 0 && Date.now() > endAt;
  }

  private isGradeFailing(item: GradeInfo): boolean {
    if (item.isVoid) {
      return true;
    }
    const text = item.gradeText.trim();
    if (text === '不及格' || text === '不合格' || text === 'F') {
      return true;
    }
    if (item.hasPercentScore) {
      return item.percentScore < 60;
    }
    return item.gradePoint <= 0;
  }

  private numericScoreForGrade(item: GradeInfo): number {
    if (item.isVoid) {
      return 0;
    }
    if (item.hasPercentScore) {
      return item.percentScore;
    }
    const parsed = Number(item.gradeText.trim());
    if (Number.isFinite(parsed) && item.gradeText.trim().length > 0) {
      return parsed;
    }
    const text = item.gradeText.trim();
    if (text === '优秀' || text === 'A' || text === 'A+' || text === 'A-') {
      return 95;
    }
    if (text === '良好' || text === 'B' || text === 'B+' || text === 'B-') {
      return 85;
    }
    if (text === '中等' || text === 'C' || text === 'C+' || text === 'C-') {
      return 75;
    }
    if (text === '及格' || text === '合格' || text === 'D') {
      return 65;
    }
    if (text === '不及格' || text === '不合格' || text === 'F') {
      return 50;
    }
    if (item.gradePoint >= 4.0) {
      return 92;
    }
    if (item.gradePoint >= 3.0) {
      return 82;
    }
    if (item.gradePoint >= 2.0) {
      return 72;
    }
    if (item.gradePoint > 0) {
      return 64;
    }
    return 50;
  }

  private gradeDistribution(grades: GradeInfo[]): GradeBucket[] {
    let c90 = 0;
    let c80 = 0;
    let c70 = 0;
    let c60 = 0;
    let cFail = 0;
    for (const item of grades) {
      if (this.isGradeFailing(item)) {
        cFail++;
        continue;
      }
      const score = this.numericScoreForGrade(item);
      if (score >= 90) {
        c90++;
      } else if (score >= 80) {
        c80++;
      } else if (score >= 70) {
        c70++;
      } else if (score >= 60) {
        c60++;
      } else {
        cFail++;
      }
    }
    return [
      new GradeBucket('90+', accentPrimary(this.dark()), c90),
      new GradeBucket('80–89', this.dark() ? TodoColors.waterDark : TodoColors.water, c80),
      new GradeBucket('70–79', this.dark() ? TodoColors.warningBorderDark : TodoColors.warningBorder, c70),
      new GradeBucket('60–69', this.dark() ? '#8FA2BE' : '#5E6E87', c60),
      new GradeBucket('<60', overduePrimary(this.dark()), cFail)
    ];
  }

  private graduationProgressPct(): number {
    const required = this.store.gradeCache.stats.minimumGraduationCredits;
    const earned = this.store.gradeCache.stats.earnedCredits;
    if (required <= 0) {
      return earned > 0 ? 100 : 0;
    }
    return Math.max(0, Math.min(100, Math.round((earned / required) * 100)));
  }

  private remainingGraduationText(): string {
    const required = this.store.gradeCache.stats.minimumGraduationCredits;
    const earned = this.store.gradeCache.stats.earnedCredits;
    if (required <= 0) {
      return '暂无最低毕业学分要求数据';
    }
    const diff = required - earned;
    return diff > 0 ? `距毕业还差 ${diff.toFixed(1)} 学分` : '已达到最低毕业学分';
  }

  private gradeDisplayText(item: GradeInfo): string {
    if (item.gradeText.length > 0) {
      return item.gradeText;
    }
    return item.hasPercentScore ? `${item.percentScore}` : '—';
  }

  @Builder
  examCard(item: ExamInfo) {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(item.courseName)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (item.retakeFlag === '是') {
              Text('重修')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(overduePrimary(this.dark()))
                .backgroundColor(this.overdueSoft())
                .borderRadius(8)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            }
          }
          .width('100%')

          Text(item.examName.length > 0 ? item.examName : '期末考试')
            .fontSize(12)
            .fontColor(textSecondary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        // 右侧柔蓝高亮时间块
        Column({ space: 3 }) {
          Text(this.examCountdownText(item.startAt, item.endAt))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isExamFinished(item.endAt) ? textTertiary(this.dark()) : accentPrimary(this.dark()))
          Text(this.shortDateText(item.startAt))
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isExamFinished(item.endAt) ? textSecondary(this.dark()) : textPrimary(this.dark()))
          if (item.startAt > 0 && item.endAt > 0) {
            Text(`${this.timeText(item.startAt)}–${this.timeText(item.endAt)}`)
              .fontSize(10.5)
              .fontColor(this.isExamFinished(item.endAt) ? textTertiary(this.dark()) : accentPrimary(this.dark()))
          }
        }
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(this.isExamFinished(item.endAt) ? this.surfaceSub() : softAccentGlassBg(this.dark(), this.immersive()))
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column()
        .width('100%')
        .height(0.5)
        .backgroundColor(borderHairline(this.dark()))

      Row({ space: 8 }) {
        Text([item.location, item.campus].filter((value: string): boolean => value.length > 0).join(' · ') || '考场待公布')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(item.seatNumber.length > 0 ? `座号 ${item.seatNumber}` : '座号未注明')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(textSecondary(this.dark()))
          .backgroundColor(this.surfaceSub())
          .borderRadius(8)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })

        if (item.examMethod.length > 0) {
          Text(item.examMethod)
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .borderRadius(8)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  gradeOverviewHeroCard() {
    Row({ space: 14 }) {
      Column({ space: 6 }) {
        Text('加权平均绩点')
          .fontSize(12)
          .fontColor(textSecondary(this.dark()))

        Text(this.store.gradeCache.stats.weightedGradePoint.toFixed(2))
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(accentPrimary(this.dark()))

        Row({ space: 10 }) {
          Text(`均分 ${this.store.gradeCache.stats.averageScore.toFixed(1)}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.dark()))
          Text(`已修 ${this.store.gradeCache.stats.earnedCredits.toFixed(1)} 学分`)
            .fontSize(12)
            .fontColor(textSecondary(this.dark()))
        }

        Text(this.remainingGraduationText())
          .fontSize(11)
          .fontColor(textTertiary(this.dark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.store.gradeCache.stats.plannedCourseCount > 0) {
          Text(`执行计划 ${this.store.gradeCache.stats.plannedCourseCount} 门`)
            .fontSize(10.5)
            .fontColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .borderRadius(8)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Stack({ alignContent: Alignment.Center }) {
        Progress({
          value: Math.max(0, this.store.gradeCache.stats.earnedCredits),
          total: Math.max(
            1,
            this.store.gradeCache.stats.minimumGraduationCredits > 0
              ? this.store.gradeCache.stats.minimumGraduationCredits
              : Math.max(1, this.store.gradeCache.stats.earnedCredits)
          ),
          type: ProgressType.Ring
        })
          .width(88)
          .height(88)
          .color(accentPrimary(this.dark()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .style({ strokeWidth: 8 })

        Column({ space: 1 }) {
          Text(this.store.gradeCache.stats.minimumGraduationCredits > 0
            ? `${this.graduationProgressPct()}%`
            : `${this.store.gradeCache.stats.earnedCredits.toFixed(0)}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(textPrimary(this.dark()))
          Text(this.store.gradeCache.stats.minimumGraduationCredits > 0
            ? `${this.store.gradeCache.stats.earnedCredits.toFixed(0)}/${this.store.gradeCache.stats.minimumGraduationCredits.toFixed(0)}`
            : '已修学分')
            .fontSize(9.5)
            .fontColor(textTertiary(this.dark()))
        }
        .alignItems(HorizontalAlign.Center)
      }
      .width(88)
      .height(88)
    }
    .width('100%')
    .padding(18)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  gradeDistributionCard(grades: GradeInfo[]) {
    Column({ space: 10 }) {
      Row() {
        Text('成绩分布')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)
        Text(`共 ${grades.length} 门`)
          .fontSize(11)
          .fontColor(textTertiary(this.dark()))
      }
      .width('100%')

      Row({ space: 2 }) {
        ForEach(this.gradeDistribution(grades), (bucket: GradeBucket) => {
          if (bucket.count > 0) {
            Column()
              .layoutWeight(bucket.count)
              .height(10)
              .backgroundColor(bucket.color)
          }
        }, (bucket: GradeBucket) => `bar-${bucket.label}-${bucket.count}-${this.dark() ? 1 : 0}`)
      }
      .width('100%')
      .height(10)
      .borderRadius(5)
      .clip(true)
      .backgroundColor(this.surfaceSub())

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(this.gradeDistribution(grades), (bucket: GradeBucket) => {
          Row({ space: 4 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(bucket.color)
            Text(`${bucket.label}`)
              .fontSize(10.5)
              .fontColor(textSecondary(this.dark()))
            Text(`${bucket.count}`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
          }
          .margin({ right: 6, top: 2 })
        }, (bucket: GradeBucket) => `leg-${bucket.label}-${bucket.count}-${this.dark() ? 1 : 0}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  gradeCard(item: GradeInfo) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(item.courseName)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text([
          item.courseNature,
          item.credits > 0 ? `${item.credits} 学分` : '',
          `绩点 ${item.gradePoint.toFixed(2)}`,
          item.teacher.length > 0 ? item.teacher : ''
        ].filter((value: string): boolean => value.length > 0).join(' · '))
          .fontSize(11)
          .fontColor(textTertiary(this.dark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 2 }) {
        Text(this.gradeDisplayText(item))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isGradeFailing(item) ? overduePrimary(this.dark()) : accentPrimary(this.dark()))
          .maxLines(1)
        Text(this.isGradeFailing(item) ? '未通过' : '成绩')
          .fontSize(9.5)
          .fontColor(this.isGradeFailing(item) ? overduePrimary(this.dark()) : textSecondary(this.dark()))
      }
      .width(72)
      .padding({ left: 6, right: 6, top: 8, bottom: 8 })
      .borderRadius(12)
      .backgroundColor(this.isGradeFailing(item) ? this.overdueSoft() : softAccentGlassBg(this.dark(), this.immersive()))
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .padding(15)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  emptyStateCard(title: string, subtitle: string) {
    Column({ space: 14 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.calendar_badge_clock'))
          .fontSize(32)
          .fontColor([accentPrimary(this.dark())])
      }
      .width(64)
      .height(64)
      .borderRadius(32)
      .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 4 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
        Text(subtitle)
          .fontSize(12)
          .fontColor(textTertiary(this.dark()))
          .textAlign(TextAlign.Center)
      }
      .alignItems(HorizontalAlign.Center)

      Button('打开教务页面同步', { type: ButtonType.Capsule })
        .height(40)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
        .backgroundColor(accentFill(this.dark()))
        .padding({ left: 22, right: 22 })
        .onClick(() => this.openAcademicWeb())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 36, bottom: 36 })
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Stack() {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(17)
              .fontColor([textPrimary(this.dark())])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('返回')
          .accessibilityDescription('返回')
          .onClick(() => this.onBack())

          Text('考试与成绩')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(textPrimary(this.dark()))
            .layoutWeight(1)

          Button('从教务获取', { type: ButtonType.Capsule })
            .height(36)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .padding({ left: 16, right: 16 })
            .onClick(() => this.openAcademicWeb())
        }
        .width('100%')
        .padding({ left: 10, right: 16, top: 14, bottom: 8 })

        Row({ space: 4 }) {
          Button('考试信息', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.tab === 0 ? accentPrimary(this.dark()) : textSecondary(this.dark()))
            .backgroundColor(this.tab === 0 ? (this.dark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
            .borderWidth(this.tab === 0 && this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.tab = 0)
          Button('学分与成绩', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 1 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.tab === 1 ? accentPrimary(this.dark()) : textSecondary(this.dark()))
            .backgroundColor(this.tab === 1 ? (this.dark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
            .borderWidth(this.tab === 1 && this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.tab = 1)
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(4)
        .margin({ left: 16, right: 16, bottom: 10 })
        .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)

        // 学年下拉选择器 + 左右步进 + 学期选择
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Button('−', { type: ButtonType.Circle })
              .width(36)
              .height(36)
              .fontSize(16)
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(controlBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .accessibilityText('上一学年')
              .onClick(() => this.stepAcademicYear(-1))

            Select(academicYearOptions())
              .value(`${this.store.academicYear}–${this.store.academicYear + 1} 学年`)
              .selected(Math.max(0, Math.min(100, 2100 - this.store.academicYear)))
              .fontColor(textPrimary(this.dark()))
              .selectedOptionFontColor(accentPrimary(this.dark()))
              .optionFontColor(textPrimary(this.dark()))
              .backgroundColor(controlBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .borderRadius(18)
              .menuBackgroundColor(navBg(this.dark(), this.immersive()))
              .menuBackgroundBlurStyle(cardBlur(this.immersive()))
              .layoutWeight(1)
              .height(36)
              .onSelect((index: number) => {
                this.store.setAcademicSelection(2100 - index, this.store.academicSemester);
              })

            Button('+', { type: ButtonType.Circle })
              .width(36)
              .height(36)
              .fontSize(16)
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(controlBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .accessibilityText('下一学年')
              .onClick(() => this.stepAcademicYear(1))
          }
          .width('100%')

          Row({ space: 6 }) {
            ForEach([1, 2, 3], (semester: number) => {
              Button(`第${semester}学期`, { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .fontWeight(this.store.academicSemester === semester ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.store.academicSemester === semester
                  ? accentPrimary(this.dark())
                  : textSecondary(this.dark()))
                .backgroundColor(this.store.academicSemester === semester
                  ? softAccentGlassBg(this.dark(), this.immersive())
                  : controlBg(this.dark(), this.immersive()))
                .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .onClick(() => this.store.setAcademicSelection(this.store.academicYear, semester))
            }, (semester: number) =>
              `${semester}-${this.store.academicSemester}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })

        Text('学年和学期仅用于筛选；从教务获取时会保存全部学期的考试和成绩。')
          .fontSize(10.5)
          .fontColor(textTertiary(this.dark()))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 6 })

        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(11.5)
            .fontColor(overduePrimary(this.dark()))
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 6 })
        }

        Scroll() {
          Column({ space: 12 }) {
            if (this.tab === 0) {
              if (this.store.visibleExams().length === 0) {
                this.emptyStateCard(
                  '当前筛选学期暂无考试缓存',
                  '登录正方教务系统后，将自动同步本学期与往期考试安排'
                )
              } else {
                ForEach(this.store.visibleExams(), (item: ExamInfo, index: number) => {
                  this.examCard(item)
                }, (item: ExamInfo, index: number) =>
                  `${index}-${item.academicYear}-${item.semester}-${item.courseCode}-${item.courseName}-` +
                  `${item.examName}-${item.startAt}-${item.location}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
              }
            } else {
              this.gradeOverviewHeroCard()

              if (this.store.visibleGrades().length === 0) {
                this.emptyStateCard(
                  '当前筛选学期暂无成绩缓存',
                  '点击下方按钮从教务系统获取当前及历史学期成绩'
                )
              } else {
                this.gradeDistributionCard(this.store.visibleGrades())

                ForEach(this.store.visibleGrades(), (item: GradeInfo, index: number) => {
                  this.gradeCard(item)
                }, (item: GradeInfo, index: number) =>
                  `${index}-${item.academicYear}-${item.semester}-${item.courseCode}-${item.courseName}-` +
                  `${item.gradeText}-${item.credits}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
              }
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: Math.max(96, this.bottomPadding + 16) })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
      }
      .width('100%')
      .height('100%')

      if (this.webOpen) {
        AcademicWebView({
          store: this.store,
          bottomPadding: this.bottomPadding,
          mode: this.tab === 0 ? 'exam' : 'grade',
          year: this.store.academicYear,
          semester: this.store.academicSemester,
          onClose: () => this.webOpen = false
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
