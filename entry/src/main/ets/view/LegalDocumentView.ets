import { curves } from '@kit.ArkUI';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  cardBg,
  cardBlur,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  sheetBlur,
  softAccentGlassBg
} from './Glass';

export type LegalDocKind = 'agreement' | 'privacy';

interface LegalSection {
  title: string;
  body: string;
}

const AGREEMENT_SECTIONS: LegalSection[] = [
  {
    title: '一、服务主体与适用范围',
    body: '本协议为您与 UniversityToDo 开发者（Linpigeon、Max）及运营主体（老牧师）之间关于使用 UniversityToDo 鸿蒙客户端及配套手表伴随端所订立的协议。您使用本应用即表示已阅读并同意本协议。'
  },
  {
    title: '二、免登录本地优先体验',
    body: 'UniversityToDo 的核心功能（自建待办、日程提醒、本地课表、节次与时间设置、导出与导入本地备份等）完全支持免登录本地使用。您无需登录任何第三方校园或学习平台，即可直接创建与管理全部本地学习事项和课程安排。'
  },
  {
    title: '三、第三方平台可选接入说明',
    body: '雨课堂、超星学习通、批改网、学校教务系统、校园统一身份认证及宿舍水电费查询均为可选接入功能。相关同步能力依赖第三方平台既有网页契约与您本人持有的有效校园账号凭据；因第三方站点改版、网络波动或校园网限制造成的同步异常，不影响您本地已有数据与离线功能的使用。'
  },
  {
    title: '四、本地勾选与远端状态边界',
    body: '您在本应用内对同步来的课程作业或公告进行“完成/星标/筛选”等操作，仅更新本地视图状态，不会自动替您提交、修改或篡改任何第三方平台远端的作答、签到或成绩记录。'
  },
  {
    title: '五、可选云端同步、云推送与手表协同',
    body: '开启云端定时推送需额外授权并配置推送服务参数；开启“自建事项云同步”仅在您主动填写 HTTPS 同步服务地址与同步 Token 后，用于跨设备（Windows / Android / HarmonyOS）双向同步自建待办及本地勾选/星标/我的一天状态，可随时在“设置 → 备份与关于”关闭；开启华为手表协同（Wear Engine）仅在您本人配对的手机与手表间同步当日课程与待办摘要。您可随时在“设置”中关闭相关功能。'
  },
  {
    title: '六、知识产权与协议更新',
    body: 'UniversityToDo 的界面设计、软件代码与品牌标识依法享有相应权利。若本协议发生更新，我们会在应用“设置 → 备份与关于”及引导页同步更新文本内容。'
  }
];

const PRIVACY_SECTIONS: LegalSection[] = [
  {
    title: '一、基本信息',
    body: '应用名称：UniversityToDo；开发者：Linpigeon、Max；公司 / 运营主体名称：老牧师。我们严格遵循合法、正当、必要与“本地优先”的原则处理您的使用数据。'
  },
  {
    title: '二、本地优先数据存储',
    body: '您的自建待办、课表课程、考试安排、成绩与水电费缓存均默认存储在您设备本地的关系型数据库（RDB）及本地首选项（Preferences）中，不依赖中心化账户体系，也不会默认上传至开发者或运营主体的服务器。'
  },
  {
    title: '三、第三方账号凭据与会话安全',
    body: '当您主动登录雨课堂、学习通、批改网、学校教务或统一身份认证时，相关登录会话（Cookie）与账号凭据仅通过 HarmonyOS 系统级安全存储（Asset Store / 本地 Web Cookie 存储）加密保存在您的设备本地，并仅用于您主动触发的同步请求，不会上传给开发者（Linpigeon、Max）或运营主体（老牧师）。'
  },
  {
    title: '四、可选云端推送与自建事项云同步',
    body: '仅在您手动开启“云端定时推送”功能时，应用才会向您选用的推送通道发送必要的 Push Token 与任务订阅配置，用于在应用后台或未打开时送达课程与作业提醒；仅在您手动开启“自建事项云同步”时，应用才会向您指定的自建 HTTPS 服务同步自建待办及勾选/星标/我的一天标记，同步 Token 仅通过 HarmonyOS Asset Store 加密保存于本机，且该同步通道不会上传第三方校园平台账号密码、Cookie 或 Push Token。您可随时在设置中关闭并清除相关订阅或同步配置。'
  },
  {
    title: '五、手表协同同步说明',
    body: '当您启用 Wear Engine 手表同步时，手机端仅通过本地蓝牙点对点信道向已配对的华为手表同步当天课程名称、教室、时间及待办标题与截止时间，不传输账号密码、Cookie 或 Push Token。'
  },
  {
    title: '六、备份、导出与账号注销/清除',
    body: '您可随时在“设置 → 备份与关于”导出 JSON 格式本地备份（系统会主动剔除 Cookie、账号密码与 Push Token 等敏感凭据），也可在“设置 → 平台账号”单独退出任意第三方平台并清除本地缓存与会话凭据。'
  },
  {
    title: '七、系统权限使用说明',
    body: '应用仅按需请求以下权限：网络权限（用于您主动触发的平台同步、水电查询或检查更新）、通知与日程提醒权限（用于本地课表与待办到期提醒，可在系统设置或应用设置中随时关闭）。'
  }
];

