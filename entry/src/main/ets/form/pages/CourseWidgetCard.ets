import { WidgetSession } from '../WidgetModels';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct CourseWidgetCard {
  @LocalStorageProp('sessions') private sessions: WidgetSession[] = [];
  @LocalStorageProp('dark') private dark: boolean = false;
  @LocalStorageProp('dimension') private dimension: number = 4;
  @LocalStorageProp('dateLabel') private dateLabel: string = '';
  @LocalStorageProp('weekLabel') private weekLabel: string = '';
  @LocalStorageProp('totalCount') private totalCount: number = 0;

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

  private softAccentBg(): string {
    return this.dark ? '#2E75ACFF' : '#1F1B58C4';
  }

  private ongoingBg(): string {
    return this.dark ? '#2E2EB872' : '#E0F5EA';
  }

  private ongoingFg(): string {
    return this.dark ? '#6BE3A4' : '#0B6E41';
  }

  private soonBg(): string {
    return this.dark ? '#2E75ACFF' : '#E2ECFF';
  }

  private soonFg(): string {
    return this.dark ? '#9EC5FF' : '#1B58C4';
  }

  private footerBarBg(): string {
    return this.dark ? '#2675ACFF' : '#1A1B58C4';
  }

  private sessionCount(): number {
    return this.totalCount > 0 ? this.totalCount : this.sessions.length;
  }

  private subtitleText(): string {
    if (this.dateLabel.length > 0 && this.weekLabel.length > 0) {
      return `${this.dateLabel} · ${this.weekLabel}`;
    }
    return this.dateLabel.length > 0 ? this.dateLabel : this.weekLabel;
  }

  private sessionMeta(item: WidgetSession): string {
    const location = item.location || '地点未设置';
    return this.dimension === 4 && item.teacher.length > 0 ? `${location} · ${item.teacher}` : location;
  }

  private focusStatusLabel(item: WidgetSession): string {
    if (item.ongoing) {
      return '进行中';
    }
    return item.soon && item.status.length > 0 ? item.status : '今日后续';
  }

  private focusStatusBg(item: WidgetSession): string {
    if (item.ongoing) {
      return this.ongoingBg();
    }
    return item.soon ? this.soonBg() : this.softAccentBg();
  }

  private focusStatusFg(item: WidgetSession): string {
    if (item.ongoing) {
      return this.ongoingFg();
    }
    return item.soon ? this.soonFg() : this.accentColor();
  }

  private footerLabel(): string {
    if (this.dimension === 2) {
      const count = this.sessionCount();
      return count > 0 ? `共 ${count} 节 · 课表 ›` : '查看课表 ›';
    }
    return this.dimension === 3 ? '查看课表 ›' : '查看完整课表 ›';
  }

  build() {
    Column({ space: this.dimension === 2 ? 4 : (this.dimension === 3 ? 5 : 8) }) {
      Row({ space: 6 }) {
        Column({ space: this.dimension === 2 ? 2.5 : 3 }) {
          Row()
            .width(this.dimension === 2 ? 8 : 11)
            .height(this.dimension === 2 ? 1.5 : 2)
            .borderRadius(1)
            .backgroundColor('#FFFFFF')
          Row()
            .width(this.dimension === 2 ? 8 : 11)
            .height(this.dimension === 2 ? 1.5 : 2)
            .borderRadius(1)
            .backgroundColor('#FFFFFF')
        }
        .width(this.dimension === 2 ? 16 : 22)
        .height(this.dimension === 2 ? 16 : 22)
        .borderRadius(this.dimension === 2 ? 5 : 6)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .linearGradient({
          angle: 135,
          colors: [['#4F95FF', 0], ['#1B58C4', 1]]
        })

        if (this.dimension === 4) {
          Column({ space: 1 }) {
            Text('今日课程')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textColor())
              .maxLines(1)
            if (this.subtitleText().length > 0) {
              Text(this.subtitleText())
                .fontSize(10.5)
                .fontColor(this.secondaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        } else if (this.dimension === 3) {
          Row({ space: 6 }) {
            Text('今日课程')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textColor())
              .maxLines(1)
            if (this.subtitleText().length > 0) {
              Text(this.subtitleText())
                .fontSize(10.5)
                .fontColor(this.secondaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Bottom)
        } else {
          Text('今日课程')
            .fontSize(13.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
            .maxLines(1)
            .layoutWeight(1)
        }

        if (this.sessions.length > 0 && this.dimension !== 2) {
          Text(`剩 ${this.sessionCount()} 节`)
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
            .backgroundColor(this.softAccentBg())
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(10)
            .maxLines(1)
        }

        Button(this.dimension === 4 ? '↻ 刷新' : '↻')
          .fontSize(this.dimension === 4 ? 11.5 : 13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor())
          .backgroundColor(this.softAccentBg())
          .height(this.dimension === 2 ? 22 : 24)
          .borderRadius(12)
          .padding({ left: this.dimension === 4 ? 9 : 7, right: this.dimension === 4 ? 9 : 7, top: 0, bottom: 0 })
          .onClick(() => {
            postCardAction(this, {
              action: 'message',
              params: { target: 'refresh' }
            });
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.sessions.length === 0) {
        Column({ space: this.dimension === 2 ? 6 : 8 }) {
          Column() {
            Text('✓')
              .fontSize(this.dimension === 2 ? 15 : 18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.accentColor())
          }
          .width(this.dimension === 2 ? 32 : 40)
          .height(this.dimension === 2 ? 32 : 40)
          .borderRadius(20)
          .backgroundColor(this.softAccentBg())
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)

          Text('今日暂无后续课程')
            .fontSize(this.dimension === 2 ? 12.5 : 13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .maxLines(1)
          if (this.dimension !== 2) {
            Text('安排好自由时间，或查看本周课表')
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
        Column({ space: 3 }) {
          Row({ space: 4 }) {
            Text(this.focusStatusLabel(this.sessions[0]))
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.focusStatusFg(this.sessions[0]))
              .backgroundColor(this.focusStatusBg(this.sessions[0]))
              .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
              .borderRadius(8)
              .maxLines(1)
            Text(`${this.sessions[0].startTime}-${this.sessions[0].endTime}`)
              .fontSize(9.5)
              .fontColor(this.secondaryColor())
              .layoutWeight(1)
              .textAlign(TextAlign.End)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 6 }) {
            Column()
              .width(3.5)
              .height(28)
              .borderRadius(2)
              .backgroundColor(this.sessions[0].accent || this.accentColor())
            Column({ space: 2 }) {
              Text(this.sessions[0].name)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textColor())
                .maxLines(2)
                .lineHeight(14.5)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(this.sessions[0].location || '地点未设置')
                .fontSize(9.5)
                .lineHeight(12)
                .fontColor(this.secondaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 7, right: 7, top: 5, bottom: 5 })
        .borderRadius(12)
        .backgroundColor(this.cardSurface())
        .border({ width: 0.75, color: this.cardBorder() })
        .clip(true)
        .onClick(() => {
          postCardAction(this, {
            action: 'router',
            abilityName: 'EntryAbility',
            params: { target: `schedule:${this.sessions[0].scheduleItemId}` }
          });
        })
      } else {
        List({ space: this.dimension === 3 ? 4 : 8 }) {
          ForEach(this.sessions, (item: WidgetSession) => {
            ListItem() {
              Row({ space: 8 }) {
                Column()
                  .width(3.5)
                  .height(this.dimension === 3 ? 28 : 40)
                  .borderRadius(2)
                  .backgroundColor(item.accent || this.accentColor())

                Column({ space: 1 }) {
                  Text(item.startTime)
                    .fontSize(this.dimension === 3 ? 12 : 13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(item.ongoing ? this.ongoingFg() : this.accentColor())
                    .maxLines(1)
                  Text(item.endTime)
                    .fontSize(this.dimension === 3 ? 9.5 : 10.5)
                    .fontColor(this.secondaryColor())
                    .maxLines(1)
                }
                .width(this.dimension === 3 ? 40 : 44)
                .alignItems(HorizontalAlign.Start)

                Column({ space: 2 }) {
                  Text(item.name)
                    .fontSize(this.dimension === 3 ? 12.5 : 14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.textColor())
                    .maxLines(this.dimension === 3 ? 1 : 2)
                    .lineHeight(this.dimension === 3 ? 15 : 18)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                  Text(this.sessionMeta(item))
                    .fontSize(this.dimension === 3 ? 10 : 10.5)
                    .lineHeight(this.dimension === 3 ? 12.5 : 14)
                    .fontColor(this.secondaryColor())
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (item.ongoing) {
                  Text('进行中')
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.ongoingFg())
                    .backgroundColor(this.ongoingBg())
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(8)
                    .maxLines(1)
                } else if (item.soon && item.status.length > 0) {
                  Text(item.status)
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.soonFg())
                    .backgroundColor(this.soonBg())
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(8)
                    .maxLines(1)
                } else if (this.dimension === 4) {
                  Text('›')
                    .fontSize(16)
                    .fontColor(this.secondaryColor())
                }
              }
              .width('100%')
              .padding(this.dimension === 3
                ? { left: 8, right: 8, top: 4, bottom: 4 }
                : { left: 10, right: 10, top: 8, bottom: 8 })
              .borderRadius(this.dimension === 3 ? 10 : 12)
              .backgroundColor(this.cardSurface())
              .border({ width: 0.75, color: this.cardBorder() })
              .clip(true)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                postCardAction(this, {
                  action: 'router',
                  abilityName: 'EntryAbility',
                  params: { target: `schedule:${item.scheduleItemId}` }
                });
              })
            }
            .width('100%')
          }, (item: WidgetSession) => `${item.id}_${item.status}_${item.accent}_${this.dark}_${this.dimension}`)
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
            params: { target: 'timetable' }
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
  }
}
