import { WidgetSession, WidgetTodo } from '../WidgetData';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct UniversityWidgetCard {
  @LocalStorageProp('items') private items: WidgetTodo[] = [];
  @LocalStorageProp('sessions') private sessions: WidgetSession[] = [];
  @LocalStorageProp('dark') private dark: boolean = false;
  @LocalStorageProp('tab') private tab: string = 'myday';

  private textColor(): string {
    return this.dark ? '#FFFFFF' : '#1B1B1B';
  }

  private secondaryColor(): string {
    return this.dark ? '#C8C6C4' : '#5C5C5C';
  }

  @Builder
  tabButton(key: string, label: string) {
    Button(label)
      .fontSize(12)
      .fontColor(this.tab === key ? '#2564CF' : this.secondaryColor())
      .fontWeight(this.tab === key ? FontWeight.Medium : FontWeight.Normal)
      .backgroundColor(Color.Transparent)
      .padding({ left: 0, right: 0, top: 4, bottom: 4 })
      .onClick(() => {
        postCardAction(this, {
          action: 'message',
          params: { target: key }
        });
      })
  }

  @Builder
  courseLine(item: WidgetSession) {
    Row({ space: 10 }) {
      Text(`${item.session.startTime}-${item.session.endTime}`)
        .fontSize(11)
        .fontColor('#2564CF')
        .width(82)
      Column({ space: 2 }) {
        Text(item.session.name)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${item.status} · ${item.session.location || '地点未设置'}`)
          .fontSize(11)
          .fontColor(this.secondaryColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  @Builder
  todoLine(item: WidgetTodo) {
    Column({ space: 3 }) {
      Text(item.title)
        .fontSize(13)
        .fontColor(this.textColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(item.detail)
        .fontSize(11)
        .fontColor(this.secondaryColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('大学事项')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
        Blank()
        Button('刷新')
          .fontSize(11)
          .fontColor('#2564CF')
          .backgroundColor(Color.Transparent)
          .padding(4)
          .onClick(() => {
            postCardAction(this, {
              action: 'message',
              params: { target: this.tab }
            });
          })
      }
      .width('100%')

      Row({ space: 14 }) {
        this.tabButton('myday', '我的一天')
        this.tabButton('planned', '计划内')
        this.tabButton('announcement', '公告')
      }
      .width('100%')

      if (this.tab !== 'announcement' && this.sessions.length > 0) {
        Text('接下来课程')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.secondaryColor())
          .width('100%')
        ForEach(this.sessions, (item: WidgetSession) => {
          this.courseLine(item)
        }, (item: WidgetSession) => item.session.id)
      }

      Text(this.tab === 'announcement' ? '最新公告' : '近期事项')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.secondaryColor())
        .width('100%')

      if (this.items.length === 0) {
        Text(this.tab === 'announcement' ? '暂无公告' : '暂无待办')
          .fontSize(12)
          .fontColor(this.secondaryColor())
          .width('100%')
      } else {
        ForEach(this.items.slice(0, 3), (item: WidgetTodo) => {
          this.todoLine(item)
        }, (item: WidgetTodo) => item.id)
      }

      Blank()

      Button('点击查看')
        .fontSize(11)
        .fontColor('#2564CF')
        .backgroundColor(Color.Transparent)
        .width('100%')
        .padding({ top: 4, bottom: 4 })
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
    .padding(16)
    .linearGradient({
      angle: 145,
      colors: this.dark ? [['#172033', 0], ['#232323', 0.65], ['#241E2D', 1]] : [['#EAF3FF', 0], ['#FAF9F8', 0.65], ['#F6F1FC', 1]]
    })
  }
}
