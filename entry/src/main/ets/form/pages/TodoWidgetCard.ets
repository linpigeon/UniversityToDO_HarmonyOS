import { WidgetTodo } from '../WidgetModels';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct TodoWidgetCard {
  @LocalStorageProp('items') @Watch('onItemsChanged') private items: WidgetTodo[] = [];
  @LocalStorageProp('tab') private tab: string = 'myday';
  @LocalStorageProp('dark') private dark: boolean = false;
  @LocalStorageProp('dimension') private dimension: number = 4;
  @LocalStorageProp('dateLabel') private dateLabel: string = '';
  @LocalStorageProp('totalCount') private totalCount: number = 0;
  @LocalStorageProp('overdueCount') private overdueCount: number = 0;
  @State private menuOpen: boolean = false;
  @State private pendingDoneIds: string[] = [];

  private textColor(): string {
    return this.dark ? '#FFFFFF' : '#1B1B1B';
  }

  private secondaryColor(): string {
    return this.dark ? '#D2D6DE' : '#45484F';
  }

  private accentColor(): string {
    return this.dark ? '#75ACFF' : '#1B58C4';
  }

  private cardSurface(): string {
    return this.dark ? '#1FFFFFFF' : '#D9FFFFFF';
  }

  private cardBorder(): string {
    return this.dark ? '#24FFFFFF' : '#E6FFFFFF';
  }

  private overdueFg(): string {
    return this.dark ? '#FF949D' : '#A81E12';
  }

  private overdueBg(): string {
    return this.dark ? '#38FF6B78' : '#FDE7E9';
  }

  private chipBg(): string {
    return this.dark ? '#2675ACFF' : '#1A1B58C4';
  }

  private footerBarBg(): string {
    return this.dark ? '#2675ACFF' : '#1A1B58C4';
  }

  private sourceBg(): string {
    return this.dark ? '#26FFFFFF' : '#121B1B1B';
  }

  private starColor(): string {
    return this.dark ? '#FFD166' : '#B8620A';
  }

  private tabDotColor(target: string = this.tab): string {
    if (target === 'planned') {
      return this.dark ? '#F5B041' : '#B8620A';
    }
    if (target === 'announcement') {
      return this.dark ? '#52E3C7' : '#085E4C';
    }
    return this.accentColor();
  }

  private title(): string {
    if (this.tab === 'planned') {
      return '计划内';
    }
    return this.tab === 'announcement' ? '公告' : '我的一天';
  }

  private displayCount(): number {
    return this.totalCount > 0 ? this.totalCount : this.items.length;
  }

  private footerLabel(): string {
    const count = this.displayCount();
    if (this.dimension === 2) {
      return count > 0 ? `共 ${count} 项 · 查看 ›` : `查看${this.title()} ›`;
    }
    if (this.dimension === 4 && count > 0) {
      return `查看${this.title()}（共 ${count} 项） ›`;
    }
    return `查看${this.title()} ›`;
  }

  private onItemsChanged(): void {
    if (this.pendingDoneIds.length === 0) {
      return;
    }
    const remaining = this.pendingDoneIds.filter((id: string) =>
      this.items.some((item: WidgetTodo) => item.id === id));
    if (remaining.length !== this.pendingDoneIds.length) {
      this.pendingDoneIds = remaining;
    }
  }

  private isPendingDone(id: string): boolean {
    return this.pendingDoneIds.indexOf(id) >= 0;
  }

  private toggleTodoDone(id: string): void {
    if (id.length === 0 || this.tab === 'announcement' || this.isPendingDone(id)) {
      return;
    }
    this.pendingDoneIds = this.pendingDoneIds.concat([id]);
    postCardAction(this, {
      action: 'message',
      params: { action: 'toggleDone', todoId: id }
    });
  }

  private openTodoDetail(id: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { target: `todo:${id}` }
    });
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
    Row({ space: 7 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.tabDotColor(target))
      Text(label)
        .fontSize(13)
        .fontColor(this.tab === target ? this.accentColor() : this.textColor())
        .fontWeight(this.tab === target ? FontWeight.Medium : FontWeight.Normal)
        .layoutWeight(1)
      if (this.tab === target) {
        Text('✓')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor())
      }
    }
    .width('100%')
    .height(32)
    .padding({ left: 10, right: 10 })
    .borderRadius(9)
    .backgroundColor(this.tab === target ? this.chipBg() : Color.Transparent)
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.switchTab(target))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: this.dimension === 2 ? 4 : (this.dimension === 3 ? 5 : 8) }) {
        Row({ space: 6 }) {
          Row({ space: 5 }) {
            Column()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.tabDotColor())
            Text(this.title())
              .fontSize(this.dimension === 4 ? 13.5 : 12.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textColor())
              .maxLines(1)
            Text('▾')
              .fontSize(11)
              .fontColor(this.secondaryColor())
          }
          .height(this.dimension === 4 ? 26 : 23)
          .padding({ left: 8, right: 8 })
          .borderRadius(12)
          .backgroundColor(this.chipBg())
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.menuOpen = !this.menuOpen;
          })

          if (this.dimension === 4 && this.dateLabel.length > 0 && this.overdueCount === 0) {
            Text(this.dateLabel)
              .fontSize(10.5)
              .fontColor(this.secondaryColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          Blank()

          if (this.dimension !== 2) {
            if (this.overdueCount > 0 && this.tab !== 'announcement') {
              Text(`${this.overdueCount} 逾期`)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.overdueFg())
                .backgroundColor(this.overdueBg())
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(10)
                .maxLines(1)
            }
            if (this.dimension === 4 || this.overdueCount === 0 || this.tab === 'announcement') {
              Text(`${this.displayCount()} 项`)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentColor())
                .backgroundColor(this.chipBg())
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(10)
                .maxLines(1)
            }
          }

          Button(this.dimension === 4 ? '↻ 刷新' : '↻')
            .fontSize(this.dimension === 4 ? 11.5 : 13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
            .backgroundColor(this.chipBg())
            .height(this.dimension === 4 ? 24 : 22)
            .borderRadius(12)
            .padding({ left: this.dimension === 4 ? 9 : 7, right: this.dimension === 4 ? 9 : 7, top: 0, bottom: 0 })
            .onClick(() => this.switchTab(this.tab))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.items.length === 0) {
          Column({ space: this.dimension === 2 ? 6 : 8 }) {
            Column() {
              Text('✓')
                .fontSize(this.dimension === 2 ? 15 : 18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.tab === 'announcement'
                  ? (this.dark ? '#52E3C7' : '#085E4C')
                  : this.accentColor())
            }
            .width(this.dimension === 2 ? 32 : 40)
            .height(this.dimension === 2 ? 32 : 40)
            .borderRadius(20)
            .backgroundColor(this.tab === 'announcement'
              ? (this.dark ? '#2652E3C7' : '#E0F5EA')
              : this.chipBg())
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)

            Text(this.tab === 'announcement' ? '暂无公告' : '暂无待办事项')
              .fontSize(this.dimension === 2 ? 12.5 : 13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
              .maxLines(1)
            if (this.dimension !== 2) {
              Text('一切井井有条，点击下方查看全部')
                .fontSize(11)
                .fontColor(this.secondaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (this.dimension === 2) {
          Row({ space: 6 }) {
            if (this.tab !== 'announcement') {
              Column() {
                Column() {
                  if (this.isPendingDone(this.items[0].id)) {
                    Text('✓')
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#FFFFFF')
                  }
                }
                .width(16)
                .height(16)
                .borderRadius(8)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(this.isPendingDone(this.items[0].id)
                  ? (this.items[0].accent || this.accentColor())
                  : Color.Transparent)
                .border(this.isPendingDone(this.items[0].id)
                  ? { width: 0 }
                  : {
                      width: 1.6,
                      color: this.items[0].overdue
                        ? this.overdueFg()
                        : (this.items[0].accent || this.accentColor())
                    })
              }
              .width(26)
              .height(32)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => this.toggleTodoDone(this.items[0].id))
            } else {
              Column()
                .width(3.5)
                .height(34)
                .borderRadius(2)
                .backgroundColor(this.items[0].accent || this.accentColor())
            }

            Column({ space: 2 }) {
              Row({ space: 4 }) {
                Text(this.items[0].source || '事项')
                  .fontSize(9)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.secondaryColor())
                  .backgroundColor(this.sourceBg())
                  .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                  .borderRadius(5)
                  .maxLines(1)
                Blank()
                if (this.items[0].unread) {
                  Column()
                    .width(6)
                    .height(6)
                    .borderRadius(3)
                    .backgroundColor(this.accentColor())
                }
                if (this.items[0].starred) {
                  Text('★')
                    .fontSize(11)
                    .fontColor(this.starColor())
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(this.items[0].title)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textColor())
                .maxLines(2)
                .lineHeight(14.5)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .decoration(this.isPendingDone(this.items[0].id)
                  ? { type: TextDecorationType.LineThrough, color: this.secondaryColor() }
                  : { type: TextDecorationType.None })
                .width('100%')

              Text(this.items[0].detail)
                .fontSize(9.5)
                .lineHeight(12)
                .fontWeight(this.items[0].overdue ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.items[0].overdue ? this.overdueFg() : this.secondaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .opacity(this.isPendingDone(this.items[0].id) ? 0.55 : 1)
            .onClick(() => this.openTodoDetail(this.items[0].id))
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 7, right: 7, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor(this.cardSurface())
          .border({ width: 0.75, color: this.cardBorder() })
          .clip(true)
          .alignItems(VerticalAlign.Center)
        } else {
          List({ space: this.dimension === 3 ? 4 : 7 }) {
            ForEach(this.items, (item: WidgetTodo) => {
              ListItem() {
                Row({ space: 6 }) {
                  if (this.tab !== 'announcement') {
                    Column() {
                      Column() {
                        if (this.isPendingDone(item.id)) {
                          Text('✓')
                            .fontSize(this.dimension === 3 ? 10.5 : 11.5)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#FFFFFF')
                        }
                      }
                      .width(this.dimension === 3 ? 17 : 19)
                      .height(this.dimension === 3 ? 17 : 19)
                      .borderRadius(10)
                      .justifyContent(FlexAlign.Center)
                      .alignItems(HorizontalAlign.Center)
                      .backgroundColor(this.isPendingDone(item.id)
                        ? (item.accent || this.accentColor())
                        : Color.Transparent)
                      .border(this.isPendingDone(item.id)
                        ? { width: 0 }
                        : {
                            width: 1.6,
                            color: item.overdue
                              ? this.overdueFg()
                              : (item.accent || this.accentColor())
                          })
                    }
                    .width(this.dimension === 3 ? 26 : 30)
                    .height(this.dimension === 3 ? 30 : 36)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .onClick(() => this.toggleTodoDone(item.id))
                  } else {
                    Column()
                      .width(3.5)
                      .height(this.dimension === 3 ? 26 : 36)
                      .borderRadius(2)
                      .backgroundColor(item.accent || this.accentColor())
                  }

                  Row({ space: 6 }) {
                    Column({ space: this.dimension === 3 ? 1.5 : 3 }) {
                      Row({ space: 4 }) {
                        if (item.unread) {
                          Column()
                            .width(6)
                            .height(6)
                            .borderRadius(3)
                            .backgroundColor(this.accentColor())
                        }
                        if (item.starred) {
                          Text('★')
                            .fontSize(11)
                            .fontColor(this.starColor())
                        }
                        Text(item.title)
                          .fontSize(this.dimension === 3 ? 12.5 : 13)
                          .lineHeight(this.dimension === 3 ? 15 : 17)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.textColor())
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .decoration(this.isPendingDone(item.id)
                            ? { type: TextDecorationType.LineThrough, color: this.secondaryColor() }
                            : { type: TextDecorationType.None })
                          .layoutWeight(1)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)

                      Row({ space: 6 }) {
                        Text(item.source || '事项')
                          .fontSize(this.dimension === 3 ? 9 : 9.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.secondaryColor())
                          .backgroundColor(this.sourceBg())
                          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                          .borderRadius(5)
                          .maxLines(1)
                        Text(item.detail)
                          .fontSize(this.dimension === 3 ? 10 : 10.5)
                          .lineHeight(this.dimension === 3 ? 12.5 : 14)
                          .fontWeight(item.overdue ? FontWeight.Bold : FontWeight.Normal)
                          .fontColor(item.overdue ? this.overdueFg() : this.secondaryColor())
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    Text('›')
                      .fontSize(16)
                      .fontColor(this.secondaryColor())
                  }
                  .layoutWeight(1)
                  .alignItems(VerticalAlign.Center)
                  .opacity(this.isPendingDone(item.id) ? 0.55 : 1)
                  .onClick(() => this.openTodoDetail(item.id))
                }
                .width('100%')
                .padding(this.dimension === 3
                  ? { left: 8, right: 8, top: 4, bottom: 4 }
                  : { left: 10, right: 9, top: 7, bottom: 7 })
                .borderRadius(this.dimension === 3 ? 10 : 12)
                .backgroundColor(this.cardSurface())
                .border({ width: 0.75, color: this.cardBorder() })
                .clip(true)
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
            }, (item: WidgetTodo) => `${item.id}_${item.overdue}_${item.starred}_${item.unread}_${item.accent}_${this.dark}_${this.dimension}_${this.isPendingDone(item.id) ? 1 : 0}`)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }

        Button(this.footerLabel())
          .fontSize(this.dimension === 4 ? 11.5 : 10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor())
          .backgroundColor(this.footerBarBg())
          .width('100%')
          .height(this.dimension === 2 ? 21 : (this.dimension === 3 ? 22 : 28))
          .borderRadius(14)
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
      .padding(this.dimension === 2 ? 8 : (this.dimension === 3 ? { left: 10, right: 10, top: 8, bottom: 8 } : 14))
      .linearGradient({
        angle: 145,
        colors: this.dark
          ? [['#141D30', 0], ['#1C202B', 0.55], ['#221B2E', 1]]
          : [['#E8F2FF', 0], ['#F7FAFF', 0.55], ['#F3EEFD', 1]]
      })

      if (this.menuOpen) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.menuOpen = false;
          })

        Column({ space: 2 }) {
          this.menuOption('myday', '我的一天')
          this.menuOption('planned', '计划内')
          this.menuOption('announcement', '公告')
        }
        .width(146)
        .padding(5)
        .margin({ left: 10, top: 40 })
        .borderRadius(14)
        .backgroundColor(this.dark ? '#F5262B36' : '#F5FFFFFF')
        .border({ width: 0.75, color: this.cardBorder() })
        .shadow({ radius: 14, color: '#2E000000', offsetY: 4 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