@Component
export struct LegalDocumentView {
  @Prop dark: boolean = false;
  @Prop immersive: boolean = false;
  @Prop initialDoc: LegalDocKind = 'agreement';
  onClose: () => void = () => {};

  @State private activeDoc: LegalDocKind = 'agreement';

  aboutToAppear(): void {
    this.activeDoc = this.initialDoc;
  }

  private switchDoc(kind: LegalDocKind): void {
    if (this.activeDoc === kind) {
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.88) }, () => {
      this.activeDoc = kind;
    });
  }

  private sections(): LegalSection[] {
    return this.activeDoc === 'agreement' ? AGREEMENT_SECTIONS : PRIVACY_SECTIONS;
  }

  private titleText(): string {
    return this.activeDoc === 'agreement' ? '《用户协议》' : '《隐私政策》';
  }

  private tabBg(selected: boolean): string {
    return selected
      ? softAccentGlassBg(this.dark, this.immersive)
      : controlBg(this.dark, this.immersive);
  }

  private tabFg(selected: boolean): string {
    if (!selected) {
      return textSecondary(this.dark);
    }
    return this.dark ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft;
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        Column() {
          SymbolGlyph(this.activeDoc === 'agreement'
            ? $r('sys.symbol.doc_text')
            : $r('sys.symbol.shield_checkered'))
            .fontSize(20)
            .fontColor([accentPrimary(this.dark)])
        }
        .width(40)
        .height(40)
        .borderRadius(12)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(softAccentGlassBg(this.dark, this.immersive))
        .borderWidth(this.immersive ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark, this.immersive))

        Column({ space: 2 }) {
          Text(this.titleText())
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.dark))
          Text('UniversityToDo · 老牧师 · 开发者：Linpigeon、Max')
            .fontSize(12)
            .fontColor(textSecondary(this.dark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([textPrimary(this.dark)])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark, this.immersive))
        .backgroundColor(controlBg(this.dark, this.immersive))
        .accessibilityText('关闭')
        .onClick(() => this.onClose())
      }
      .width('100%')

      Row({ space: 8 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(14)
              .fontColor([this.tabFg(this.activeDoc === 'agreement')])
            Text('用户协议')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tabFg(this.activeDoc === 'agreement'))
          }
        }
        .layoutWeight(1)
        .height(38)
        .backgroundColor(this.tabBg(this.activeDoc === 'agreement'))
        .borderWidth(this.immersive ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark, this.immersive))
        .onClick(() => this.switchDoc('agreement'))

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.shield_checkered'))
              .fontSize(14)
              .fontColor([this.tabFg(this.activeDoc === 'privacy')])
            Text('隐私政策')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tabFg(this.activeDoc === 'privacy'))
          }
        }
        .layoutWeight(1)
        .height(38)
        .backgroundColor(this.tabBg(this.activeDoc === 'privacy'))
        .borderWidth(this.immersive ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark, this.immersive))
        .onClick(() => this.switchDoc('privacy'))
      }
      .width('100%')

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 6 }) {
            Text('应用名称：UniversityToDo')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(textPrimary(this.dark))
            Text('开发者：Linpigeon、Max')
              .fontSize(13)
              .fontColor(textSecondary(this.dark))
            Text('公司 / 运营主体名称：老牧师')
              .fontSize(13)
              .fontColor(textSecondary(this.dark))
          }
          .width('100%')
          .padding(14)
          .alignItems(HorizontalAlign.Start)
          .borderRadius(16)
          .backgroundColor(cardBg(this.dark, this.immersive))
          .backgroundBlurStyle(cardBlur(this.immersive), glassBlurOptions(this.dark))
          .borderWidth(this.immersive ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark, this.immersive))

          ForEach(this.sections(), (item: LegalSection) => {
            Column({ space: 6 }) {
              Text(item.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(textPrimary(this.dark))
              Text(item.body)
                .fontSize(13)
                .lineHeight(21)
                .fontColor(textSecondary(this.dark))
            }
            .width('100%')
            .padding(14)
            .alignItems(HorizontalAlign.Start)
            .borderRadius(16)
            .backgroundColor(cardBg(this.dark, this.immersive))
            .backgroundBlurStyle(cardBlur(this.immersive), glassBlurOptions(this.dark))
            .borderWidth(this.immersive ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark, this.immersive))
          }, (item: LegalSection) => `${this.activeDoc}_${item.title}`)

          Text('如对《用户协议》或《隐私政策》有任何疑问，请在应用“设置 → 备份与关于”查看最新说明。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor(textTertiary(this.dark))
            .width('100%')
            .padding({ left: 4, right: 4, bottom: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .transition(TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.32, 0.88) }))
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)

      Button({ type: ButtonType.Capsule }) {
        Text('我知道了')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
      .width('100%')
      .height(42)
      .backgroundColor(accentFill(this.dark))
      .onClick(() => this.onClose())
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(sheetBg(this.dark, this.immersive))
    .backgroundBlurStyle(sheetBlur(this.immersive), glassBlurOptions(this.dark))
  }
}
