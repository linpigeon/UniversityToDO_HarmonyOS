import { WidgetTodo } from '../WidgetModels';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct TodoWidgetCard {
  @LocalStorageProp('items') private items: WidgetTodo[] = [];
  @LocalStorageProp('tab') private tab: string = 'myday';
  @LocalStorageProp('dark') private dark: boolean = false;
  @LocalStorageProp('dimension') private dimension: number = 4;
  @State private menuOpen: boolean = false;

  private textColor(): string {
    return this.dark ? '#FFFFFF' : '#1B1B1B';
  }

  private secondaryColor(): string {
    return this.dark ? '#D2D6DE' : '#45484F';
  }

  private accentColor(): string {
    return this.dark ? '#75ACFF' : '#1B58C4';
  }

  private title(): string {
    if (this.tab === 'planned') {
      return '计划内';
    }
    return this.tab === 'announcement' ? '公告' : '我的一天';
  }

  private compact(): boolean {
    return this.dimension !== 4;
  }

  private visibleCount(): number {
    if (this.dimension === 2) {
      return 1;
    }
    return this.dimension === 3 ? 2 : 3;
  }

  private switchTab(target: string): void {
    this.menuOpen = false;
    postCardAction(this, {
      action: 'message',
      params: { target: target }
    });
  }

  @Builder
  menuOption(target: string, label: string) {
    Button(label)
      .fontSize(13)
      .fontColor(this.tab === target ? this.accentColor() : this.textColor())
      .fontWeight(this.tab === target ? FontWeight.Medium : FontWeight.Normal)
      .backgroundColor(Color.Transparent)
      .width('100%')
      .height(30)
      .onClick(() => this.switchTab(target))
  }

  @Builder
  todoLine(item: WidgetTodo) {
    Row({ space: 6 }) {
      Column({ space: 2 }) {
        Text(item.title)
          .fontSize(13)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (!this.compact()) {
          Text(item.detail)
            .fontSize(10)
            .fontColor(this.secondaryColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text('›')
        .fontSize(18)
        .fontColor(this.secondaryColor())
    }
    .width('100%')
    .padding({ left: 8, right: 6, top: 5, bottom: 5 })
    .borderRadius(8)
    .backgroundColor(this.dark ? '#18FFFFFF' : '#80FFFFFF')
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { target: `todo:${item.id}` }
      });
    })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: this.compact() ? 4 : 8 }) {
        Row() {
          Row({ space: 4 }) {
            Text(this.title())
              .fontSize(this.compact() ? 15 : 17)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
            Text('▾')
              .fontSize(13)
              .fontColor(this.secondaryColor())
          }
          .height(24)
          .padding({ top: 0, bottom: 0 })
          .onClick(() => this.menuOpen = !this.menuOpen)
          Blank()
          Button(this.compact() ? '↻' : '刷新')
            .fontSize(this.compact() ? 14 : 12)
            .fontColor(this.accentColor())
            .backgroundColor(Color.Transparent)
            .height(24)
            .padding({ left: 6, right: 6, top: 0, bottom: 0 })
            .onClick(() => this.switchTab(this.tab))
        }
        .width('100%')

        if (this.items.length === 0) {
          Text(this.tab === 'announcement' ? '暂无公告' : '暂无待办')
            .fontSize(12)
            .fontColor(this.secondaryColor())
            .width('100%')
        } else {
          ForEach(this.items.slice(0, this.visibleCount()), (item: WidgetTodo) => {
            this.todoLine(item)
          }, (item: WidgetTodo) => item.id)
        }

        Blank()

        Button(`查看${this.title()}`)
          .fontSize(11)
          .fontColor(this.accentColor())
          .backgroundColor(Color.Transparent)
          .width('100%')
          .height(22)
          .padding(0)
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: { target: this.tab }
            });
          })
      }
      .width('100%')
      .height('100%')
      .padding(this.compact() ? 10 : 14)
      .linearGradient({
        angle: 145,
        colors: this.dark ? [['#172033', 0], ['#232323', 0.65], ['#241E2D', 1]] : [['#EAF3FF', 0], ['#FAF9F8', 0.65], ['#F6F1FC', 1]]
      })

      if (this.menuOpen) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .onClick(() => this.menuOpen = false)

        Column({ space: 0 }) {
          this.menuOption('myday', '我的一天')
          this.menuOption('planned', '计划内')
          this.menuOption('announcement', '公告')
        }
        .width(136)
        .padding(4)
        .margin({ left: 8, top: 38 })
        .borderRadius(12)
        .backgroundColor(this.dark ? '#F2323232' : '#F2FFFFFF')
        .shadow({ radius: 12, color: '#33000000', offsetY: 4 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
