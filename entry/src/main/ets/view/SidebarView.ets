import { curves } from '@kit.ArkUI';
import { AppStore, NavigationItem } from '../viewmodel/AppStore';
import {
  TodoColors,
  TodoRadius,
  accentPrimary,
  borderHairline,
  textPrimary,
  textSecondary,
  textTertiary
} from './Theme';
import {
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  navBg,
  navBlur,
  navMaterial,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';

class SidebarSectionDef {
  readonly title: string;
  readonly keys: string[];

  constructor(title: string, keys: string[]) {
    this.title = title;
    this.keys = keys;
  }
}

class SidebarSection {
  readonly title: string;
  readonly items: NavigationItem[];

  constructor(title: string, items: NavigationItem[]) {
    this.title = title;
    this.items = items;
  }
}

@Component
export struct SidebarView {
  @ObjectLink store: AppStore;
  @Prop showMovedItems: boolean = true;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  onNavigate: () => void = () => {};
  onOpenPortal: () => void = () => {};
  onTutorial: () => void = () => {};

  private cachedRevision: number = -1;
  private cachedCounts: Map<string, number> = new Map<string, number>();

  private countFor(key: string): number {
    if (this.cachedRevision !== this.store.revision) {
      this.cachedCounts.clear();
      this.cachedRevision = this.store.revision;
    }
    const existing = this.cachedCounts.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const computed = this.store.navCount(key);
    this.cachedCounts.set(key, computed);
    return computed;
  }

  private shouldShowPortalEntry(): boolean {
    return this.store.settings.enableZcstCampusServices ||
      this.store.settings.schoolOaUrl.trim().length > 0;
  }

  private visibleItems(): NavigationItem[] {
    return this.store.navigation.filter((item: NavigationItem): boolean => {
      if (item.key === 'utility' && !this.store.settings.enableUtilityModule) {
        return false;
      }
      if (item.key === 'exams' && !this.store.settings.enableJwAcademic) {
        return false;
      }
      if (item.key === 'platform_chaoxing' && !this.store.settings.enableChaoxing) {
        return false;
      }
      if (item.key === 'platform_pigai' && !this.store.settings.enablePigai) {
        return false;
      }
      return true;
    });
  }

  private sections(): SidebarSection[] {
    const allowed = this.visibleItems();
    const byKey = new Map<string, NavigationItem>();
    for (const item of allowed) {
      byKey.set(item.key, item);
    }
    const groups: SidebarSection[] = [];
    const defs: SidebarSectionDef[] = [
      new SidebarSectionDef('任务视图', ['myday', 'planned', 'completed']),
      new SidebarSectionDef('学习平台', ['platform_ykt', 'platform_chaoxing', 'platform_pigai']),
      new SidebarSectionDef('校园工具', ['timetable', 'exams', 'utility'])
    ];
    for (const def of defs) {
      const items: NavigationItem[] = [];
      for (const key of def.keys) {
        const found = byKey.get(key);
        if (found) {
          items.push(found);
        }
      }
      if (items.length > 0 || (def.title === '校园工具' && this.shouldShowPortalEntry())) {
        groups.push(new SidebarSection(def.title, items));
      }
    }
    return groups;
  }

  private displayLabel(item: NavigationItem): string {
    if (item.key === 'exams') {
      return '考试';
    }
    if (item.key === 'utility') {
      return '水电费';
    }
    return item.label;
  }

  private iconFor(key: string): Resource {
    switch (key) {
      case 'myday':
        return $r('sys.symbol.sun_max');
      case 'planned':
        return $r('sys.symbol.calendar_badge_clock');
      case 'completed':
        return $r('sys.symbol.checkmark_circle');
      case 'platform_ykt':
        return $r('sys.symbol.book_pages');
      case 'platform_chaoxing':
        return $r('sys.symbol.doc_text');
      case 'platform_pigai':
        return $r('sys.symbol.square_and_pencil');
      case 'timetable':
        return $r('sys.symbol.square_grid_2x2');
      case 'exams':
        return $r('sys.symbol.calendar');
      case 'utility':
        return $r('sys.symbol.bolt');
      default:
        return $r('sys.symbol.list_bullet');
    }
  }

  private isItemSelected(key: string): boolean {
    return !this.store.settingsOpen && !this.store.isGlobalSearchMode() && this.store.selectedNav === key;
  }

  private itemIconColor(selected: boolean, dark: boolean): string {
    return selected ? accentPrimary(dark) : textSecondary(dark);
  }

  private avatarInitial(): string {
    return Array.from(this.store.displayUserName())[0] ?? '学';
  }

  private syncStatusSummary(): string {
    if (this.store.lastSyncedAt > 0) {
      const date = new Date(this.store.lastSyncedAt);
      const hh = date.getHours().toString().padStart(2, '0');
      const mm = date.getMinutes().toString().padStart(2, '0');
      return `上次同步 ${hh}:${mm}`;
    }
    return '尚未同步';
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        if (this.store.cloudAvatarUri().length > 0) {
          Image(this.store.cloudAvatarUri())
            .width(46)
            .height(46)
            .borderRadius(23)
            .objectFit(ImageFit.Cover)
        } else {
          Text(this.avatarInitial())
            .width(46)
            .height(46)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .linearGradient({ angle: 135, colors: [['#2B6BE6', 0], ['#5746CC', 1]] })
            .borderRadius(23)
        }
        Column({ space: 3 }) {
          Text(this.store.displayUserName())
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(textPrimary(this.store.isDark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.store.settings.customUserSubtitle.length > 0) {
            Text(this.store.settings.customUserSubtitle)
              .fontSize(12)
              .fontColor(textTertiary(this.store.isDark()))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 20 + this.safeTop, bottom: 10 })

      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(15)
          .fontColor([textTertiary(this.store.isDark())])
        Text('全站搜索…')
          .fontSize(12.5)
          .fontColor(textTertiary(this.store.isDark()))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .alignSelf(ItemAlign.Stretch)
      .height(38)
      .padding({ left: 12, right: 12 })
      .margin({ left: 12, right: 12, bottom: 10 })
      .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
      .borderRadius(19)
      .backgroundColor(subSurfaceBg(this.store.isDark(), this.store.useImmersiveGlass()))
      .backgroundBlurStyle(navBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
      .accessibilityText('全站搜索')
      .onClick(() => {
        this.store.beginGlobalSearch('');
        this.onNavigate();
      })

      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.sections(), (section: SidebarSection) => {
            Column({ space: 4 }) {
              Text(section.title)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(textTertiary(this.store.isDark()))
                .padding({ left: 12, top: 2, bottom: 2 })
                .width('100%')
              ForEach(section.items, (item: NavigationItem) => {
                Row({ space: 10 }) {
                  Column()
                    .width(3)
                    .height(18)
                    .borderRadius(2)
                    .backgroundColor(this.isItemSelected(item.key)
                      ? accentPrimary(this.store.isDark())
                      : Color.Transparent)
                  SymbolGlyph(this.iconFor(item.key))
                    .fontSize(18)
                    .fontColor([this.itemIconColor(this.isItemSelected(item.key), this.store.isDark())])
                  Text(this.displayLabel(item))
                    .fontSize(14)
                    .fontWeight(this.isItemSelected(item.key) ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.isItemSelected(item.key)
                      ? accentPrimary(this.store.isDark())
                      : textPrimary(this.store.isDark()))
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.countFor(item.key) > 0) {
                    Text(`${this.countFor(item.key)}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.isItemSelected(item.key)
                        ? (this.store.isDark() ? TodoColors.onAccentSoftDark : TodoColors.onAccentSoft)
                        : textSecondary(this.store.isDark()))
                      .backgroundColor(this.isItemSelected(item.key)
                        ? (this.store.isDark() ? '#285291FF' : '#220A59F7')
                        : subSurfaceBg(this.store.isDark(), this.store.useImmersiveGlass()))
                      .borderRadius(999)
                      .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                      .textAlign(TextAlign.Center)
                      .constraintSize({ minWidth: 24 })
                  }
                }
                .width('100%')
                .height(42)
                .padding({ left: 10, right: 12 })
                .borderWidth(this.isItemSelected(item.key) && this.store.useImmersiveGlass() ? 0.75 : 0)
                .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
                .borderRadius(12)
                .backgroundColor(this.isItemSelected(item.key)
                  ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
                  : Color.Transparent)
                .animation({ curve: curves.springMotion(0.32, 0.85) })
                .onClick(() => {
                  this.store.selectNavigation(item.key);
                  this.onNavigate();
                })
              }, (item: NavigationItem) => item.key)
              if (section.title === '校园工具' && this.shouldShowPortalEntry()) {
                Row({ space: 10 }) {
                  Column()
                    .width(3)
                    .height(18)
                    .borderRadius(2)
                    .backgroundColor(Color.Transparent)
                  SymbolGlyph($r('sys.symbol.house'))
                    .fontSize(18)
                    .fontColor([textSecondary(this.store.isDark())])
                  Text('信息门户')
                    .fontSize(14)
                    .fontWeight(FontWeight.Normal)
                    .fontColor(textPrimary(this.store.isDark()))
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .height(42)
                .padding({ left: 10, right: 12 })
                .borderRadius(12)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.onNavigate();
                  this.onOpenPortal();
                })
              }
            }
            .width('100%')
          }, (section: SidebarSection) => section.title)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 4, bottom: 12 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)

      Column({ space: 8 }) {
        Row() {
          Text(this.syncStatusSummary())
            .fontSize(11)
            .fontColor(textTertiary(this.store.isDark()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(`已连 ${this.store.connectedPlatformCount()} 平台`)
            .fontSize(11)
            .fontColor(textSecondary(this.store.isDark()))
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 4 })

        if (this.showMovedItems) {
          Row({ space: 8 }) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.gearshape'))
                  .fontSize(18)
                  .fontColor([this.store.settingsOpen
                    ? accentPrimary(this.store.isDark())
                    : textSecondary(this.store.isDark())])
                Text('设置')
                  .fontSize(14)
                  .fontWeight(this.store.settingsOpen ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.store.settingsOpen
                    ? accentPrimary(this.store.isDark())
                    : textPrimary(this.store.isDark()))
                Blank()
              }
              .width('100%')
              .padding({ left: 14, right: 14 })
              .height(44)
            }
            .layoutWeight(1)
            .height(44)
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(this.store.settingsOpen
              ? softAccentGlassBg(this.store.isDark(), this.store.useImmersiveGlass())
              : controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .accessibilityText('设置')
            .animation({ curve: curves.springMotion(0.32, 0.85) })
            .onClick(() => {
              this.store.openSettings();
              this.onNavigate();
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.questionmark_circle'))
                .fontSize(18)
                .fontColor([textSecondary(this.store.isDark())])
            }
            .width(44)
            .height(44)
            .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
            .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
            .accessibilityText('新手向导')
            .onClick(() => {
              this.onNavigate();
              this.onTutorial();
            })
          }
          .width('100%')
        } else {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.questionmark_circle'))
                .fontSize(18)
                .fontColor([textSecondary(this.store.isDark())])
              Text('新手引导')
                .fontSize(14)
                .fontWeight(FontWeight.Normal)
                .fontColor(textPrimary(this.store.isDark()))
              Blank()
            }
            .width('100%')
            .padding({ left: 14, right: 14 })
            .height(40)
          }
          .width('100%')
          .height(40)
          .borderWidth(this.store.useImmersiveGlass() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.store.isDark(), this.store.useImmersiveGlass()))
          .backgroundColor(controlBg(this.store.isDark(), this.store.useImmersiveGlass()))
          .accessibilityText('新手向导')
          .onClick(() => {
            this.onNavigate();
            this.onTutorial();
          })
        }
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 6, bottom: 14 + this.safeBottom })
      .borderWidth({ top: 0.5 })
      .borderColor(borderHairline(this.store.isDark()))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(navBg(this.store.isDark(), this.store.useImmersiveGlass()))
    .backgroundBlurStyle(navBlur(this.store.useImmersiveGlass()), glassBlurOptions(this.store.isDark()))
    .systemMaterial(navMaterial(this.store.isDark(), this.store.useImmersiveGlass()))
    .borderWidth(this.store.useImmersiveGlass()
      ? { right: 0.75 }
      : (this.showMovedItems ? { right: 0.5 } : 0))
    .borderColor(this.store.useImmersiveGlass()
      ? glassHighlightColor(this.store.isDark(), true)
      : borderHairline(this.store.isDark()))
    .borderRadius(this.showMovedItems
      ? 0
      : { topRight: TodoRadius.nav, bottomRight: TodoRadius.nav })
    .clip(true)
  }
}
