import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { AppStore } from '../viewmodel/AppStore';
import {
  downloadSlideImageBytes,
  fetchCoursePptLessons,
  fetchLessonPresentations,
  fetchPptCourses,
  YktPptCourseItem,
  YktPptLessonItem,
  YktPresentation,
  YktSlideItem
} from '../service/YktPptService';
import { buildPdfBytes, buildPptxBytes } from '../service/SlideExportBuilder';
import {
  TodoColors,
  TodoRadius,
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
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

@Component
export struct YktPptView {
  @ObjectLink store: AppStore;
  @Prop bottomPadding: number = 82;
  onBack: () => void = () => {};
  onLoginYkt: () => void = () => {};

  private disposed: boolean = false;
  @State private courses: YktPptCourseItem[] = [];
  @State private selectedClassroomId: number = 0;
  @State private coursePickerOpen: boolean = false;
  @State private courseSearchKeyword: string = '';
  @State private courseScopeFilter: string = 'all';
  @State private lessons: YktPptLessonItem[] = [];
  @State private selectedLessonKeys: string[] = [];
  @State private batchMode: boolean = false;
  @State private kindFilter: string = 'all';
  @State private searchKeyword: string = '';
  @State private previewLesson: YktPptLessonItem | null = null;
  @State private presentations: YktPresentation[] = [];
  @State private activePresIndex: number = 0;
  @State private currentSlideIndex: number = 0;
  @State private loadingCourses: boolean = false;
  @State private loadingLessons: boolean = false;
  @State private loadingSlides: boolean = false;
  @State private exporting: boolean = false;
  @State private exportDoneCount: number = 0;
  @State private exportTotalCount: number = 0;
  @State private statusMessage: string = '';
  @State private errorMessage: string = '';

  aboutToAppear(): void {
    this.disposed = false;
    this.loadCourses();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private cardBorderColor(): string {
    return this.immersive() ? glassHighlightColor(this.dark(), true) : borderHairline(this.dark());
  }

  private cardShadowColor(): string {
    return this.dark() ? '#24000000' : '#0E000000';
  }

  private yktCookie(): string {
    return this.store.sessionForWeb('ykt');
  }

  private activeCourse(): YktPptCourseItem | null {
    return this.courses.find((c: YktPptCourseItem): boolean => c.classroomId === this.selectedClassroomId) ?? null;
  }

  private activeCourseCount(): number {
    return this.courses.filter((c: YktPptCourseItem): boolean => !c.isArchived).length;
  }

  private archivedCourseCount(): number {
    return this.courses.filter((c: YktPptCourseItem): boolean => c.isArchived).length;
  }

  private filteredPickerCourses(archivedOnly: boolean): YktPptCourseItem[] {
    const kw = this.courseSearchKeyword.trim().toLowerCase();
    return this.courses.filter((c: YktPptCourseItem): boolean => {
      if (c.isArchived !== archivedOnly) {
        return false;
      }
      if (kw.length > 0 && !c.name.toLowerCase().includes(kw) && !c.className.toLowerCase().includes(kw)) {
        return false;
      }
      return true;
    });
  }

  private totalFilteredPickerCount(): number {
    let count = 0;
    if (this.courseScopeFilter !== 'archived') {
      count += this.filteredPickerCourses(false).length;
    }
    if (this.courseScopeFilter !== 'active') {
      count += this.filteredPickerCourses(true).length;
    }
    return count;
  }

  private lessonKey(lesson: YktPptLessonItem): string {
    return `${lesson.isCoursewareCard ? 'card' : 'lesson'}:${lesson.lessonId}`;
  }

  private isLessonChecked(lesson: YktPptLessonItem): boolean {
    return this.selectedLessonKeys.includes(this.lessonKey(lesson));
  }

  private toggleLessonChecked(lesson: YktPptLessonItem): void {
    const key = this.lessonKey(lesson);
    if (this.selectedLessonKeys.includes(key)) {
      this.selectedLessonKeys = this.selectedLessonKeys.filter((k: string): boolean => k !== key);
    } else {
      this.selectedLessonKeys = this.selectedLessonKeys.concat([key]);
    }
  }

  private lessonCountByKind(isCard: boolean): number {
    return this.lessons.filter((l: YktPptLessonItem): boolean => l.isCoursewareCard === isCard).length;
  }

  private filteredLessons(): YktPptLessonItem[] {
    const kw = this.searchKeyword.trim().toLowerCase();
    return this.lessons.filter((l: YktPptLessonItem): boolean => {
      if (this.kindFilter === 'lesson' && l.isCoursewareCard) {
        return false;
      }
      if (this.kindFilter === 'card' && !l.isCoursewareCard) {
        return false;
      }
      if (kw.length > 0 && !l.title.toLowerCase().includes(kw) && !l.courseName.toLowerCase().includes(kw)) {
        return false;
      }
      return true;
    });
  }

  private allFilteredSelected(): boolean {
    const visible = this.filteredLessons();
    if (visible.length === 0) {
      return false;
    }
    return visible.every((l: YktPptLessonItem): boolean => this.isLessonChecked(l));
  }

  private toggleSelectAllFiltered(): void {
    const visible = this.filteredLessons();
    if (visible.length === 0) {
      return;
    }
    if (this.allFilteredSelected()) {
      const visibleKeys = new Set<string>(visible.map((l: YktPptLessonItem): string => this.lessonKey(l)));
      this.selectedLessonKeys = this.selectedLessonKeys.filter((k: string): boolean => !visibleKeys.has(k));
    } else {
      const next = this.selectedLessonKeys.slice();
      for (let i = 0; i < visible.length; i++) {
        const key = this.lessonKey(visible[i]);
        if (!next.includes(key)) {
          next.push(key);
        }
      }
      this.selectedLessonKeys = next;
    }
  }

  private activePresentation(): YktPresentation | null {
    if (this.presentations.length === 0) {
      return null;
    }
    const idx = Math.max(0, Math.min(this.activePresIndex, this.presentations.length - 1));
    return this.presentations[idx];
  }

  private activeSlide(): YktSlideItem | null {
    const pres = this.activePresentation();
    if (pres === null || pres.slides.length === 0) {
      return null;
    }
    const idx = Math.max(0, Math.min(this.currentSlideIndex, pres.slides.length - 1));
    return pres.slides[idx];
  }

  private headerSubtitle(): string {
    if (this.previewLesson !== null) {
      const dt = this.previewLesson.shortDateText() || this.previewLesson.dateText();
      return `${this.previewLesson.courseName} · ${dt}`;
    }
    const course = this.activeCourse();
    if (course !== null) {
      return course.name;
    }
    return this.courses.length > 0 ? `已加载 ${this.courses.length} 门课程` : '雨课堂历史课堂与课件';
  }

  private loadCourses(): void {
    const cookie = this.yktCookie();
    if (cookie.trim().length === 0) {
      this.courses = [];
      this.lessons = [];
      this.errorMessage = '';
      this.statusMessage = '';
      return;
    }
    this.loadingCourses = true;
    this.errorMessage = '';
    this.statusMessage = '正在加载雨课堂课程列表…';
    fetchPptCourses(
      cookie,
      this.store.settings.term,
      this.store.settings.universityId,
      this.store.settings.yktBaseUrl
    ).then((list: YktPptCourseItem[]) => {
      if (this.disposed) return;
      this.courses = list;
      this.statusMessage = list.length === 0 ? '未获取到课程' : '';
      if (list.length > 0) {
        const keep = list.find((c: YktPptCourseItem) => c.classroomId === this.selectedClassroomId) ?? list[0];
        this.selectCourse(keep);
      }
    }).catch((err: Error) => {
      if (!this.disposed) {
        this.errorMessage = `课程列表获取失败：${err.message}`;
        this.statusMessage = '';
      }
    }).finally(() => {
      if (!this.disposed) {
        this.loadingCourses = false;
      }
    });
  }

  private selectCourse(course: YktPptCourseItem): void {
    this.selectedClassroomId = course.classroomId;
    this.selectedLessonKeys = [];
    this.batchMode = false;
    this.kindFilter = 'all';
    this.searchKeyword = '';
    this.previewLesson = null;
    this.presentations = [];
    this.loadingLessons = true;
    this.errorMessage = '';
    this.statusMessage = `正在获取「${course.name}」课堂课件…`;
    fetchCoursePptLessons(this.yktCookie(), course, this.store.settings.yktBaseUrl).then((list: YktPptLessonItem[]) => {
      if (this.disposed) return;
      this.lessons = list;
      this.statusMessage = '';
    }).catch((err: Error) => {
      if (!this.disposed) {
        this.lessons = [];
        this.errorMessage = `课件列表读取失败：${err.message}`;
        this.statusMessage = '';
      }
    }).finally(() => {
      if (!this.disposed) {
        this.loadingLessons = false;
      }
    });
  }

  private openLessonPreview(lesson: YktPptLessonItem): void {
    this.previewLesson = lesson;
    this.presentations = [];
    this.activePresIndex = 0;
    this.currentSlideIndex = 0;
    this.loadingSlides = true;
    this.errorMessage = '';
    this.statusMessage = `正在解析「${lesson.title}」幻灯片…`;
    fetchLessonPresentations(this.yktCookie(), lesson, this.store.settings.yktBaseUrl).then((list: YktPresentation[]) => {
      if (this.disposed) return;
      this.presentations = list;
      this.activePresIndex = 0;
      this.currentSlideIndex = 0;
      this.statusMessage = '';
    }).catch((err: Error) => {
      if (!this.disposed) {
        this.errorMessage = `课件详情获取失败：${err.message}`;
        this.statusMessage = '';
      }
    }).finally(() => {
      if (!this.disposed) {
        this.loadingSlides = false;
      }
    });
  }

  private sanitizeFileName(raw: string): string {
    const clean = raw.replace(/[\\/:*?"<>|\r\n]+/g, '_').trim();
    return clean.length > 0 ? clean.substring(0, 60) : '雨课堂课件';
  }

  private async exportPresentationList(
    presentations: YktPresentation[],
    format: 'pdf' | 'pptx',
    baseTitle: string
  ): Promise<void> {
    if (this.exporting) return;
    const allSlides: YktSlideItem[] = [];
    for (let i = 0; i < presentations.length; i++) {
      for (let j = 0; j < presentations[i].slides.length; j++) {
        allSlides.push(presentations[i].slides[j]);
      }
    }
    if (allSlides.length === 0) {
      this.errorMessage = '没有可导出的幻灯片页面';
      return;
    }

    this.exporting = true;
    this.exportDoneCount = 0;
    this.exportTotalCount = allSlides.length;
    this.errorMessage = '';
    const cookie = this.yktCookie();
    const yktBase = this.store.settings.yktBaseUrl;
    const downloaded: Uint8Array[] = [];
    try {
      for (let i = 0; i < allSlides.length; i++) {
        if (this.disposed) return;
        this.exportDoneCount = i + 1;
        this.statusMessage = `正在下载第 ${i + 1} / ${allSlides.length} 页…`;
        const bytes = await downloadSlideImageBytes(allSlides[i].imageUrl, cookie, yktBase);
        if (bytes.length > 0) {
          downloaded.push(bytes);
        }
      }
      if (downloaded.length === 0) {
        throw new Error('未能下载到有效幻灯片图片');
      }
      this.statusMessage = `正在合成 ${format.toUpperCase()} 文件（共 ${downloaded.length} 页）…`;
      const outBytes = format === 'pdf'
        ? buildPdfBytes(downloaded)
        : buildPptxBytes(downloaded, baseTitle);

      const ext = format === 'pdf' ? 'pdf' : 'pptx';
      const fileName = `${this.sanitizeFileName(baseTitle)}.${ext}`;
      const context = getContext(this) as common.UIAbilityContext;
      const pickerInstance = new picker.DocumentViewPicker(context);
      const targets = await pickerInstance.save({
        newFileNames: [fileName],
        fileSuffixChoices: [format === 'pdf' ? 'PDF 文档|.pdf' : 'PowerPoint 演示文稿|.pptx']
      });
      if (targets.length === 0) {
        this.statusMessage = '已取消导出';
        return;
      }
      const file = await fileIo.open(targets[0], fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        const buf = outBytes.buffer.slice(outBytes.byteOffset, outBytes.byteOffset + outBytes.byteLength);
        await fileIo.write(file.fd, buf);
      } finally {
        try {
          await fileIo.close(file);
        } catch (_) {
        }
      }
      this.statusMessage = `已导出 ${fileName}（${downloaded.length} 页）`;
      this.store.showToast(`已导出 ${ext.toUpperCase()}`);
    } catch (err) {
      if (!this.disposed) {
        this.errorMessage = `导出失败：${err instanceof Error ? err.message : String(err)}`;
        this.statusMessage = '';
      }
    } finally {
      if (!this.disposed) {
        this.exporting = false;
        this.exportDoneCount = 0;
        this.exportTotalCount = 0;
      }
    }
  }

  private async exportBatchLessons(format: 'pdf' | 'pptx'): Promise<void> {
    if (this.exporting || this.selectedLessonKeys.length === 0) {
      return;
    }
    const chosen = this.lessons.filter((l: YktPptLessonItem) => this.isLessonChecked(l));
    if (chosen.length === 0) {
      return;
    }
    this.loadingSlides = true;
    this.errorMessage = '';
    const collected: YktPresentation[] = [];
    try {
      for (let i = 0; i < chosen.length; i++) {
        if (this.disposed) return;
        this.statusMessage = `正在拉取课件 (${i + 1}/${chosen.length})：${chosen[i].title}`;
        const list = await fetchLessonPresentations(this.yktCookie(), chosen[i], this.store.settings.yktBaseUrl);
        for (let j = 0; j < list.length; j++) {
          collected.push(list[j]);
        }
      }
    } catch (err) {
      if (!this.disposed) {
        this.errorMessage = `批量获取失败：${err instanceof Error ? err.message : String(err)}`;
      }
      this.loadingSlides = false;
      return;
    }
    this.loadingSlides = false;
    const title = chosen.length === 1
      ? `${chosen[0].courseName}-${chosen[0].title}`
      : `${chosen[0].courseName}-合集(${chosen.length}讲)`;
    await this.exportPresentationList(collected, format, title);
  }

  private isBusyLoading(): boolean {
    return this.loadingCourses || this.loadingLessons || this.loadingSlides;
  }

  build() {
    Column() {
      // 精致顶栏
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18)
            .fontColor([textPrimary(this.dark())])
        }
        .width(38)
        .height(38)
        .borderWidth(0.75)
        .borderColor(this.cardBorderColor())
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .systemMaterial(cardMaterial(this.dark(), this.immersive()))
        .shadow({ radius: 8, color: this.cardShadowColor(), offsetY: 2 })
        .accessibilityText('返回')
        .onClick(() => {
          if (this.previewLesson !== null) {
            this.previewLesson = null;
            this.presentations = [];
            this.errorMessage = '';
            this.statusMessage = '';
          } else {
            this.onBack();
          }
        })

        Column({ space: 2 }) {
          Text(this.previewLesson !== null ? this.previewLesson.title : '课堂课件')
            .fontSize(this.previewLesson !== null ? 16.5 : 20)
            .fontWeight(FontWeight.Bold)
            .fontColor(textPrimary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.headerSubtitle())
            .fontSize(11.5)
            .fontColor(textTertiary(this.dark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.previewLesson === null) {
          if (this.lessons.length > 0) {
            Button(this.batchMode ? '完成' : '多选', { type: ButtonType.Capsule })
              .height(36)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.batchMode ? Color.White : textPrimary(this.dark()))
              .borderWidth(this.batchMode ? 0 : 0.75)
              .borderColor(this.cardBorderColor())
              .backgroundColor(this.batchMode
                ? accentFill(this.dark())
                : cardBg(this.dark(), this.immersive()))
              .backgroundBlurStyle(
                this.batchMode ? BlurStyle.NONE : cardBlur(this.immersive()),
                glassBlurOptions(this.dark())
              )
              .shadow({ radius: 8, color: this.cardShadowColor(), offsetY: 2 })
              .padding({ left: 14, right: 14 })
              .onClick(() => {
                this.batchMode = !this.batchMode;
                if (!this.batchMode) {
                  this.selectedLessonKeys = [];
                }
              })
          }

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(17)
              .fontColor([textPrimary(this.dark())])
          }
          .width(38)
          .height(38)
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .systemMaterial(cardMaterial(this.dark(), this.immersive()))
          .shadow({ radius: 8, color: this.cardShadowColor(), offsetY: 2 })
          .enabled(!this.loadingCourses && !this.loadingLessons)
          .accessibilityText('刷新课程与课件')
          .onClick(() => this.loadCourses())
        } else if ((this.activePresentation()?.slides.length ?? 0) > 0) {
          Text(`${this.currentSlideIndex + 1} / ${this.activePresentation()?.slides.length ?? 1}`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .borderWidth(0.75)
            .borderColor(this.cardBorderColor())
            .borderRadius(999)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      if (this.errorMessage.length > 0) {
        Row({ space: 8 }) {
          Text(this.errorMessage)
            .fontSize(12.5)
            .fontColor(overduePrimary(this.dark()))
            .layoutWeight(1)
            .lineHeight(18)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .margin({ left: 16, right: 16, bottom: 8 })
        .backgroundColor(this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
        .borderRadius(TodoRadius.lg)
      }

      if (this.exporting) {
        Column({ space: 6 }) {
          Row({ space: 8 }) {
            LoadingProgress()
              .width(15)
              .height(15)
              .color(accentPrimary(this.dark()))
            Text(this.statusMessage.length > 0 ? this.statusMessage : '正在导出课件…')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
              .layoutWeight(1)
          }
          .width('100%')

          Progress({
            value: this.exportDoneCount,
            total: Math.max(1, this.exportTotalCount),
            type: ProgressType.Linear
          })
            .width('100%')
            .color(accentFill(this.dark()))
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .margin({ left: 16, right: 16, bottom: 8 })
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(0.75)
        .borderColor(this.cardBorderColor())
        .borderRadius(TodoRadius.lg)
        .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
      } else if (this.statusMessage.length > 0 && !this.isBusyLoading()) {
        Text(this.statusMessage)
          .fontSize(12)
          .fontColor(textSecondary(this.dark()))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 6 })
      }

      if (this.previewLesson !== null) {
        this.previewSection()
      } else {
        this.listSection()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomPadding })
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.coursePickerOpen, this.coursePickerSheetBuilder(), {
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      backgroundColor: this.dark() ? '#F0101522' : '#F4F2F4F8',
      blurStyle: this.immersive() ? BlurStyle.Thick : BlurStyle.NONE,
      onDisappear: () => {
        this.coursePickerOpen = false;
      }
    })
  }

  @Builder
  courseScopePill(key: string, label: string) {
    Button(label, { type: ButtonType.Capsule })
      .height(30)
      .fontSize(12)
      .fontWeight(this.courseScopeFilter === key ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.courseScopeFilter === key ? accentPrimary(this.dark()) : textSecondary(this.dark()))
      .backgroundColor(this.courseScopeFilter === key
        ? softAccentGlassBg(this.dark(), this.immersive())
        : (this.dark() ? '#20293D' : '#E9EDF4'))
      .borderWidth(this.courseScopeFilter === key ? 0.75 : 0)
      .borderColor(accentPrimary(this.dark()))
      .padding({ left: 12, right: 12 })
      .onClick(() => {
        this.courseScopeFilter = key;
      })
  }

  @Builder
  coursePickerRow(course: YktPptCourseItem, showDivider: boolean) {
    Column() {
      Row({ space: 12 }) {
        Column({ space: 4 }) {
          Text(course.name)
            .fontSize(15)
            .fontWeight(this.selectedClassroomId === course.classroomId ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.selectedClassroomId === course.classroomId
              ? accentPrimary(this.dark())
              : textPrimary(this.dark()))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(20)

          if (course.className.length > 0) {
            Text(course.className)
              .fontSize(11.5)
              .fontColor(textTertiary(this.dark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Text(course.isArchived ? '已归档课程' : '当前学期')
            .fontSize(11)
            .fontColor(course.isArchived ? textTertiary(this.dark()) : accentPrimary(this.dark()))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.selectedClassroomId === course.classroomId) {
          Stack({ alignContent: Alignment.Center }) {
            Circle()
              .width(24)
              .height(24)
              .fill(accentFill(this.dark()))
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor([Color.White])
          }
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(this.selectedClassroomId === course.classroomId
        ? softAccentGlassBg(this.dark(), this.immersive())
        : Color.Transparent)
      .onClick(() => {
        this.coursePickerOpen = false;
        this.courseSearchKeyword = '';
        if (this.selectedClassroomId !== course.classroomId) {
          this.selectCourse(course);
        }
      })

      if (showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(borderHairline(this.dark()))
          .opacity(0.6)
          .margin({ left: 14, right: 14 })
      }
    }
    .width('100%')
  }

  @Builder
  coursePickerSheetBuilder() {
    Column({ space: 12 }) {
      // 顶栏
      Row({ space: 8 }) {
        Text('选择课程')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(textPrimary(this.dark()))
        Text(`共 ${this.courses.length} 门`)
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
          .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
          .borderRadius(999)
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
        Blank()
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([textPrimary(this.dark())])
        }
        .width(34)
        .height(34)
        .borderWidth(0.5)
        .borderColor(borderHairline(this.dark()))
        .backgroundColor(this.dark() ? '#26FFFFFF' : '#E9EDF4')
        .accessibilityText('关闭')
        .onClick(() => {
          this.coursePickerOpen = false;
        })
      }
      .width('100%')

      // 搜索框
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(15)
          .fontColor([textTertiary(this.dark())])
        TextInput({ placeholder: '搜索课程名称…', text: this.courseSearchKeyword })
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor(textPrimary(this.dark()))
          .placeholderColor(textTertiary(this.dark()))
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0 })
          .onChange((val: string) => {
            this.courseSearchKeyword = val;
          })
        if (this.courseSearchKeyword.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(12)
              .fontColor([textPrimary(this.dark())])
          }
          .width(24)
          .height(24)
          .backgroundColor(this.dark() ? '#26FFFFFF' : '#DCE2EC')
          .onClick(() => {
            this.courseSearchKeyword = '';
          })
        }
      }
      .width('100%')
      .height(42)
      .padding({ left: 12, right: 10 })
      .backgroundColor(this.dark() ? '#20293D' : '#FFFFFF')
      .borderRadius(TodoRadius.lg)
      .borderWidth(0.5)
      .borderColor(borderHairline(this.dark()))

      // 当前/归档范围切换
      if (this.activeCourseCount() > 0 && this.archivedCourseCount() > 0) {
        Row({ space: 8 }) {
          this.courseScopePill('all', '全部')
          this.courseScopePill('active', `当前学期 (${this.activeCourseCount()})`)
          this.courseScopePill('archived', `已归档 (${this.archivedCourseCount()})`)
        }
        .width('100%')
      }

      Scroll() {
        Column({ space: 14 }) {
          if (this.totalFilteredPickerCount() === 0) {
            Column({ space: 12 }) {
              Text('未找到匹配的课程')
                .fontSize(14)
                .fontColor(textSecondary(this.dark()))
              if (this.courseSearchKeyword.trim().length > 0 || this.courseScopeFilter !== 'all') {
                Button('清空搜索', { type: ButtonType.Capsule })
                  .height(34)
                  .fontSize(12.5)
                  .fontColor(accentPrimary(this.dark()))
                  .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                  .padding({ left: 16, right: 16 })
                  .onClick(() => {
                    this.courseSearchKeyword = '';
                    this.courseScopeFilter = 'all';
                  })
              }
            }
            .width('100%')
            .padding(28)
            .backgroundColor(this.dark() ? '#E6171E2E' : '#FFFFFF')
            .borderRadius(TodoRadius.xl)
            .borderWidth(0.5)
            .borderColor(borderHairline(this.dark()))
          } else {
            if (this.courseScopeFilter !== 'archived' && this.filteredPickerCourses(false).length > 0) {
              Column({ space: 8 }) {
                Text(`当前学期（${this.filteredPickerCourses(false).length}）`)
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textSecondary(this.dark()))
                  .width('100%')
                Column() {
                  ForEach(this.filteredPickerCourses(false), (course: YktPptCourseItem, idx: number) => {
                    this.coursePickerRow(course, idx < this.filteredPickerCourses(false).length - 1)
                  }, (course: YktPptCourseItem) =>
                    `active-${course.classroomId}-${this.selectedClassroomId}-${this.dark() ? 1 : 0}`)
                }
                .width('100%')
                .backgroundColor(this.dark() ? '#E6171E2E' : '#FFFFFF')
                .borderRadius(TodoRadius.xl)
                .borderWidth(0.5)
                .borderColor(borderHairline(this.dark()))
                .clip(true)
              }
              .width('100%')
            }

            if (this.courseScopeFilter !== 'active' && this.filteredPickerCourses(true).length > 0) {
              Column({ space: 8 }) {
                Text(`已归档课程（${this.filteredPickerCourses(true).length}）`)
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textSecondary(this.dark()))
                  .width('100%')
                Column() {
                  ForEach(this.filteredPickerCourses(true), (course: YktPptCourseItem, idx: number) => {
                    this.coursePickerRow(course, idx < this.filteredPickerCourses(true).length - 1)
                  }, (course: YktPptCourseItem) =>
                    `archived-${course.classroomId}-${this.selectedClassroomId}-${this.dark() ? 1 : 0}`)
                }
                .width('100%')
                .backgroundColor(this.dark() ? '#E6171E2E' : '#FFFFFF')
                .borderRadius(TodoRadius.xl)
                .borderWidth(0.5)
                .borderColor(borderHairline(this.dark()))
                .clip(true)
              }
              .width('100%')
            }
          }
        }
        .width('100%')
        .padding({ bottom: 16 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 18, right: 18, top: 8, bottom: 18 })
    .backgroundColor(Color.Transparent)
  }

  @Builder
  filterPill(key: string, label: string) {
    Button(label, { type: ButtonType.Capsule })
      .height(30)
      .fontSize(12)
      .fontWeight(this.kindFilter === key ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.kindFilter === key ? accentPrimary(this.dark()) : textSecondary(this.dark()))
      .backgroundColor(this.kindFilter === key
        ? softAccentGlassBg(this.dark(), this.immersive())
        : subSurfaceBg(this.dark(), this.immersive()))
      .borderWidth(this.kindFilter === key ? 0.75 : 0)
      .borderColor(accentPrimary(this.dark()))
      .padding({ left: 12, right: 12 })
      .onClick(() => {
        this.kindFilter = key;
      })
  }

  @Builder
  listSection() {
    Column({ space: 10 }) {
      if (this.yktCookie().trim().length === 0) {
        Column() {
          Column({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              Circle()
                .width(64)
                .height(64)
                .fill(softAccentGlassBg(this.dark(), this.immersive()))
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(28)
                .fontColor([accentPrimary(this.dark())])
            }

            Text('连接雨课堂后获取课件')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.dark()))

            Text('登录后可浏览各门课程的历史课堂回放幻灯片与独立课件，支持高清翻页预览和一键导出 PDF / PPTX。')
              .fontSize(13)
              .fontColor(textSecondary(this.dark()))
              .textAlign(TextAlign.Center)
              .lineHeight(20)

            Button('登录雨课堂', { type: ButtonType.Capsule })
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(accentFill(this.dark()))
              .shadow({
                radius: 10,
                color: this.dark() ? '#401B5AE0' : '#33084AD4',
                offsetY: 3
              })
              .padding({ left: 26, right: 26 })
              .onClick(() => this.onLoginYkt())
          }
          .width('100%')
          .padding(24)
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .borderRadius(TodoRadius.xl)
          .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
          .systemMaterial(cardMaterial(this.dark(), this.immersive()))
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16 })
        .justifyContent(FlexAlign.Center)
      } else {
        if (this.courses.length > 0) {
          // 一体化「当前课程下拉切换 + 筛选概览卡」
          Column({ space: 10 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.book_pages'))
                  .fontSize(19)
                  .fontColor([accentPrimary(this.dark())])
              }
              .width(40)
              .height(40)
              .borderRadius(12)
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))

              Column({ space: 3 }) {
                Row({ space: 6 }) {
                  Text(this.activeCourse()?.name ?? '选择课程')
                    .fontSize(15.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(textPrimary(this.dark()))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '82%' })
                  if (this.activeCourse()?.isArchived === true) {
                    Text('归档')
                      .fontSize(10)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(textTertiary(this.dark()))
                      .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                      .borderRadius(6)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Text(this.loadingLessons
                  ? ((this.activeCourse()?.className.length ?? 0) > 0
                    ? `${this.activeCourse()?.className} · 正在读取课件列表…`
                    : '正在读取课件列表…')
                  : ((this.activeCourse()?.className.length ?? 0) > 0
                    ? `${this.activeCourse()?.className} · 共 ${this.lessons.length} 份`
                    : `共 ${this.lessons.length} 份 · ${this.lessonCountByKind(false)} 堂课堂 · ${this.lessonCountByKind(true)} 份课件`))
                  .fontSize(11.5)
                  .fontColor(textTertiary(this.dark()))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Row({ space: 4 }) {
                Text(this.courses.length > 1 ? `切换 (${this.courses.length})` : '切换')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
                SymbolGlyph($r('sys.symbol.chevron_down'))
                  .fontSize(12)
                  .fontColor([accentPrimary(this.dark())])
              }
              .padding({ left: 10, right: 9, top: 6, bottom: 6 })
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
              .borderWidth(0.75)
              .borderColor(accentPrimary(this.dark()))
              .borderRadius(999)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.courseSearchKeyword = '';
              this.coursePickerOpen = true;
            })

            if (!this.loadingLessons && this.lessons.length > 0) {
              Divider()
                .strokeWidth(0.5)
                .color(borderHairline(this.dark()))
                .opacity(0.6)

              Row({ space: 8 }) {
                Row({ space: 6 }) {
                  this.filterPill('all', `全部 ${this.lessons.length}`)
                  this.filterPill('lesson', `历史课堂 ${this.lessonCountByKind(false)}`)
                  this.filterPill('card', `独立课件 ${this.lessonCountByKind(true)}`)
                }
                .layoutWeight(1)

                if (this.batchMode) {
                  Button(this.allFilteredSelected() ? '取消全选' : '全选', { type: ButtonType.Capsule })
                    .height(28)
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(accentPrimary(this.dark()))
                    .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                    .padding({ left: 10, right: 10 })
                    .onClick(() => this.toggleSelectAllFiltered())
                }
              }
              .width('100%')

              if (this.lessons.length >= 4) {
                Row({ space: 8 }) {
                  SymbolGlyph($r('sys.symbol.magnifyingglass'))
                    .fontSize(14)
                    .fontColor([textTertiary(this.dark())])
                  TextInput({ placeholder: '搜索课件或课堂标题…', text: this.searchKeyword })
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(13)
                    .fontColor(textPrimary(this.dark()))
                    .placeholderColor(textTertiary(this.dark()))
                    .backgroundColor(Color.Transparent)
                    .padding({ left: 0, right: 0 })
                    .onChange((val: string) => {
                      this.searchKeyword = val;
                    })
                  if (this.searchKeyword.length > 0) {
                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.xmark'))
                        .fontSize(12)
                        .fontColor([textSecondary(this.dark())])
                    }
                    .width(24)
                    .height(24)
                    .backgroundColor(controlBg(this.dark(), this.immersive()))
                    .onClick(() => {
                      this.searchKeyword = '';
                    })
                  }
                }
                .width('100%')
                .height(38)
                .padding({ left: 12, right: 10 })
                .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                .borderRadius(TodoRadius.md)
              }
            }
          }
          .width('100%')
          .padding(14)
          .margin({ left: 16, right: 16 })
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .borderRadius(TodoRadius.xl)
          .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
          .systemMaterial(cardMaterial(this.dark(), this.immersive()))
        }

        if (this.loadingCourses || this.loadingLessons) {
          Column() {
            Column({ space: 12 }) {
              LoadingProgress()
                .width(32)
                .height(32)
                .color(accentPrimary(this.dark()))
              Text(this.statusMessage.length > 0 ? this.statusMessage : '正在加载课件列表…')
                .fontSize(13)
                .fontColor(textSecondary(this.dark()))
            }
            .padding({ left: 28, right: 28, top: 24, bottom: 24 })
            .backgroundColor(cardBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(0.75)
            .borderColor(this.cardBorderColor())
            .borderRadius(TodoRadius.xl)
            .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {

          Scroll() {
            Column({ space: 10 }) {
              if (this.filteredLessons().length === 0) {
                Column({ space: 10 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    Circle()
                      .width(52)
                      .height(52)
                      .fill(softAccentGlassBg(this.dark(), this.immersive()))
                    SymbolGlyph($r('sys.symbol.doc_text'))
                      .fontSize(22)
                      .fontColor([accentPrimary(this.dark())])
                  }
                  Text(this.lessons.length === 0 ? '暂无课堂或课件记录' : '没有匹配的课堂或课件')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(textPrimary(this.dark()))
                  Text(this.lessons.length === 0
                    ? '仅展示雨课堂日志中的历史课堂与独立课件卡片'
                    : '可以切换分类标签或清空搜索词查看全部')
                    .fontSize(12)
                    .fontColor(textTertiary(this.dark()))
                    .textAlign(TextAlign.Center)
                }
                .width('100%')
                .padding(28)
                .backgroundColor(cardBg(this.dark(), this.immersive()))
                .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
                .borderWidth(0.75)
                .borderColor(this.cardBorderColor())
                .borderRadius(TodoRadius.xl)
                .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
              } else {
                ForEach(this.filteredLessons(), (lesson: YktPptLessonItem) => {
                  Row({ space: 12 }) {
                    if (this.batchMode) {
                      Stack({ alignContent: Alignment.Center }) {
                        Circle()
                          .width(24)
                          .height(24)
                          .fill(this.isLessonChecked(lesson) ? accentFill(this.dark()) : Color.Transparent)
                          .stroke(this.isLessonChecked(lesson) ? accentFill(this.dark()) : textTertiary(this.dark()))
                          .strokeWidth(1.6)
                        if (this.isLessonChecked(lesson)) {
                          SymbolGlyph($r('sys.symbol.checkmark'))
                            .fontSize(12)
                            .fontWeight(FontWeight.Bold)
                            .fontColor([Color.White])
                        }
                      }
                      .width(28)
                      .height(28)
                    } else {
                      Stack({ alignContent: Alignment.Center }) {
                        SymbolGlyph(lesson.isCoursewareCard
                          ? $r('sys.symbol.book_pages')
                          : $r('sys.symbol.doc_text'))
                          .fontSize(18)
                          .fontColor([lesson.isCoursewareCard
                            ? (this.dark() ? TodoColors.waterDark : TodoColors.water)
                            : accentPrimary(this.dark())])
                      }
                      .width(42)
                      .height(42)
                      .borderRadius(12)
                      .backgroundColor(lesson.isCoursewareCard
                        ? (this.dark() ? '#2652E3C7' : '#16085E4C')
                        : softAccentGlassBg(this.dark(), this.immersive()))
                    }

                    Column({ space: 5 }) {
                      Text(lesson.title)
                        .fontSize(14.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(textPrimary(this.dark()))
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .lineHeight(20)

                      Row({ space: 6 }) {
                        Text(lesson.kindLabel())
                          .fontSize(10.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(lesson.isCoursewareCard
                            ? (this.dark() ? TodoColors.waterDark : TodoColors.water)
                            : accentPrimary(this.dark()))
                          .backgroundColor(lesson.isCoursewareCard
                            ? (this.dark() ? '#2652E3C7' : '#16085E4C')
                            : softAccentGlassBg(this.dark(), this.immersive()))
                          .borderRadius(999)
                          .padding({ left: 7, right: 7, top: 2, bottom: 2 })

                        SymbolGlyph($r('sys.symbol.clock'))
                          .fontSize(11)
                          .fontColor([textTertiary(this.dark())])

                        Text(lesson.dateText())
                          .fontSize(11.5)
                          .fontColor(textTertiary(this.dark()))
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (!this.batchMode) {
                      Stack({ alignContent: Alignment.Center }) {
                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(13)
                          .fontColor([textTertiary(this.dark())])
                      }
                      .width(26)
                      .height(26)
                      .borderRadius(13)
                      .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
                    }
                  }
                  .width('100%')
                  .padding(14)
                  .backgroundColor(cardBg(this.dark(), this.immersive()))
                  .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
                  .borderRadius(TodoRadius.xl)
                  .borderWidth(this.batchMode && this.isLessonChecked(lesson) ? 1.2 : 0.75)
                  .borderColor(this.batchMode && this.isLessonChecked(lesson)
                    ? accentPrimary(this.dark())
                    : this.cardBorderColor())
                  .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
                  .systemMaterial(cardMaterial(this.dark(), this.immersive()))
                  .onClick(() => {
                    if (this.batchMode) {
                      this.toggleLessonChecked(lesson);
                    } else {
                      this.openLessonPreview(lesson);
                    }
                  })
                }, (lesson: YktPptLessonItem) =>
                  `${this.lessonKey(lesson)}-${this.batchMode ? 1 : 0}-${this.isLessonChecked(lesson) ? 1 : 0}-${this.dark() ? 1 : 0}`)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 2, bottom: 20 })
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
        }

        if (this.selectedLessonKeys.length > 0) {
          Row({ space: 8 }) {
            Text(`已选 ${this.selectedLessonKeys.length} 份`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
              .layoutWeight(1)

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                  .fontSize(13)
                  .fontColor([Color.White])
                Text('合并 PDF')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .padding({ left: 12, right: 12 })
            }
            .height(38)
            .backgroundColor(accentFill(this.dark()))
            .shadow({
              radius: 8,
              color: this.dark() ? '#401B5AE0' : '#33084AD4',
              offsetY: 2
            })
            .enabled(!this.exporting && !this.loadingSlides)
            .onClick(() => { this.exportBatchLessons('pdf'); })

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                  .fontSize(13)
                  .fontColor([accentPrimary(this.dark())])
                Text('合并 PPTX')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
              }
              .padding({ left: 12, right: 12 })
            }
            .height(38)
            .borderWidth(0.75)
            .borderColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .enabled(!this.exporting && !this.loadingSlides)
            .onClick(() => { this.exportBatchLessons('pptx'); })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .margin({ left: 12, right: 12, bottom: 10 })
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderRadius(TodoRadius.xl)
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .shadow({ radius: 12, color: this.cardShadowColor(), offsetY: 3 })
          .systemMaterial(cardMaterial(this.dark(), this.immersive()))
        }
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  previewSection() {
    Column({ space: 10 }) {
      if (this.presentations.length > 1) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.presentations, (pres: YktPresentation, index: number) => {
              Button(
                `${pres.title.length > 0 ? pres.title : `课件 ${index + 1}`} · ${pres.slides.length}页`,
                { type: ButtonType.Capsule }
              )
                .height(32)
                .fontSize(12)
                .fontWeight(this.activePresIndex === index ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.activePresIndex === index ? Color.White : textSecondary(this.dark()))
                .borderWidth(this.activePresIndex === index ? 0 : 0.75)
                .borderColor(this.cardBorderColor())
                .backgroundColor(this.activePresIndex === index
                  ? accentFill(this.dark())
                  : cardBg(this.dark(), this.immersive()))
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.activePresIndex = index;
                  this.currentSlideIndex = 0;
                })
            }, (pres: YktPresentation, index: number) =>
              `${pres.presentationId}-${index}-${this.activePresIndex}-${this.dark() ? 1 : 0}`)
          }
          .padding({ left: 16, right: 16 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      if (this.activePresentation() !== null && (this.activePresentation()?.sourceNote.length ?? 0) > 0) {
        Row({ space: 8 }) {
          Text(this.activePresentation()?.sourceNote ?? '')
            .fontSize(12)
            .fontColor(this.activePresentation()?.isPartialFallback
              ? overduePrimary(this.dark())
              : textSecondary(this.dark()))
            .layoutWeight(1)
            .lineHeight(17)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .margin({ left: 16, right: 16 })
        .backgroundColor(this.activePresentation()?.isPartialFallback
          ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
          : cardBg(this.dark(), this.immersive()))
        .borderRadius(TodoRadius.lg)
        .borderWidth(0.75)
        .borderColor(this.activePresentation()?.isPartialFallback
          ? (this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft)
          : this.cardBorderColor())
      }

      if (this.loadingSlides) {
        Column() {
          Column({ space: 12 }) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color(accentPrimary(this.dark()))
            Text(this.statusMessage.length > 0 ? this.statusMessage : '正在获取幻灯片…')
              .fontSize(13)
              .fontColor(textSecondary(this.dark()))
          }
          .padding({ left: 28, right: 28, top: 24, bottom: 24 })
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .borderRadius(TodoRadius.xl)
          .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.activeSlide() !== null) {
        // 高清幻灯片展台（支持左右滑动翻页）
        Stack({ alignContent: Alignment.TopEnd }) {
          Image(this.activeSlide()?.imageUrl ?? '')
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .borderRadius(12)

          if (this.activeSlide()?.hasProblem === true) {
            Text('含习题')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(accentPrimary(this.dark()))
              .backgroundColor(cardBg(this.dark(), true))
              .backgroundBlurStyle(BlurStyle.Thin, glassBlurOptions(this.dark()))
              .borderWidth(0.75)
              .borderColor(this.cardBorderColor())
              .borderRadius(999)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .margin({ top: 6, right: 6 })
          }
        }
        .layoutWeight(1)
        .width('100%')
        .padding(8)
        .margin({ left: 14, right: 14 })
        .backgroundColor(this.dark() ? '#CC0B0F1A' : '#E8EEF5F9')
        .borderRadius(TodoRadius.xl)
        .borderWidth(0.75)
        .borderColor(this.cardBorderColor())
        .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 25 })
            .onActionEnd((event: GestureEvent) => {
              const total = this.activePresentation()?.slides.length ?? 0;
              if (event.offsetX < -30 && this.currentSlideIndex < total - 1) {
                this.currentSlideIndex++;
              } else if (event.offsetX > 30 && this.currentSlideIndex > 0) {
                this.currentSlideIndex--;
              }
            })
        )

        // 缩略图胶片条
        if ((this.activePresentation()?.slides.length ?? 0) > 1) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.activePresentation()?.slides ?? [], (slide: YktSlideItem, idx: number) => {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  Image(slide.thumbnailUrl.length > 0 ? slide.thumbnailUrl : slide.imageUrl)
                    .width('100%')
                    .height('100%')
                    .objectFit(ImageFit.Cover)
                    .borderRadius(8)

                  Text(`${idx + 1}`)
                    .fontSize(9.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .backgroundColor('#99000000')
                    .borderRadius(6)
                    .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                    .margin({ right: 3, bottom: 3 })
                }
                .width(72)
                .height(46)
                .borderRadius(10)
                .borderWidth(this.currentSlideIndex === idx ? 2 : 0.75)
                .borderColor(this.currentSlideIndex === idx ? accentFill(this.dark()) : this.cardBorderColor())
                .clip(true)
                .onClick(() => {
                  this.currentSlideIndex = idx;
                })
              }, (slide: YktSlideItem, idx: number) =>
                `${idx}-${slide.pageNumber}-${this.currentSlideIndex === idx ? 1 : 0}`)
            }
            .padding({ left: 16, right: 16 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(50)
        }

        // 底部翻页与导出操作台
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.chevron_left'))
                  .fontSize(13)
                  .fontColor([this.currentSlideIndex > 0 ? textPrimary(this.dark()) : textTertiary(this.dark())])
                Text('上一页')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.currentSlideIndex > 0 ? textPrimary(this.dark()) : textTertiary(this.dark()))
              }
              .padding({ left: 10, right: 12 })
            }
            .height(36)
            .borderWidth(0.75)
            .borderColor(this.cardBorderColor())
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
            .enabled(this.currentSlideIndex > 0)
            .onClick(() => {
              if (this.currentSlideIndex > 0) {
                this.currentSlideIndex--;
              }
            })

            Text(`第 ${this.currentSlideIndex + 1} 页 / 共 ${this.activePresentation()?.slides.length ?? 1} 页`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(textPrimary(this.dark()))
              .layoutWeight(1)
              .textAlign(TextAlign.Center)

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                Text('下一页')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.currentSlideIndex < (this.activePresentation()?.slides.length ?? 1) - 1
                    ? textPrimary(this.dark())
                    : textTertiary(this.dark()))
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(13)
                  .fontColor([this.currentSlideIndex < (this.activePresentation()?.slides.length ?? 1) - 1
                    ? textPrimary(this.dark())
                    : textTertiary(this.dark())])
              }
              .padding({ left: 12, right: 10 })
            }
            .height(36)
            .borderWidth(0.75)
            .borderColor(this.cardBorderColor())
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
            .enabled(this.currentSlideIndex < (this.activePresentation()?.slides.length ?? 1) - 1)
            .onClick(() => {
              const total = this.activePresentation()?.slides.length ?? 0;
              if (this.currentSlideIndex < total - 1) {
                this.currentSlideIndex++;
              }
            })
          }
          .width('100%')

          Row({ space: 10 }) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                  .fontSize(14)
                  .fontColor([Color.White])
                Text('导出 PDF')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
            }
            .layoutWeight(1)
            .height(42)
            .backgroundColor(accentFill(this.dark()))
            .shadow({
              radius: 10,
              color: this.dark() ? '#401B5AE0' : '#33084AD4',
              offsetY: 3
            })
            .enabled(!this.exporting)
            .onClick(() => {
              const pres = this.activePresentation();
              if (pres !== null) {
                this.exportPresentationList([pres], 'pdf', pres.title);
              }
            })

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                  .fontSize(14)
                  .fontColor([accentPrimary(this.dark())])
                Text('导出 PPTX')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(accentPrimary(this.dark()))
              }
            }
            .layoutWeight(1)
            .height(42)
            .borderWidth(0.75)
            .borderColor(accentPrimary(this.dark()))
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .enabled(!this.exporting)
            .onClick(() => {
              const pres = this.activePresentation();
              if (pres !== null) {
                this.exportPresentationList([pres], 'pptx', pres.title);
              }
            })
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .margin({ left: 12, right: 12, bottom: 10 })
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderRadius(TodoRadius.xl)
        .borderWidth(0.75)
        .borderColor(this.cardBorderColor())
        .shadow({ radius: 12, color: this.cardShadowColor(), offsetY: 3 })
        .systemMaterial(cardMaterial(this.dark(), this.immersive()))
      } else {
        Column() {
          Column({ space: 10 }) {
            Stack({ alignContent: Alignment.Center }) {
              Circle()
                .width(52)
                .height(52)
                .fill(softAccentGlassBg(this.dark(), this.immersive()))
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(22)
                .fontColor([accentPrimary(this.dark())])
            }
            Text('暂无可预览页面')
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
            Text('该堂课暂未产生可导出的幻灯片页图')
              .fontSize(12)
              .fontColor(textTertiary(this.dark()))
          }
          .padding(28)
          .backgroundColor(cardBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(0.75)
          .borderColor(this.cardBorderColor())
          .borderRadius(TodoRadius.xl)
          .shadow({ radius: 10, color: this.cardShadowColor(), offsetY: 2 })
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16 })
        .justifyContent(FlexAlign.Center)
      }
    }
    .layoutWeight(1)
    .width('100%')
  }
}
