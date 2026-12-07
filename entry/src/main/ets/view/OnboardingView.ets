import { uiMaterial } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { academicYearOptions, termDateText } from '../service/AcademicPicker';
import {
  TodoColors,
  accentPrimary,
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
  sheetBg,
  sheetBlur,
  sheetMaterial,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

@Component
export struct OnboardingView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  onLogin: (source: string) => void = () => {};

  @State private step: number = 0;
  @State private year: number = 2026;
  @State private semester: number = 1;
  @State private termDate: string = '';
  @State private jwUrl: string = '';
  @State private message: string = '';
  @State private saving: boolean = false;

  aboutToAppear(): void {
    const term = this.store.settings.term;
    const year = Math.floor(term / 100);
    const semester = term % 100;
    this.year = year >= 2000 && year <= 2100 ? year : new Date().getFullYear();
    this.semester = semester >= 1 && semester <= 3 ? semester : 1;
    this.termDate = this.store.settings.termStartDate;
    this.jwUrl = this.store.settings.jwUrl;
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private cardBackground(): string {
    return cardBg(this.dark(), this.immersive());
  }

  private cardMat(): uiMaterial.Material | undefined {
    return cardMaterial(this.dark(), this.immersive());
  }

  private inputBackground(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private pickDate(): void {
    const selected = new Date();
    DatePickerDialog.show({
      selected: selected,
      onAccept: (value: DatePickerResult) => {
        const year = value.year ?? selected.getFullYear();
        const month = value.month ?? selected.getMonth();
        const day = value.day ?? selected.getDate();
        const text = termDateText(year, month, day);
        if (!text || new Date(year, month, day).getDay() !== 1) {
          this.message = '请选择学期第一周的星期一';
          return;
        }
        this.termDate = text;
        this.message = '';
      }
    });
  }

  private async next(): Promise<void> {
    if (this.saving) return;
    if (this.step === 1) {
      const url = this.jwUrl.trim();
      if (url && !url.startsWith('https://')) {
        this.message = '教务地址请使用 https:// 开头';
        return;
      }
      this.saving = true;
      const previousTerm = this.store.settings.term;
      const previousDate = this.store.settings.termStartDate;
      const previousUrl = this.store.settings.jwUrl;
      try {
        this.store.settings.term = this.year * 100 + this.semester;
        this.store.settings.termStartDate = this.termDate;
        this.store.settings.jwUrl = url;
        const result = await this.store.updateSettings();
        if (result.length > 0) {
          this.store.settings.term = previousTerm;
          this.store.settings.termStartDate = previousDate;
          this.store.settings.jwUrl = previousUrl;
          this.message = result;
          return;
        }
      } catch (error) {
        this.store.settings.term = previousTerm;
        this.store.settings.termStartDate = previousDate;
        this.store.settings.jwUrl = previousUrl;
        this.message = `保存失败：${(error as Error).message}`;
        return;
      } finally {
        this.saving = false;
      }
    }
    this.message = '';
    if (this.step < 3) {
      this.step++;
    } else {
      this.onClose();
    }
  }

  @Builder
  loginPlatformButton(source: string, label: string, connectedLabel: string) {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 8 }) {
        Text(this.store.hasSession(source) ? connectedLabel : label)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.hasSession(source)
            ? successPrimary(this.dark())
            : textPrimary(this.dark()))
        Blank()
        if (this.store.hasSession(source)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(18)
            .fontColor([successPrimary(this.dark())])
        } else {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(15)
            .fontColor([textTertiary(this.dark())])
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height(42)
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .backgroundColor(this.store.hasSession(source)
      ? (this.dark() ? TodoColors.successSoftDark : TodoColors.successSoft)
      : this.inputBackground())
    .onClick(() => this.onLogin(source))
  }

  build() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(20)
            .fontColor([Color.White])
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .justifyContent(FlexAlign.Center)
        .linearGradient({ angle: 135, colors: [['#4C8DFF', 0], ['#0A59F7', 1]] })

        Column({ space: 2 }) {
          Text('新手引导')
            .fontSize(21)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.dark()))
          Text('大学事项综合待办')
            .fontSize(11)
            .fontColor(textTertiary(this.dark()))
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Button({ type: ButtonType.Capsule }) {
          Text('跳过')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(textSecondary(this.dark()))
        }
        .height(36)
        .padding({ left: 14, right: 14 })
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .enabled(!this.saving)
        .onClick(() => this.onClose())
      }
      .width('100%')

      Column({ space: 6 }) {
        Row({ space: 6 }) {
          ForEach([0, 1, 2], (barIndex: number) => {
            Column()
              .layoutWeight(1)
              .height(5)
              .borderRadius(3)
              .backgroundColor(this.step >= barIndex
                ? accentPrimary(this.dark())
                : this.inputBackground())
          }, (barIndex: number) => `${barIndex}`)
        }
        .width('100%')

        Text(this.step < 3 ? `第 ${this.step + 1} / 3 步` : '已完成配置')
          .fontSize(12)
          .fontColor(textTertiary(this.dark()))
          .width('100%')
      }
      .width('100%')

      Scroll() {
        Column({ space: 16 }) {
          if (this.step === 0) {
            Column({ space: 12 }) {
              Text('欢迎使用大学事项')
                .fontSize(23)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('几步完成学期设置和平台登录，即可查看课程、作业与考试。所有设置以后都可以修改，也可以直接跳过。')
                .fontSize(14)
                .lineHeight(24)
                .fontColor(textSecondary(this.dark()))
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(20)
            .backgroundColor(this.cardBackground())
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .systemMaterial(this.cardMat())
          } else if (this.step === 1) {
            Column({ space: 14 }) {
              Text('设置学期与教务')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('选择当前课表所属学年、学期和第一周的星期一。教务地址可稍后在设置中填写。')
                .fontSize(13)
                .lineHeight(21)
                .fontColor(textSecondary(this.dark()))

              Row({ space: 8 }) {
                Select(academicYearOptions())
                  .value(`${this.year}–${this.year + 1}`)
                  .selected(2100 - this.year)
                  .fontColor(textPrimary(this.dark()))
                  .selectedOptionFontColor(accentPrimary(this.dark()))
                  .optionFontColor(textPrimary(this.dark()))
                  .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
                  .menuBackgroundBlurStyle(cardBlur(this.immersive()))
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .borderRadius(16)
                  .backgroundColor(this.inputBackground())
                  .layoutWeight(1)
                  .onSelect((index: number) => this.year = 2100 - index)
                Select([{ value: '第 1 学期' }, { value: '第 2 学期' }, { value: '第 3 学期' }])
                  .value(`第 ${this.semester} 学期`)
                  .selected(this.semester - 1)
                  .fontColor(textPrimary(this.dark()))
                  .selectedOptionFontColor(accentPrimary(this.dark()))
                  .optionFontColor(textPrimary(this.dark()))
                  .menuBackgroundColor(this.dark() ? TodoColors.surfaceDark : TodoColors.surface)
                  .menuBackgroundBlurStyle(cardBlur(this.immersive()))
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .borderRadius(16)
                  .backgroundColor(this.inputBackground())
                  .onSelect((index: number) => this.semester = index + 1)
              }
              .width('100%')

              Row({ space: 8 }) {
                Button({ type: ButtonType.Capsule }) {
                  Text(this.termDate || '选择学期开始日期')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(accentPrimary(this.dark()))
                }
                .layoutWeight(1)
                .height(42)
                .padding({ left: 14, right: 14 })
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                .onClick(() => this.pickDate())

                if (this.termDate) {
                  Button({ type: ButtonType.Capsule }) {
                    Text('清除')
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(textSecondary(this.dark()))
                  }
                  .height(42)
                  .padding({ left: 16, right: 16 })
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .backgroundColor(controlBg(this.dark(), this.immersive()))
                  .onClick(() => this.termDate = '')
                }
              }
              .width('100%')

              TextInput({ text: this.jwUrl, placeholder: '学校教务登录地址（https://）' })
                .fontColor(textPrimary(this.dark()))
                .placeholderColor(textTertiary(this.dark()))
                .backgroundColor(this.inputBackground())
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .borderRadius(16)
                .height(44)
                .onChange((value: string) => this.jwUrl = value)
                .width('100%')
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(20)
            .backgroundColor(this.cardBackground())
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .systemMaterial(this.cardMat())
          } else if (this.step === 2) {
            Column({ space: 12 }) {
              Text('登录学习平台')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('按需登录；没有账号的平台可以跳过。本地事项和课表无需登录也能使用。')
                .fontSize(13)
                .lineHeight(21)
                .fontColor(textSecondary(this.dark()))
              this.loginPlatformButton('ykt', '登录雨课堂', '雨课堂：已登录')
              this.loginPlatformButton('chaoxing', '登录学习通', '学习通：已登录')
              this.loginPlatformButton('pigai', '登录批改网', '批改网：已登录')
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(20)
            .backgroundColor(this.cardBackground())
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .systemMaterial(this.cardMat())
          } else {
            Column({ space: 12 }) {
              Text('开始使用')
                .fontSize(21)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark()))
              Text('在事项页同步已登录平台；在课表页导入课程。考试、成绩和宿舍水电可从侧边菜单进入，通知权限可在设置中开启。')
                .fontSize(14)
                .lineHeight(24)
                .fontColor(textSecondary(this.dark()))
              Text('以后可在“设置 → 备份与关于”重新打开新手引导。')
                .fontSize(13)
                .fontColor(textTertiary(this.dark()))
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(20)
            .backgroundColor(this.cardBackground())
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .systemMaterial(this.cardMat())
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')

      if (this.message) {
        Text(this.message)
          .fontSize(12)
          .fontColor(overduePrimary(this.dark()))
          .width('100%')
      }

      Row({ space: 12 }) {
        if (this.step > 0) {
          Button({ type: ButtonType.Capsule }) {
            Text('上一步')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
          }
          .height(42)
          .padding({ left: 20, right: 20 })
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .enabled(!this.saving)
          .onClick(() => {
            this.step--;
            this.message = '';
          })
        }

        Button({ type: ButtonType.Capsule }) {
          Text(this.step === 3 ? '完成' : this.saving ? '保存中…' : '下一步')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .layoutWeight(1)
        .height(42)
        .backgroundColor(accentPrimary(this.dark()))
        .enabled(!this.saving)
        .onClick(() => { this.next(); })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 24, bottom: 28 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
    .systemMaterial(sheetMaterial(this.dark(), this.immersive()))
  }
}
