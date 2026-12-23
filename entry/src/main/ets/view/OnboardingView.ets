import { curves, uiMaterial } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { academicYearOptions, termDateText } from '../service/AcademicPicker';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  overduePrimary,
  successPrimary,
  textPrimary,
  textSecondary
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
import { LegalDocKind, LegalDocumentView } from './LegalDocumentView';

@Component
export struct OnboardingView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  onLogin: (source: string) => void = () => {};
  onJumpAction: (target: string) => void = () => {};

  @State private step: number = 0;
  @State private year: number = 2026;
  @State private semester: number = 1;
  @State private termDate: string = '';
  @State private jwUrl: string = '';
  @State private message: string = '';
  @State private saving: boolean = false;
  @Link legalDocVisible: boolean;
  @State private legalDocKind: LegalDocKind = 'agreement';

  private openLegalDoc(kind: LegalDocKind): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.legalDocKind = kind;
      this.legalDocVisible = true;
    });
  }

  private closeLegalDoc(): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.legalDocVisible = false;
    });
  }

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

  private async saveAcademicSettings(): Promise<boolean> {
    const url = this.jwUrl.trim();
    if (url && !url.startsWith('https://')) {
      this.message = '教务地址请使用 https:// 开头';
      return false;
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
        return false;
      }
      return true;
    } catch (error) {
      this.store.settings.term = previousTerm;
      this.store.settings.termStartDate = previousDate;
      this.store.settings.jwUrl = previousUrl;
      this.message = `保存失败：${(error as Error).message}`;
      return false;
    } finally {
      this.saving = false;
    }
  }

  private async next(): Promise<void> {
    if (this.saving) {
      return;
    }
    if (this.step === 2) {
      const ok = await this.saveAcademicSettings();
      if (!ok) {
        return;
      }
    }
    this.message = '';
    if (this.step < 4) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
        this.step++;
      });
    } else {
      this.onClose();
    }
  }

  private async jumpToTimetable(): Promise<void> {
    if (this.saving) {
      return;
    }
    const ok = await this.saveAcademicSettings();
    if (!ok) {
      return;
    }
    this.message = '';
    this.onJumpAction('timetable');
  }

  @Builder
  featureItem(icon: Resource, title: string, desc: string) {
    Row({ space: 10 }) {
      Column() {
        SymbolGlyph(icon)
          .fontSize(16)
          .fontColor([accentPrimary(this.dark())])
      }
      .width(32)
      .height(32)
      .borderRadius(10)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(textPrimary(this.dark()))
        Text(desc)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(textSecondary(this.dark()))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(10)
    .borderRadius(14)
    .alignItems(VerticalAlign.Top)
    .backgroundColor(this.inputBackground())
  }

  @Builder
  jumpActionButton(label: string, onTap: () => void) {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 6 }) {
        Text(label)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimary(this.dark()))
        SymbolGlyph($r('sys.symbol.arrow_up_right'))
          .fontSize(14)
          .fontColor([accentPrimary(this.dark())])
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
    }
    .width('100%')
    .height(40)
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
    .enabled(!this.saving)
    .onClick(() => onTap())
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
            .fontColor([textSecondary(this.dark())])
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
    Stack() {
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
          .linearGradient({ angle: 135, colors: [['#1B5AE0', 0], ['#084AD4', 1]] })

          Column({ space: 2 }) {
            Text('新手引导')
              .fontSize(21)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark()))
            Text('UniversityToDo')
              .fontSize(11)
              .fontColor(textSecondary(this.dark()))
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Button({ type: ButtonType.Capsule }) {
            Text('先本地使用')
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
            ForEach([0, 1, 2, 3, 4], (barIndex: number) => {
              Column()
                .layoutWeight(1)
                .height(6)
                .borderRadius(3)
                .backgroundColor(this.step >= barIndex
                  ? accentPrimary(this.dark())
                  : this.inputBackground())
                .onClick(() => {
                  if (this.saving) {
                    return;
                  }
                  this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
                    this.step = barIndex;
                    this.message = '';
                  });
                })
            }, (barIndex: number) => `${barIndex}`)
          }
          .width('100%')

          Text(`步骤 ${this.step + 1} / 5`)
            .fontSize(12)
            .fontColor(textSecondary(this.dark()))
            .width('100%')
        }
        .width('100%')

        Scroll() {
          Column({ space: 16 }) {
            if (this.step === 0) {
              Column({ space: 12 }) {
                Text('欢迎使用 UniversityToDo')
                  .fontSize(22)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.dark()))
                Text('无需登录任何第三方平台，即可立即使用本地待办、课表管理与日程提醒；按需可随时接入校园平台与跨端云同步。')
                  .fontSize(13.5)
                  .lineHeight(22)
                  .fontColor(textSecondary(this.dark()))

                this.featureItem(
                  $r('sys.symbol.list_bullet'),
                  '多平台作业汇总',
                  '按需同步雨课堂、学习通（任务点按课程汇总）与批改网；本地勾选仅改变本机视图，不影响平台远端状态。'
                )
                this.featureItem(
                  $r('sys.symbol.clock'),
                  '课前实况窗与云推送',
                  '支持课前实况窗与截止提醒；按需开启 HTTPS 云推送时仅上传提醒所需数据，不上传账密。'
                )
                this.featureItem(
                  $r('sys.symbol.shield_checkered'),
                  '本地加密与免登录',
                  '账密与会话加密存系统 Asset Store，所有第三方登录均为可选项，免登录即可使用本地功能。'
                )

                Column({ space: 6 }) {
                  Text('应用名称：UniversityToDo')
                    .fontSize(12)
                    .fontColor(textSecondary(this.dark()))
                  Text('开发者：Linpigeon、Max')
                    .fontSize(12)
                    .fontColor(textSecondary(this.dark()))
                  Text('公司 / 运营主体：老牧师')
                    .fontSize(12)
                    .fontColor(textSecondary(this.dark()))
                }
                .width('100%')
                .padding(12)
                .alignItems(HorizontalAlign.Start)
                .borderRadius(14)
                .backgroundColor(this.inputBackground())

                Button({ type: ButtonType.Capsule }) {
                  Text('跳过登录，先本地使用')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                }
                .width('100%')
                .height(42)
                .borderWidth(this.immersive() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                .enabled(!this.saving)
                .onClick(() => this.onClose())

                Row({ space: 8 }) {
                  Button({ type: ButtonType.Capsule }) {
                    Row({ space: 5 }) {
                      SymbolGlyph($r('sys.symbol.doc_text'))
                        .fontSize(14)
                        .fontColor([this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft])
                      Text('《用户协议》')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                    }
                  }
                  .layoutWeight(1)
                  .height(38)
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                  .onClick(() => this.openLegalDoc('agreement'))

                  Button({ type: ButtonType.Capsule }) {
                    Row({ space: 5 }) {
                      SymbolGlyph($r('sys.symbol.shield_checkered'))
                        .fontSize(14)
                        .fontColor([this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft])
                      Text('《隐私政策》')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.dark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                    }
                  }
                  .layoutWeight(1)
                  .height(38)
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
                  .onClick(() => this.openLegalDoc('privacy'))
                }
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
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            } else if (this.step === 1) {
              Column({ space: 12 }) {
                Text('绑定学习平台与云账号')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.dark()))
                Text('所有平台均可选，支持官方网页、账密或 Cookie 登录；正方教务与信息门户可共享统一认证会话。')
                  .fontSize(13)
                  .lineHeight(21)
                  .fontColor(textSecondary(this.dark()))

                this.loginPlatformButton('ykt', '登录雨课堂', '雨课堂：已登录')
                this.loginPlatformButton('chaoxing', '登录学习通', '学习通：已登录')
                this.loginPlatformButton('pigai', '登录批改网', '批改网：已登录')

                this.jumpActionButton('立即去绑定账号与云账号', () => {
                  this.onJumpAction('accounts');
                })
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
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            } else if (this.step === 2) {
              Column({ space: 14 }) {
                Text('课表、考试成绩与宿舍水电')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.dark()))
                Text('可在此设置当前学年、学期、第一周周一（用于计算周次与本学期水费）与教务地址，稍后也可随时修改。')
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

                TextInput({ text: this.jwUrl, placeholder: '学校教务登录地址（可选，https://）' })
                  .fontColor(textPrimary(this.dark()))
                  .placeholderColor(textSecondary(this.dark()))
                  .backgroundColor(this.inputBackground())
                  .borderWidth(this.immersive() ? 0.75 : 0)
                  .borderColor(glassHighlightColor(this.dark(), this.immersive()))
                  .borderRadius(16)
                  .height(44)
                  .onChange((value: string) => this.jwUrl = value)
                  .width('100%')

                this.featureItem(
                  $r('sys.symbol.calendar_badge_clock'),
                  '节次表、文本导入与全学期成绩',
                  '课程时间由节次表推导（关闭开关即停用该节）；支持 11 列 CSV/TSV 文本导入；教务获取会自动缓存全部学期考试与成绩。'
                )

                this.jumpActionButton('去看看课表页', () => {
                  this.jumpToTimetable();
                })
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
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            } else if (this.step === 3) {
              Column({ space: 12 }) {
                Text('全站秒搜与信息门户')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.dark()))
                Text('无论停留在哪个页面，都能快速检索全部事项或直达校内信息门户。')
                  .fontSize(13)
                  .lineHeight(21)
                  .fontColor(textSecondary(this.dark()))

                this.featureItem(
                  $r('sys.symbol.magnifyingglass'),
                  '全站秒搜与原页返回',
                  '任意页面均可全站搜索待办、作业与公告，退出搜索自动返回发起前页面。'
                )
                this.featureItem(
                  $r('sys.symbol.house'),
                  '信息门户、宿舍水电与静默保活',
                  '统一认证共享会话查询门户与水费（支持往期账单与电费低电量提醒），教务与门户每 10 分钟静默保活减少重登。'
                )
                this.featureItem(
                  $r('sys.symbol.arrow_clockwise'),
                  '课程实况窗与后台推送',
                  '课前自动展示实况窗倒计时，课中平滑推进进度条；开启云推送后后台也可接收提醒与更新。'
                )

                this.jumpActionButton('打开信息门户', () => {
                  this.onJumpAction('portal');
                })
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
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            } else {
              Column({ space: 12 }) {
                Text('三端云同步、桌面小组件与随时重看')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(textPrimary(this.dark()))
                Text('准备好随时开启高效学习生活，所有引导与进阶能力都可随时在侧栏与设置中找回。')
                  .fontSize(13)
                  .lineHeight(21)
                  .fontColor(textSecondary(this.dark()))

                this.featureItem(
                  $r('sys.symbol.cloud'),
                  '三端云同步与桌面卡片',
                  '与 Windows / Android 双向同步自建待办、勾选状态、课表与头像；支持 2×2 / 2×4 / 4×4 桌面动态卡片。'
                )
                this.featureItem(
                  $r('sys.symbol.square_grid_2x2'),
                  '脱敏备份与 GT6 手表',
                  '支持导入/导出不含密码、Cookie 与 Token 的 JSON 备份；配置 Wear Engine 指纹后可同步今日课程与待办至 GT6 手表。'
                )
                this.featureItem(
                  $r('sys.symbol.questionmark_circle'),
                  '随时重看本引导',
                  '可随时在侧栏、设置顶栏「?」图标或「设置 → 备份与关于」重新查看全部功能说明。'
                )

                this.jumpActionButton('前往云同步设置', () => {
                  this.onJumpAction('cloudsync');
                })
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
              .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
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
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
        }

        Row({ space: 8 }) {
          Text('使用即代表您已阅读并同意')
            .fontSize(11)
            .fontColor(textSecondary(this.dark()))
          Text('《用户协议》')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(accentPrimary(this.dark()))
            .padding({ top: 4, bottom: 4 })
            .onClick(() => this.openLegalDoc('agreement'))
          Text('与')
            .fontSize(11)
            .fontColor(textSecondary(this.dark()))
          Text('《隐私政策》')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(accentPrimary(this.dark()))
            .padding({ top: 4, bottom: 4 })
            .onClick(() => this.openLegalDoc('privacy'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)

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
            .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
            .onClick(() => {
              this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
                this.step--;
                this.message = '';
              });
            })
          }

          Button({ type: ButtonType.Capsule }) {
            Text(this.step === 4 ? '开始使用' : this.saving ? '保存中…' : '下一步')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .layoutWeight(1)
          .height(42)
          .backgroundColor(accentFill(this.dark()))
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

      if (this.legalDocVisible) {
        Column() {
          LegalDocumentView({
            dark: this.dark(),
            immersive: this.immersive(),
            initialDoc: this.legalDocKind,
            onClose: () => this.closeLegalDoc()
          })
        }
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.35, 0.85) }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
