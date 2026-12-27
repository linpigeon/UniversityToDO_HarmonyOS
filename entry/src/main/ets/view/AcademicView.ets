import { LengthMetrics } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { isValidJwUrl } from '../model/AppSettings';
import { ExamInfo, GradeInfo } from '../model/Academic';
import { academicYearOptions, parseTermDate, termDateText } from '../service/AcademicPicker';
import { formatClockTime, parseClockTime } from '../service/TimeIntervalHelper';
import {
  TodoColors,
  TodoRadius,
  accentFill,
  accentPrimary,
  accentSoftBg,
  borderHairline,
  overduePrimary,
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
  @State private manualModalOpen: boolean = false;
  @State private manualCourseName: string = '';
  @State private manualExamDate: string = '';
  @State private manualStartTime: string = '09:00';
  @State private manualEndTime: string = '11:00';
  @State private manualLocation: string = '';
  @State private manualSeatNumber: string = '';
  @State private manualRemark: string = '';
  @State private manualError: string = '';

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
    if (!isValidJwUrl(this.store.settings.jwUrl)) {
      this.message = '请先在设置中填写有效的教务地址';
      return;
    }
    this.message = '';
    this.webOpen = true;
  }

  private openManualExamModal(): void {
    const now = new Date();
    const yyyy = now.getFullYear();
    const mm = `${now.getMonth() + 1}`.padStart(2, '0');
    const dd = `${now.getDate()}`.padStart(2, '0');
    this.manualCourseName = '';
    this.manualExamDate = `${yyyy}-${mm}-${dd}`;
    this.manualStartTime = '09:00';
    this.manualEndTime = '11:00';
    this.manualLocation = '';
    this.manualSeatNumber = '';
    this.manualRemark = '';
    this.manualError = '';
    this.manualModalOpen = true;
  }

  private parseManualDateTime(dateStr: string, timeStr: string): number {
    const dMatch = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(dateStr.trim());
    const tMatch = /^(\d{1,2}):(\d{2})$/.exec(timeStr.trim());
    if (dMatch === null || tMatch === null) {
      return 0;
    }
    const y = Number(dMatch[1]);
    const m = Number(dMatch[2]);
    const d = Number(dMatch[3]);
    const hh = Number(tMatch[1]);
    const min = Number(tMatch[2]);
    const ts = new Date(y, m - 1, d, hh, min, 0, 0).getTime();
    return Number.isFinite(ts) ? ts : 0;
  }

  private submitManualExam(): void {
    const course = this.manualCourseName.trim();
    if (course.length === 0) {
      this.manualError = '请输入课程名称';
      return;
    }
    let startAt = 0;
    let endAt = 0;
    if (this.manualExamDate.trim().length > 0) {
      startAt = this.parseManualDateTime(this.manualExamDate, this.manualStartTime);
      endAt = this.parseManualDateTime(this.manualExamDate, this.manualEndTime);
      if (startAt <= 0 || endAt <= startAt) {
        this.manualError = '请检查日期（YYYY-MM-DD）与起止时间（HH:mm）';
        return;
      }
    }
    const exam = new ExamInfo();
    exam.academicYear = this.store.academicYear;
    exam.semester = this.store.academicSemester;
    exam.courseName = course;
    exam.examName = '手动补录';
    exam.location = this.manualLocation.trim();
    exam.seatNumber = this.manualSeatNumber.trim();
    exam.remark = this.manualRemark.trim();
    exam.startAt = startAt;
    exam.endAt = endAt;
    exam.isManual = true;
    this.store.addManualExam(exam).then((err: string) => {
      if (err.length > 0) {
        this.manualError = err;
        return;
      }
      this.manualModalOpen = false;
      this.tab = 0;
    }).catch((err: Error) => {
      this.manualError = err.message;
    });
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

  private isExamFinished(endAt: number, startAt: number = 0): boolean {
    if (endAt > 0) {
      return Date.now() > endAt;
    }
    if (startAt > 0) {
      const todayStart = new Date();
      todayStart.setHours(0, 0, 0, 0);
      return startAt < todayStart.getTime();
    }
    return false;
  }

  private isExamUrgent(item: ExamInfo): boolean {
    const label = this.examCountdownText(item.startAt, item.endAt);
    return label === '今天' || label === '明天';
  }

  private sortedVisibleExams(): ExamInfo[] {
    const source = this.store.visibleExams();
    const upcoming: ExamInfo[] = [];
    const finished: ExamInfo[] = [];
    for (const exam of source) {
      if (this.isExamFinished(exam.endAt, exam.startAt)) {
        finished.push(exam);
      } else {
        upcoming.push(exam);
      }
    }
    upcoming.sort((a: ExamInfo, b: ExamInfo): number => {
      const aHasTime = a.startAt > 0;
      const bHasTime = b.startAt > 0;
      if (aHasTime && bHasTime) {
        return a.startAt - b.startAt;
      }
      if (aHasTime !== bHasTime) {
        return aHasTime ? -1 : 1;
      }
      return a.courseName.localeCompare(b.courseName);
    });
    finished.sort((a: ExamInfo, b: ExamInfo): number => b.startAt - a.startAt);
    return upcoming.concat(finished);
  }

  private examSubtitle(item: ExamInfo): string {
    const name = item.examName.trim();
    if (name.length === 0 || name === '期末考试' || /^\d{4}[-–]\d{4}[-–]?\d?学期?期末考试$/.test(name)) {
      return '';
    }
    return name;
  }

  private upcomingExamsCount(exams: ExamInfo[]): number {
    let count = 0;
    for (const exam of exams) {
      if (!this.isExamFinished(exam.endAt, exam.startAt)) {
        count++;
      }
    }
    return count;
  }

  private nextUpcomingExam(exams: ExamInfo[]): ExamInfo | null {
    for (const exam of exams) {
      if (!this.isExamFinished(exam.endAt, exam.startAt)) {
        return exam;
      }
    }
    return null;
  }

  private latestTermWithData(forGrade: boolean): number[] | null {
    let bestYear = 0;
    let bestSem = 0;
    let bestScore = -1;
    const curYear = this.store.academicYear;
    const curSem = this.store.academicSemester;
    if (forGrade) {
      for (const grade of this.store.gradeCache.grades) {
        if (grade.academicYear <= 0 || grade.semester <= 0) {
          continue;
        }
        if (grade.academicYear === curYear && grade.semester === curSem) {
          continue;
        }
        const score = grade.academicYear * 10 + grade.semester;
        if (score > bestScore) {
          bestScore = score;
          bestYear = grade.academicYear;
          bestSem = grade.semester;
        }
      }
    } else {
      for (const exam of this.store.examCache.items) {
        if (exam.academicYear <= 0 || exam.semester <= 0) {
          continue;
        }
        if (exam.academicYear === curYear && exam.semester === curSem) {
          continue;
        }
        const score = exam.academicYear * 10 + exam.semester;
        if (score > bestScore) {
          bestScore = score;
          bestYear = exam.academicYear;
          bestSem = exam.semester;
        }
      }
    }
    return bestScore > 0 ? [bestYear, bestSem] : null;
  }

  private cardBorderWidth(): number {
    return this.immersive() ? 0.75 : 0.5;
  }

  private cardBorderColor(): string {
    return this.immersive() ? glassHighlightColor(this.dark(), true) : borderHairline(this.dark());
  }

  private successSoft(): string {
    return this.dark() ? TodoColors.successSoftDark : TodoColors.successSoft;
  }

  private openManualDatePicker(): void {
    const base = parseTermDate(this.manualExamDate) ?? new Date();
    DatePickerDialog.show({
      selected: base,
      onAccept: (value: DatePickerResult) => {
        const y = value.year ?? base.getFullYear();
        const m = value.month ?? base.getMonth();
        const d = value.day ?? base.getDate();
        const text = termDateText(y, m, d);
        if (text.length > 0) {
          this.manualExamDate = text;
        }
      }
    });
  }

  private openManualTimePicker(isStart: boolean): void {
    const current = isStart ? this.manualStartTime : this.manualEndTime;
    const fallbackHour = isStart ? 9 : 11;
    TimePickerDialog.show({
      selected: parseClockTime(current, fallbackHour, 0),
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult) => {
        const hhmm = formatClockTime(value.hour ?? fallbackHour, value.minute ?? 0);
        if (isStart) {
          this.manualStartTime = hhmm;
        } else {
          this.manualEndTime = hhmm;
        }
      }
    });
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
      return '暂无毕业学分要求';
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
  examSummaryBar(exams: ExamInfo[]) {
    Row({ space: 8 }) {
      Row({ space: 6 }) {
        Text(`共 ${exams.length} 门`)
          .fontSize(12)
          .fontColor(textSecondary(this.dark()))
        Text('·')
          .fontSize(12)
          .fontColor(textTertiary(this.dark()))
        Text(`待考 ${this.upcomingExamsCount(exams)}`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(accentPrimary(this.dark()))
        Text('·')
          .fontSize(12)
          .fontColor(textTertiary(this.dark()))
        Text(`已结束 ${exams.length - this.upcomingExamsCount(exams)}`)
          .fontSize(12)
          .fontColor(textTertiary(this.dark()))
      }
      .layoutWeight(1)

      if (this.nextUpcomingExam(exams) !== null) {
        Text(`下场 ${this.examCountdownText(this.nextUpcomingExam(exams)!.startAt, this.nextUpcomingExam(exams)!.endAt)}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .borderRadius(999)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      } else {
        Text('已全部考完')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(successPrimary(this.dark()))
          .backgroundColor(this.successSoft())
          .borderRadius(999)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.lg)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  examCard(item: ExamInfo) {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Column()
          .width(3.5)
          .height(36)
          .borderRadius(2)
          .backgroundColor(this.isExamFinished(item.endAt, item.startAt)
            ? borderHairline(this.dark())
            : accentPrimary(this.dark()))

        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(item.courseName)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (item.isManual) {
              Text('手动')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(accentPrimary(this.dark()))
                .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                .borderRadius(8)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            }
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

          if (this.examSubtitle(item).length > 0) {
            Text(this.examSubtitle(item))
              .fontSize(12)
              .fontColor(textSecondary(this.dark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        // 右侧时间块
        Column({ space: 3 }) {
          if (!this.isExamFinished(item.endAt, item.startAt) && this.isExamUrgent(item)) {
            Text(this.examCountdownText(item.startAt, item.endAt))
              .fontSize(10.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .borderRadius(8)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
          } else {
            Text(this.examCountdownText(item.startAt, item.endAt))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isExamFinished(item.endAt, item.startAt)
                ? textTertiary(this.dark())
                : accentPrimary(this.dark()))
          }
          Text(this.shortDateText(item.startAt))
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isExamFinished(item.endAt, item.startAt) ? textSecondary(this.dark()) : textPrimary(this.dark()))
          if (item.startAt > 0 && item.endAt > 0) {
            Text(`${this.timeText(item.startAt)}–${this.timeText(item.endAt)}`)
              .fontSize(10.5)
              .fontColor(this.isExamFinished(item.endAt, item.startAt)
                ? textTertiary(this.dark())
                : accentPrimary(this.dark()))
          }
        }
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(this.isExamFinished(item.endAt, item.startAt)
          ? this.surfaceSub()
          : softAccentGlassBg(this.dark(), this.immersive()))
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column()
        .width('100%')
        .height(0.5)
        .backgroundColor(borderHairline(this.dark()))

      Row({ space: 8 }) {
        Text([item.location, item.campus].filter((value: string): boolean => value.length > 0).join(' · ') || '考场待定')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(item.seatNumber.length > 0 ? `座号 ${item.seatNumber}` : '无座号')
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

        if (item.isManual && item.id.length > 0) {
          Button('删除', { type: ButtonType.Capsule })
            .height(24)
            .fontSize(10.5)
            .fontColor(overduePrimary(this.dark()))
            .backgroundColor(this.overdueSoft())
            .padding({ left: 10, right: 10 })
            .onClick(() => {
              this.store.deleteManualExam(item.id).catch(() => {});
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (item.remark.length > 0) {
        Text(item.remark)
          .fontSize(11)
          .fontColor(textSecondary(this.dark()))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.xl)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
    .opacity(this.isExamFinished(item.endAt, item.startAt) ? 0.78 : 1)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  gradeOverviewHeroCard() {
    Row({ space: 14 }) {
      Column({ space: 6 }) {
        Text('加权绩点')
          .fontSize(12)
          .fontColor(textSecondary(this.dark()))

        Text(this.store.gradeCache.stats.weightedGradePoint.toFixed(2))
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(accentPrimary(this.dark()))

        Text(`均分 ${this.store.gradeCache.stats.averageScore.toFixed(1)}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))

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
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.xl)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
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
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.xl)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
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
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.xl)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
  }

  @Builder
  emptyStateCard(title: string, forGrade: boolean) {
    Column({ space: 12 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.calendar_badge_clock'))
          .fontSize(30)
          .fontColor([accentPrimary(this.dark())])
      }
      .width(60)
      .height(60)
      .borderRadius(30)
      .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(textPrimary(this.dark()))

      Text('可切换有记录的学期或从教务系统同步')
        .fontSize(12)
        .fontColor(textSecondary(this.dark()))
        .textAlign(TextAlign.Center)
        .lineHeight(18)

      Flex({
        wrap: FlexWrap.Wrap,
        justifyContent: FlexAlign.Center,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) }
      }) {
        if (this.latestTermWithData(forGrade) !== null) {
          Button(`查看 ${this.latestTermWithData(forGrade)![0]}–${this.latestTermWithData(forGrade)![0] + 1} 第${this.latestTermWithData(forGrade)![1]}学期`,
            { type: ButtonType.Capsule })
            .height(34)
            .padding({ left: 14, right: 14 })
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.dark()))
            .onClick(() => {
              const target = this.latestTermWithData(forGrade);
              if (target !== null) {
                this.store.setAcademicSelection(target[0], target[1]);
              }
            })
        }

        Button('从教务获取', { type: ButtonType.Capsule })
          .height(34)
          .padding({ left: 14, right: 14 })
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.latestTermWithData(forGrade) !== null ? accentPrimary(this.dark()) : Color.White)
          .backgroundColor(this.latestTermWithData(forGrade) !== null
            ? accentSoftBg(this.dark())
            : accentFill(this.dark()))
          .onClick(() => this.openAcademicWeb())

        if (!forGrade) {
          Button('手动添加', { type: ButtonType.Capsule })
            .height(34)
            .padding({ left: 14, right: 14 })
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.dark()))
            .backgroundColor(this.surfaceSub())
            .onClick(() => this.openManualExamModal())
        }
      }
      .width('100%')
      .padding({ top: 4 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 32, bottom: 28 })
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.cardBorderWidth())
    .borderColor(this.cardBorderColor())
    .borderRadius(TodoRadius.xl)
    .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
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
          .shadow({ radius: 6, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
          .accessibilityText('返回')
          .accessibilityDescription('返回')
          .onClick(() => this.onBack())

          Text('考试与成绩')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(textPrimary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(17)
              .fontColor([textPrimary(this.dark())])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .shadow({ radius: 6, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
          .accessibilityText('全站搜索')
          .accessibilityDescription('全站搜索')
          .onClick(() => this.store.beginGlobalSearch(''))

          if (this.tab === 0) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(17)
                .fontColor([textPrimary(this.dark())])
            }
            .width(36)
            .height(36)
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .shadow({ radius: 6, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })
            .accessibilityText('添加考试')
            .accessibilityDescription('手动添加考试')
            .onClick(() => this.openManualExamModal())
          }

          Button('教务获取', { type: ButtonType.Capsule })
            .height(36)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.dark()))
            .backgroundBlurStyle(BlurStyle.NONE)
            .padding({ left: 12, right: 12 })
            .onClick(() => this.openAcademicWeb())
        }
        .width('100%')
        .padding({ left: 10, right: 16, top: 14, bottom: 8 })

        Row({ space: 4 }) {
          Button('考试信息', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 0 ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.tab === 0 ? Color.White : textSecondary(this.dark()))
            .backgroundColor(this.tab === 0 ? accentFill(this.dark()) : Color.Transparent)
            .onClick(() => this.tab = 0)
          Button('学分与成绩', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 1 ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.tab === 1 ? Color.White : textSecondary(this.dark()))
            .backgroundColor(this.tab === 1 ? accentFill(this.dark()) : Color.Transparent)
            .onClick(() => this.tab = 1)
        }
        .alignSelf(ItemAlign.Stretch)
        .height(42)
        .padding(4)
        .margin({ left: 16, right: 16, bottom: 10 })
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.cardBorderWidth())
        .borderColor(this.cardBorderColor())
        .borderRadius(21)
        .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })

        // 紧凑磨砂学年与学期控制卡
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(14)
                .fontColor([accentPrimary(this.dark())])
            }
            .width(32)
            .height(32)
            .backgroundColor(this.surfaceSub())
            .accessibilityText('上一学年')
            .onClick(() => this.stepAcademicYear(-1))

            Select(academicYearOptions())
              .value(`${this.store.academicYear}–${this.store.academicYear + 1} 学年`)
              .selected(Math.max(0, Math.min(100, 2100 - this.store.academicYear)))
              .font({ size: 14, weight: FontWeight.Medium })
              .fontColor(textPrimary(this.dark()))
              .selectedOptionFontColor(accentPrimary(this.dark()))
              .optionFontColor(textPrimary(this.dark()))
              .backgroundColor(Color.Transparent)
              .menuBackgroundColor(navBg(this.dark(), this.immersive()))
              .menuBackgroundBlurStyle(cardBlur(this.immersive()))
              .layoutWeight(1)
              .height(32)
              .onSelect((index: number) => {
                this.store.setAcademicSelection(2100 - index, this.store.academicSemester);
              })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(14)
                .fontColor([accentPrimary(this.dark())])
            }
            .width(32)
            .height(32)
            .backgroundColor(this.surfaceSub())
            .accessibilityText('下一学年')
            .onClick(() => this.stepAcademicYear(1))
          }
          .width('100%')

          Row({ space: 4 }) {
            ForEach([1, 2, 3], (semester: number) => {
              Button(`第${semester}学期`, { type: ButtonType.Capsule })
                .layoutWeight(1)
                .height(28)
                .fontSize(12)
                .fontWeight(this.store.academicSemester === semester ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.store.academicSemester === semester
                  ? accentPrimary(this.dark())
                  : textSecondary(this.dark()))
                .backgroundColor(this.store.academicSemester === semester
                  ? (this.dark() ? '#2C3548' : '#FFFFFF')
                  : Color.Transparent)
                .shadow(this.store.academicSemester === semester
                  ? { radius: 4, color: this.dark() ? '#20000000' : '#0D000000', offsetY: 1 }
                  : { radius: 0, color: Color.Transparent })
                .onClick(() => this.store.setAcademicSelection(this.store.academicYear, semester))
            }, (semester: number) =>
              `${semester}-${this.store.academicSemester}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
          }
          .width('100%')
          .height(34)
          .padding(3)
          .borderRadius(15)
          .backgroundColor(this.surfaceSub())
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(10)
        .margin({ left: 16, right: 16, bottom: 10 })
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.cardBorderWidth())
        .borderColor(this.cardBorderColor())
        .borderRadius(TodoRadius.xl)
        .shadow({ radius: 8, color: this.dark() ? '#1A000000' : '#0B000000', offsetY: 2 })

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
                this.emptyStateCard('当前学期暂无考试', false)
              } else {
                this.examSummaryBar(this.sortedVisibleExams())

                ForEach(this.sortedVisibleExams(), (item: ExamInfo, index: number) => {
                  this.examCard(item)
                }, (item: ExamInfo, index: number) =>
                  `${index}-${item.id}-${item.isManual ? 1 : 0}-${item.academicYear}-${item.semester}-${item.courseCode}-${item.courseName}-` +
                  `${item.examName}-${item.startAt}-${item.endAt}-${item.location}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
              }
            } else {
              this.gradeOverviewHeroCard()

              if (this.store.visibleGrades().length === 0) {
                this.emptyStateCard('当前学期暂无成绩', true)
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

      if (this.manualModalOpen) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('rgba(15, 23, 42, 0.45)')
            .onClick(() => this.manualModalOpen = false)

          Column({ space: 10 }) {
            Row() {
              Text('添加考试')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(textPrimary(this.dark()))
                .layoutWeight(1)
              Button('关闭', { type: ButtonType.Capsule })
                .height(28)
                .fontSize(11)
                .fontColor(textSecondary(this.dark()))
                .backgroundColor(controlBg(this.dark(), this.immersive()))
                .onClick(() => this.manualModalOpen = false)
            }
            .width('100%')

            TextInput({ placeholder: '课程名称（必填）', text: this.manualCourseName })
              .height(40)
              .fontSize(13.5)
              .fontColor(textPrimary(this.dark()))
              .placeholderColor(textTertiary(this.dark()))
              .backgroundColor(this.surfaceSub())
              .borderRadius(12)
              .onChange((val: string) => this.manualCourseName = val)

            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.calendar'))
                .fontSize(15)
                .fontColor([accentPrimary(this.dark())])
              Text('考试日期')
                .fontSize(13)
                .fontColor(textSecondary(this.dark()))
                .layoutWeight(1)
              Text(this.manualExamDate.length > 0 ? this.manualExamDate : '选择日期')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(accentPrimary(this.dark()))
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([textTertiary(this.dark())])
            }
            .width('100%')
            .height(42)
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor(this.surfaceSub())
            .onClick(() => this.openManualDatePicker())

            Row({ space: 8 }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.clock'))
                  .fontSize(14)
                  .fontColor([accentPrimary(this.dark())])
                Text('开始')
                  .fontSize(12.5)
                  .fontColor(textSecondary(this.dark()))
                Blank()
                Text(this.manualStartTime)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
              }
              .layoutWeight(1)
              .height(42)
              .padding({ left: 12, right: 12 })
              .borderRadius(12)
              .backgroundColor(this.surfaceSub())
              .onClick(() => this.openManualTimePicker(true))

              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.clock'))
                  .fontSize(14)
                  .fontColor([accentPrimary(this.dark())])
                Text('结束')
                  .fontSize(12.5)
                  .fontColor(textSecondary(this.dark()))
                Blank()
                Text(this.manualEndTime)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
              }
              .layoutWeight(1)
              .height(42)
              .padding({ left: 12, right: 12 })
              .borderRadius(12)
              .backgroundColor(this.surfaceSub())
              .onClick(() => this.openManualTimePicker(false))
            }
            .width('100%')

            Row({ space: 8 }) {
              TextInput({ placeholder: '考试地点', text: this.manualLocation })
                .layoutWeight(2)
                .height(40)
                .fontSize(13.5)
                .backgroundColor(this.surfaceSub())
                .borderRadius(12)
                .onChange((val: string) => this.manualLocation = val)
              TextInput({ placeholder: '座号', text: this.manualSeatNumber })
                .layoutWeight(1)
                .height(40)
                .fontSize(13.5)
                .backgroundColor(this.surfaceSub())
                .borderRadius(12)
                .onChange((val: string) => this.manualSeatNumber = val)
            }
            .width('100%')

            TextInput({ placeholder: '备注（选填）', text: this.manualRemark })
              .height(40)
              .fontSize(13.5)
              .backgroundColor(this.surfaceSub())
              .borderRadius(12)
              .onChange((val: string) => this.manualRemark = val)

            if (this.manualError.length > 0) {
              Text(this.manualError)
                .fontSize(11.5)
                .fontColor(overduePrimary(this.dark()))
                .width('100%')
            }

            Button('保存考试', { type: ButtonType.Capsule })
              .width('100%')
              .height(40)
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .onClick(() => this.submitManualExam())
          }
          .width('88%')
          .constraintSize({ maxWidth: 420 })
          .padding(16)
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderRadius(20)
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        }
        .width('100%')
        .height('100%')
      }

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
