import { curves } from '@kit.ArkUI';
import { TodoColors, accentPrimary, borderHairline, textSecondary } from './Theme';
import { glassBlurOptions, navBg, navBlur, navMaterial, softAccentGlassBg } from './Glass';

@Component
export struct BottomNavigationView {
  @Prop active: string = 'home';
  @Prop dark: boolean = false;
  @Prop immersive: boolean = true;
  onSelect: (key: string) => void = () => {};
  @State private barInnerWidth: number = 0;

  private activeIndex(): number {
    switch (this.active) {
      case 'timetable':
        return 1;
      case 'utility':
        return 2;
      case 'settings':
        return 3;
      default:
        return 0;
    }
  }

  private slotWidth(): number {
    return this.barInnerWidth > 0 ? this.barInnerWidth / 4 : 0;
  }

  private sliderBg(): string {
    if (this.immersive) {
      return this.dark ? softAccentGlassBg(true, true) : '#E6FFFFFF';
    }
    return this.dark ? TodoColors.accentSoftDark : TodoColors.accentSoft;
  }

  @Builder
  tabItem(key: string, label: string, icon: Resource) {
    Column({ space: 2 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.active === key ? accentPrimary(this.dark) : textSecondary(this.dark)])
        .scale(this.active === key ? { x: 1.06, y: 1.06 } : { x: 1, y: 1 })
        .animation({ curve: curves.springMotion(0.32, 0.78) })

      Text(label)
        .fontSize(10.5)
        .fontWeight(this.active === key ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.active === key ? accentPrimary(this.dark) : textSecondary(this.dark))
        .maxLines(1)
        .animation({ curve: curves.springMotion(0.32, 0.78) })
    }
    .layoutWeight(1)
    .height(54)
    .borderRadius(27)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label)
    .onClick(() => this.onSelect(key))
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.barInnerWidth > 0) {
        Column()
          .width(this.slotWidth())
          .height(54)
          .borderRadius(27)
          .backgroundColor(this.sliderBg())
          .shadow(this.immersive
            ? { radius: 8, color: this.dark ? '#28000000' : '#18000000', offsetY: 2 }
            : { radius: 0, color: Color.Transparent })
          .translate({ x: this.activeIndex() * this.slotWidth() })
          .animation({ curve: curves.springMotion(0.32, 0.72) })
      }

      Row() {
        this.tabItem('home', '事项', $r('sys.symbol.list_bullet'))
        this.tabItem('timetable', '课表', $r('sys.symbol.square_grid_2x2'))
        this.tabItem('utility', '水电费', $r('sys.symbol.bolt'))
        this.tabItem('settings', '设置', $r('sys.symbol.gearshape'))
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_: Area, area: Area) => {
        const nextWidth = Number(area.width);
        if (nextWidth > 0 && Math.abs(nextWidth - this.barInnerWidth) > 0.5) {
          this.barInnerWidth = nextWidth;
        }
      })
    }
    .width('100%')
    .constraintSize({ maxWidth: 360 })
    .height(62)
    .padding(4)
    .backgroundColor(navBg(this.dark, this.immersive))
    .backgroundBlurStyle(navBlur(this.immersive), glassBlurOptions(this.dark))
    .systemMaterial(navMaterial(this.dark, this.immersive))
    .borderWidth(this.immersive ? 0 : 0.5)
    .borderColor(borderHairline(this.dark))
    .borderRadius(31)
    .shadow(this.immersive
      ? { radius: 0, color: Color.Transparent }
      : {
          radius: 10,
          color: this.dark ? '#38000000' : '#16000000',
          offsetY: 4
        })
  }
}
