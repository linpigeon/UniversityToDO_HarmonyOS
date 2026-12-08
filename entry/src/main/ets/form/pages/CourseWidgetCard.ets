import { WidgetSession } from '../WidgetModels';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct CourseWidgetCard {
  @LocalStorageProp('sessions') private sessions: WidgetSession[] = [];
  @LocalStorageProp('dark') private dark: boolean = false;
  @LocalStorageProp('dimension') private dimension: number = 4;

  private textColor(): string {
    return this.dark ? '#FFFFFF' : '#1B1B1B';
  }

  private secondaryColor(): string {
    return this.dark ? '#D2D6DE' : '#45484F';
  }

  private accentColor(): string {
    return this.dark ? '#75ACFF' : '#1B58C4';
  }

  private compact(): boolean {
    return this.dimension !== 4;
  }

  build() {
    Column({ space: this.compact() ? 4 : 8 }) {
      Row() {
        Text('今日课程')
          .fontSize(this.compact() ? 15 : 17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
        Blank()
        Button(this.compact() ? '↻' : '刷新')
          .fontSize(this.compact() ? 14 : 12)
          .fontColor(this.accentColor())
          .backgroundColor(Color.Transparent)
          .height(24)
          .padding({ left: 6, right: 6, top: 0, bottom: 0 })
          .onClick(() => {
            postCardAction(this, {
              action: 'message',
              params: { target: 'refresh' }
            });
          })
      }
      .width('100%')

      if (this.sessions.length === 0) {
        Column({ space: 4 }) {
          Text('今日暂无后续课程')
            .fontSize(this.compact() ? 12 : 13)
            .fontColor(this.textColor())
          if (!this.compact()) {
            Text('好好安排自己的时间吧')
              .fontSize(11)
              .fontColor(this.secondaryColor())
          }
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      } else {
        List({ space: 8 }) {
          ForEach(this.sessions, (item: WidgetSession) => {
            ListItem() {
              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(item.startTime)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.accentColor())
                  Text(item.endTime)
                    .fontSize(10)
                    .fontColor(this.secondaryColor())
                  Blank()
                  Text('›')
                    .fontSize(18)
                    .fontColor(this.secondaryColor())
                }
                .width('100%')
                Text(item.name)
                  .fontSize(this.compact() ? 12 : 13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                  .maxLines(2)
                  .lineHeight(15)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                Text(item.location || '地点未设置')
                  .fontSize(10)
                  .fontColor(this.secondaryColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .width('100%')
              .padding(this.dimension === 2
                ? { left: 8, right: 6, top: 5, bottom: 5 }
                : this.dimension === 3
                  ? { left: 8, right: 6, top: 6, bottom: 6 }
                  : 8)
              .borderRadius(10)
              .backgroundColor(this.dark ? '#18FFFFFF' : '#80FFFFFF')
              .onClick(() => {
                postCardAction(this, {
                  action: 'router',
                  abilityName: 'EntryAbility',
                  params: { target: `schedule:${item.scheduleItemId}` }
                });
              })
            }
            .width('100%')
          }, (item: WidgetSession) => item.id)
        }
        .width('100%')
        .layoutWeight(1)
      }

      Button('查看课表')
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
            params: { target: 'timetable' }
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
  }
}
