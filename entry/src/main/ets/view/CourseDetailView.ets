import { AppStore } from '../viewmodel/AppStore';
import { CourseSummary } from '../model/Course';
import { TodoColors } from './Theme';

@Component
export struct CourseDetailView {
  @ObjectLink store: AppStore;
  course: CourseSummary = new CourseSummary();
  showBack: boolean = false;

  build() {
    Column({ space: 20 }) {
      Row() {
        if (this.showBack) {
          Button('返回')
            .fontSize(12)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.store.selectCourse(null))
        }
        Blank()
      }
      .width('100%')
      Column({ space: 10 }) {
        Text('学习通课程')
          .fontSize(12)
          .fontColor(TodoColors.accent)
        Text(this.course.name)
          .fontSize(23)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
          .width('100%')
        Text(this.course.className)
          .fontSize(13)
          .fontColor(TodoColors.tertiary)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      Text(this.course.pendingCount > 0 ? `${this.course.pendingCount} 个未完成任务点` : '没有未完成任务点')
        .fontSize(16)
        .fontColor(this.course.pendingCount > 0 ? TodoColors.accent : TodoColors.tertiary)
        .width('100%')
      Text('任务点按课程汇总，避免几十个小节淹没作业列表。具体任务请在学习通课程页完成。')
        .fontSize(13)
        .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
        .lineHeight(22)
        .width('100%')
      Button('打开学习通课程')
        .width('100%')
        .fontColor(Color.White)
        .backgroundColor(TodoColors.accent)
        .borderRadius(6)
        .onClick(() => this.store.openLink(
          `https://mooc1-2.chaoxing.com/visit/stucoursemiddle?courseid=${this.course.courseId}&clazzid=${this.course.clazzId}&vc=1&cpi=${this.course.personId}`))
    }
    .width('100%')
    .height('100%')
    .padding(24)
    .backgroundColor(this.store.isDark() ? TodoColors.surfaceDark : TodoColors.surface)
  }
}
