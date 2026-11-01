import { AppStore, NavigationItem } from '../viewmodel/AppStore';
import { TodoColors } from './Theme';
import { glassColor, glassMaterial } from './Glass';

@Component
export struct SidebarView {
  @ObjectLink store: AppStore;
  onNavigate: () => void = () => {};

  private iconFor(key: string): Resource {
    switch (key) {
      case 'myday':
        return $r('sys.symbol.sun_max');
      case 'planned':
        return $r('sys.symbol.calendar_badge_clock');
      case 'homework':
        return $r('sys.symbol.square_and_pencil');
      case 'course':
        return $r('sys.symbol.book_pages');
      case 'timetable':
        return $r('sys.symbol.square_grid_2x2');
      case 'announcement':
        return $r('sys.symbol.horn_fill');
      case 'completed':
        return $r('sys.symbol.checkmark_circle');
      default:
        return $r('sys.symbol.list_bullet');
    }
  }

  private itemColor(selected: boolean): string {
    if (selected) {
      return this.store.isDark() ? TodoColors.accentDark : TodoColors.accent;
    }
    return this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary;
  }

  build() {
    Column() {
      Row({ space: 11 }) {
        Text((this.store.settings.customUserName || '大').substring(0, 1))
          .width(36)
          .height(36)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .textAlign(TextAlign.Center)
          .linearGradient({ angle: 135, colors: [['#5B9DFF', 0], ['#6556D9', 1]] })
          .borderRadius(18)
        Column({ space: 3 }) {
          Text(this.store.settings.customUserName || '大学事项')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.store.settings.customUserSubtitle || '学习，有条不紊')
            .fontSize(10)
            .fontColor(TodoColors.tertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 10 })

      Scroll() {
        Column({ space: 2 }) {
          ForEach(this.store.navigation, (item: NavigationItem) => {
            Row({ space: 10 }) {
              SymbolGlyph(this.iconFor(item.key))
                .fontSize(17)
                .fontColor([this.itemColor(this.store.selectedNav === item.key)])
              Text(item.label)
                .fontSize(13)
                .fontWeight(this.store.selectedNav === item.key ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.store.selectedNav === item.key
                  ? (this.store.isDark() ? TodoColors.accentDark : TodoColors.accent)
                  : (this.store.isDark() ? TodoColors.textDark : TodoColors.text))
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.store.navCount(item.key) > 0) {
                Text(`${this.store.navCount(item.key)}`)
                  .fontSize(10)
                  .fontColor(this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary)
                  .backgroundColor(this.store.isDark() ? TodoColors.backgroundDark : TodoColors.background)
                  .borderRadius(9)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .textAlign(TextAlign.Center)
                  .constraintSize({ minWidth: 20 })
              }
            }
            .width('100%')
            .height(40)
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor(this.store.selectedNav === item.key
              ? (this.store.isDark() ? TodoColors.accentSoftDark : TodoColors.accentSoft) : Color.Transparent)
            .onClick(() => {
              this.store.selectNavigation(item.key);
              this.onNavigate();
            })
          }, (item: NavigationItem) => item.key)
        }
        .width('100%')
        .padding({ left: 9, right: 9, top: 6, bottom: 8 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)

      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .fontSize(16)
            .fontColor([this.store.isDark() ? TodoColors.secondaryDark : TodoColors.secondary])
          Text('设置')
            .fontSize(13)
            .fontColor(this.store.isDark() ? TodoColors.textDark : TodoColors.text)
        }
        .padding({ left: 14, right: 14 })
        .height(40)
      }
      .width('92%')
      .backgroundColor(glassColor(this.store.isDark()))
      .borderRadius(12)
      .systemMaterial(glassMaterial(this.store.isDark()))
      .margin({ top: 6, bottom: 16 })
      .accessibilityText('设置')
      .onClick(() => {
        this.store.openSettings();
        this.onNavigate();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(glassColor(this.store.isDark()))
    .systemMaterial(glassMaterial(this.store.isDark()))
  }
}
