import { curves } from '@kit.ArkUI';
import { AppStore } from '../viewmodel/AppStore';
import { ElectricityRoom, WaterBill } from '../model/Utility';
import {
  buildElectricityDailySeries,
  buildElectricityMonthlySeries,
  buildWaterMonthlySeries,
  formatUsageNumber,
  UtilityChartSeries,
  UtilityUsagePoint
} from '../service/UtilityUsageStats';
import { WaterMonthlySummary, WaterService } from '../service/WaterService';
import {
  TodoColors,
  accentFill,
  accentPrimary,
  borderHairline,
  overduePrimary,
  textPrimary,
  textSecondary,
  textTertiary,
  waterFill
} from './Theme';
import {
  cardBg,
  cardBlur,
  cardMaterial,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  softAccentGlassBg,
  subSurfaceBg
} from './Glass';
import { WaterWebView } from './WaterWebView';

@Component
export struct UtilityView {
  @ObjectLink store: AppStore;
  @Prop bottomPadding: number = 82;
  onBack: () => void = () => {};
  @Link waterWebOpen: boolean;

  @State private tab: number = 0;
  @State private accountInput: string = '';
  @State private thresholdInput: string = '';
  @State private selectedRoomVerify: string = '';
  @State private message: string = '';
  @State private wide: boolean = false;
  @State private chartMode: number = 0;
  @State private selectedElecKey: string = '';
  @State private selectedWaterKey: string = '';

  aboutToAppear(): void {
    this.tab = this.store.utilityTab;
    this.accountInput = this.store.settings.electricityAccount;
    this.thresholdInput = `${this.store.settings.electricityLowBalanceThreshold}`;
    this.selectedRoomVerify = this.store.electricityCache.rooms.length > 0
      ? this.store.electricityCache.rooms[0].roomVerify : '';
    const status = this.store.electricityStatus;
    this.message = (status === '本地缓存，点击刷新更新' || status === '输入学号后查询宿舍电费') ? '' : status;
    if (this.store.settings.electricityAccount.trim().length > 0 &&
      this.store.electricityCache.dailyRecords.length === 0 &&
      !this.store.electricityBusy) {
      this.store.refreshElectricity().catch(() => {});
    }
  }

  private dark(): boolean {
    return this.store.isDark();
  }

  private immersive(): boolean {
    return this.store.useImmersiveGlass();
  }

  private textColor(): string {
    return textPrimary(this.dark());
  }

  private secondaryColor(): string {
    return textSecondary(this.dark());
  }

  private tertiaryColor(): string {
    return textTertiary(this.dark());
  }

  private accentColor(): string {
    return accentPrimary(this.dark());
  }

  private accentSoftColor(): string {
    return softAccentGlassBg(this.dark(), this.immersive());
  }

  private waterColor(): string {
    return this.dark() ? TodoColors.waterDark : TodoColors.water;
  }

  private waterSoftColor(): string {
    return this.dark() ? TodoColors.waterSoftDark : TodoColors.waterSoft;
  }

  private surfaceSubColor(): string {
    return subSurfaceBg(this.dark(), this.immersive());
  }

  private cardBorderColor(): string {
    return borderHairline(this.dark());
  }

  private warningBackgroundColor(): string {
    return this.dark() ? TodoColors.warningBackgroundDark : TodoColors.warningBackground;
  }

  private warningBorderColor(): string {
    return this.dark() ? TodoColors.warningBorderDark : TodoColors.warningBorder;
  }

  private overdueColor(): string {
    return overduePrimary(this.dark());
  }

  private overdueSoftColor(): string {
    return this.dark() ? TodoColors.overdueSoftDark : TodoColors.overdueSoft;
  }

  private emptyBarColor(): string {
    return this.store.isDark() ? '#3A3F4B' : '#E2E5EB';
  }

  private isErrorMessage(): boolean {
    return this.message.indexOf('失败') >= 0 || this.message.indexOf('请先') >= 0;
  }

  private selectedRoom(): ElectricityRoom | null {
    const selected = this.store.electricityCache.rooms.find((room: ElectricityRoom): boolean =>
      room.roomVerify === this.selectedRoomVerify);
    return selected ?? (this.store.electricityCache.rooms.length > 0 ? this.store.electricityCache.rooms[0] : null);
  }

  private isLowBalance(): boolean {
    const room = this.selectedRoom();
    if (!room) return false;
    return room.odd < this.store.settings.electricityLowBalanceThreshold;
  }

  private lowBalanceText(): string {
    const room = this.selectedRoom();
    if (!room) return '';
    return `剩余 ${room.odd.toFixed(1)} 度，低于 ${this.store.settings.electricityLowBalanceThreshold} 度预警线`;
  }

  private electricitySeries(): UtilityChartSeries {
    const room = this.selectedRoom();
    const roomVerify = room ? room.roomVerify : '';
    const now = Date.now();
    return this.chartMode === 0
      ? buildElectricityDailySeries(
          this.store.electricityCache.usageHistory,
          roomVerify,
          now,
          this.store.electricityCache.dailyRecords,
          this.store.electricityCache.rooms,
          this.store.electricityCache.syncedAt
        )
      : buildElectricityMonthlySeries(
          this.store.electricityCache.usageHistory,
          roomVerify,
          now,
          this.store.electricityCache.dailyRecords,
          this.store.electricityCache.rooms,
          this.store.electricityCache.syncedAt
        );
  }

  private waterSeries(): UtilityChartSeries {
    return buildWaterMonthlySeries(
      this.store.waterCache.latestBills,
      this.store.waterCache.historyBills,
      Date.now()
    );
  }

  private parseThresholdInput(): number {
    const trimmed = this.thresholdInput.trim();
    if (trimmed.length === 0) {
      return this.store.settings.electricityLowBalanceThreshold;
    }
    const parsed = Number(trimmed);
    if (!Number.isFinite(parsed)) {
      return this.store.settings.electricityLowBalanceThreshold;
    }
    return Math.max(0, Math.min(100000, parsed));
  }

  private saveAccount(): void {
    const threshold = this.parseThresholdInput();
    this.thresholdInput = `${threshold}`;
    this.store.saveElectricitySettings(
      this.accountInput,
      threshold,
      this.store.settings.notifyElectricityLowBalance
    ).then((result: string): void => {
      if (result.length > 0) {
        this.message = result;
      } else {
        this.message = '';
        this.store.showToast('学号已保存');
      }
    }).catch((error: Error): void => {
      this.message = `保存配置失败：${error.message}`;
    });
  }

  private refresh(): void {
    const threshold = this.parseThresholdInput();
    this.thresholdInput = `${threshold}`;
    this.store.saveElectricitySettings(
      this.accountInput,
      threshold,
      this.store.settings.notifyElectricityLowBalance
    ).then((result: string): void => {
      if (result.length > 0) {
        this.message = result;
        return;
      }
      this.store.refreshElectricity().then((status: string): void => {
        const selected = this.selectedRoom();
        this.selectedRoomVerify = selected ? selected.roomVerify : '';
        this.selectedElecKey = '';
        if (status.indexOf('失败') < 0 && status.indexOf('请先') < 0) {
          this.message = '';
          this.store.showToast(status.length > 0 ? status : '电费数据已刷新');
        } else {
          this.message = status;
        }
      }).catch((error: Error): void => {
        this.message = `电费刷新失败：${error.message}`;
      });
    }).catch((error: Error): void => {
      this.message = `保存配置失败：${error.message}`;
    });
  }

  private adjustThreshold(delta: number): void {
    const current = this.parseThresholdInput();
    const next = Math.max(0, Math.min(100000, current + delta));
    this.thresholdInput = `${next}`;
    this.store.saveElectricitySettings(
      this.accountInput,
      next,
      this.store.settings.notifyElectricityLowBalance
    ).then((result: string): void => {
      if (result.length > 0) {
        this.message = result;
      }
    }).catch((error: Error): void => {
      this.message = `更新阈值失败：${error.message}`;
    });
  }

  private setLowBalanceNotification(value: boolean): void {
    const threshold = this.parseThresholdInput();
    this.thresholdInput = `${threshold}`;
    this.store.saveElectricitySettings(this.accountInput, threshold, value)
      .then((result: string): void => {
        if (result.length > 0) {
          this.message = result;
        }
      })
      .catch((error: Error): void => {
        this.message = `更新低电量通知失败：${error.message}`;
      });
  }

  private setShowWaterHistory(value: boolean): void {
    this.store.setShowWaterHistory(value)
      .then((result: string): void => {
        if (result.length > 0) {
          this.message = result;
        }
      })
      .catch((error: Error): void => {
        this.message = `更新往期水费开关失败：${error.message}`;
      });
  }

  private setWaterBillNotification(value: boolean): void {
    this.store.setWaterBillNotification(value)
      .then((result: string): void => {
        if (result.length > 0) {
          this.message = result;
        }
      })
      .catch((error: Error): void => {
        this.message = `更新水费推送开关失败：${error.message}`;
      });
  }

  private waterFeeTotal(list: WaterBill[]): number {
    return list.reduce((sum: number, item: WaterBill): number => sum + item.fee, 0);
  }

  private waterUsageTotal(list: WaterBill[]): number {
    return list.reduce((sum: number, item: WaterBill): number => sum + item.usage, 0);
  }

  private waterRoom(): string {
    return this.store.waterCache.latestBills.length > 0 &&
      this.store.waterCache.latestBills[0].roomNumber.trim().length > 0
      ? `房间 ${this.store.waterCache.latestBills[0].roomNumber}`
      : '房间未注明';
  }

  private updateText(timestamp: number): string {
    if (timestamp <= 0) return '尚未更新';
    const date = new Date(timestamp);
    return `更新于 ${date.getMonth() + 1}-${date.getDate()} ${date.getHours().toString().padStart(2, '0')}:` +
      `${date.getMinutes().toString().padStart(2, '0')}`;
  }

  private shortTimeText(timestamp: number): string {
    if (timestamp <= 0) return '';
    const date = new Date(timestamp);
    return `${date.getMonth() + 1}-${date.getDate()} ${date.getHours().toString().padStart(2, '0')}:` +
      `${date.getMinutes().toString().padStart(2, '0')}`;
  }

  private switchChartMode(mode: number): void {
    if (this.chartMode === mode) return;
    this.chartMode = mode;
    this.selectedElecKey = '';
  }

  private isPointSelected(isWater: boolean, key: string): boolean {
    return isWater ? this.selectedWaterKey === key : this.selectedElecKey === key;
  }

  private togglePointSelection(isWater: boolean, key: string): void {
    if (isWater) {
      this.selectedWaterKey = this.selectedWaterKey === key ? '' : key;
    } else {
      this.selectedElecKey = this.selectedElecKey === key ? '' : key;
    }
  }

  private selectedTipPoint(isWater: boolean, series: UtilityChartSeries): UtilityUsagePoint | null {
    const key = isWater ? this.selectedWaterKey : this.selectedElecKey;
    if (key.length === 0) return null;
    for (const point of series.points) {
      if (point.key === key) return point;
    }
    return null;
  }

  private selectedTipText(isWater: boolean, series: UtilityChartSeries): string {
    const point = this.selectedTipPoint(isWater, series);
    return point ? point.tipText : '';
  }

  private pointForEachKey(isWater: boolean, point: UtilityUsagePoint): string {
    const selected = this.isPointSelected(isWater, point.key) ? 1 : 0;
    const modeTag = isWater ? 1 : this.chartMode;
    return `${modeTag}-${point.key}-${point.valueText}-${point.isPeak ? 1 : 0}-${selected}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`;
  }

  private barBackgroundColor(point: UtilityUsagePoint, isWater: boolean): string {
    if (!point.hasValue) return this.emptyBarColor();
    if (point.isPeak || this.isPointSelected(isWater, point.key)) {
      return isWater ? this.waterColor() : this.accentColor();
    }
    return isWater ? this.waterSoftColor() : this.accentSoftColor();
  }

  private barBorderColor(point: UtilityUsagePoint, isWater: boolean): string {
    if (!point.hasValue) return '#00000000';
    return isWater ? this.waterColor() : this.accentColor();
  }

  private barValueColor(point: UtilityUsagePoint, isWater: boolean): string {
    if (!point.hasValue) return this.tertiaryColor();
    if (point.isPeak || this.isPointSelected(isWater, point.key)) {
      return isWater ? this.waterColor() : this.accentColor();
    }
    return this.secondaryColor();
  }

  private barLabelColor(point: UtilityUsagePoint, isWater: boolean): string {
    if (this.isPointSelected(isWater, point.key)) {
      return isWater ? this.waterColor() : this.accentColor();
    }
    return this.tertiaryColor();
  }

  @Builder
  waterBillRow(bill: WaterBill) {
    Column({ space: 3 }) {
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(bill.waterType.indexOf('热') >= 0
              ? (this.dark() ? '#F28E49' : '#B84A0A')
              : this.waterColor())
          Text(bill.waterType)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Text(`${formatUsageNumber(bill.usage)} m³`)
          .fontSize(12)
          .fontColor(this.secondaryColor())
        Text(`¥ ${WaterService.round2(bill.fee).toFixed(2)}`)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.waterColor())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Text(`${bill.startDate} – ${bill.endDate}`)
          .fontSize(10.5)
          .fontColor(this.tertiaryColor())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`人均 ¥ ${WaterService.perPersonFee(bill.fee).toFixed(2)}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.waterColor())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 7, bottom: 7 })
    .backgroundColor(this.surfaceSubColor())
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  waterMonthRow(group: WaterMonthlySummary) {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text(group.monthLabel)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
          .maxLines(1)
        Text(`${group.totalUsage} m³`)
          .fontSize(11.5)
          .fontColor(this.secondaryColor())
        Text(`¥ ${group.totalFee.toFixed(2)}`)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.waterColor())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Text(group.detailText)
          .fontSize(10.5)
          .fontColor(this.tertiaryColor())
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`人均 ¥ ${group.perPersonFee.toFixed(2)}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.waterColor())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.surfaceSubColor())
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  electricityHeroCard() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.bolt'))
            .fontSize(15)
            .fontColor([this.accentColor()])
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .backgroundColor(this.accentSoftColor())
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 2 }) {
          Text('电费')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          if (this.selectedRoom()) {
            Text((this.selectedRoom() as ElectricityRoom).roomName)
              .fontSize(11)
              .fontColor(this.tertiaryColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.selectedRoom()) {
          Text((this.selectedRoom() as ElectricityRoom).statusText())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor((this.selectedRoom() as ElectricityRoom).status === 1
              ? this.accentColor() : this.overdueColor())
            .backgroundColor((this.selectedRoom() as ElectricityRoom).status === 1
              ? this.accentSoftColor() : this.overdueSoftColor())
            .borderRadius(12)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.selectedRoom()) {
        Row({ space: 6 }) {
          Text((this.selectedRoom() as ElectricityRoom).odd.toFixed(2))
            .fontSize(38)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isLowBalance() ? this.overdueColor() : this.accentColor())
          Text('度')
            .fontSize(14)
            .fontColor(this.secondaryColor())
            .padding({ bottom: 6 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        Text(`累计 ${(this.selectedRoom() as ElectricityRoom).use.toFixed(2)} 度 · ${this.updateText(this.store.electricityCache.syncedAt)}`)
          .fontSize(11.5)
          .fontColor(this.tertiaryColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.store.electricityCache.rooms.length > 1) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.store.electricityCache.rooms, (room: ElectricityRoom) => {
                Row({ space: 6 }) {
                  Text(room.roomName)
                    .fontSize(11)
                    .fontWeight(this.selectedRoom()?.roomVerify === room.roomVerify
                      ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.selectedRoom()?.roomVerify === room.roomVerify
                      ? this.accentColor() : this.textColor())
                    .maxLines(1)
                    .constraintSize({ maxWidth: 160 })
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${room.odd.toFixed(1)}度`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.selectedRoom()?.roomVerify === room.roomVerify
                      ? this.accentColor() : this.secondaryColor())
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.selectedRoom()?.roomVerify === room.roomVerify
                  ? softAccentGlassBg(this.dark(), this.immersive())
                  : controlBg(this.dark(), this.immersive()))
                .borderWidth(this.selectedRoom()?.roomVerify === room.roomVerify
                  ? 1 : (this.immersive() ? 0.75 : 1))
                .borderColor(this.selectedRoom()?.roomVerify === room.roomVerify
                  ? this.accentColor()
                  : (this.immersive() ? glassHighlightColor(this.dark(), true) : this.cardBorderColor()))
                .borderRadius(14)
                .onClick(() => {
                  this.selectedRoomVerify = room.roomVerify;
                  this.selectedElecKey = '';
                })
              }, (room: ElectricityRoom) =>
                `${room.roomVerify}-${room.odd.toFixed(2)}-${room.status}-` +
                `${this.selectedRoom()?.roomVerify === room.roomVerify ? 1 : 0}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
      } else {
        Row({ space: 10 }) {
          Text('请先配置学号')
            .fontSize(12)
            .fontColor(this.secondaryColor())
            .lineHeight(18)
            .layoutWeight(1)
          Button('去配置', { type: ButtonType.Capsule })
            .height(34)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .padding({ left: 14, right: 14 })
            .onClick(() => this.tab = 1)
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.surfaceSubColor())
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  waterHeroCard() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Column() {
          Column()
            .width(13)
            .height(13)
            .backgroundColor(this.waterColor())
            .borderRadius({ topLeft: 2, topRight: 10, bottomLeft: 10, bottomRight: 10 })
            .rotate({ angle: 45 })
            .margin({ top: 2 })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .backgroundColor(this.waterSoftColor())
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 2 }) {
          Text('水费')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(this.store.waterCache.latestBills.length > 0
            ? `${this.waterRoom()} · ${this.store.waterCache.latestBills.length} 条`
            : '本学期')
            .fontSize(11)
            .fontColor(this.tertiaryColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('查询', { type: ButtonType.Capsule })
          .height(34)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.immersive() ? this.waterColor() : Color.White)
          .backgroundColor(this.immersive() ? softAccentGlassBg(this.dark(), true) : waterFill(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .padding({ left: 14, right: 14 })
          .onClick(() => this.waterWebOpen = true)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.store.waterCache.latestBills.length > 0) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(`¥ ${WaterService.round2(this.waterFeeTotal(this.store.waterCache.latestBills)).toFixed(2)}`)
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.waterColor())
            Blank()
            if (this.store.waterCache.syncedAt > 0) {
              Text(this.shortTimeText(this.store.waterCache.syncedAt))
                .fontSize(11)
                .fontColor(this.tertiaryColor())
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)

          Row({ space: 6 }) {
            Text(`4人均摊 · 人均 ¥ ${WaterService.perPersonFee(this.waterFeeTotal(this.store.waterCache.latestBills)).toFixed(2)}`)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.waterColor())
            Text(`· 共 ${formatUsageNumber(WaterService.round2(this.waterUsageTotal(this.store.waterCache.latestBills)))} m³`)
              .fontSize(12)
              .fontColor(this.secondaryColor())
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.store.waterCache.latestBills, (bill: WaterBill) => {
              this.waterBillRow(bill)
            }, (bill: WaterBill) =>
              `cur-${bill.sequence}-${bill.waterType}-${bill.startDate}-${bill.endDate}-${bill.fee}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 192 })
        .scrollBar(BarState.Auto)
        .nestedScroll({
          scrollForward: NestedScrollMode.PARENT_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
      } else {
        Row({ space: 10 }) {
          Text(this.store.waterCache.historyBills.length > 0
            ? '本学期暂无新账单'
            : '暂无水费记录')
            .fontSize(12)
            .fontColor(this.secondaryColor())
            .lineHeight(18)
            .layoutWeight(1)
          if (this.store.waterCache.historyBills.length > 0 && !this.store.settings.showWaterHistory) {
            Button('查看往期', { type: ButtonType.Capsule })
              .height(32)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.accentColor())
              .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
              .borderWidth(this.immersive() ? 0.75 : 0)
              .borderColor(glassHighlightColor(this.dark(), this.immersive()))
              .padding({ left: 12, right: 12 })
              .onClick(() => this.setShowWaterHistory(true))
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.surfaceSubColor())
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  chartModeToggle() {
    Row({ space: 3 }) {
      Button('近7日', { type: ButtonType.Capsule })
        .height(28)
        .fontSize(11.5)
        .fontWeight(this.chartMode === 0 ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.chartMode === 0 ? this.accentColor() : this.secondaryColor())
        .backgroundColor(this.chartMode === 0
          ? (this.store.isDark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
        .borderWidth(this.chartMode === 0 && this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .padding({ left: 12, right: 12 })
        .onClick(() => this.switchChartMode(0))

      Button('近6月', { type: ButtonType.Capsule })
        .height(28)
        .fontSize(11.5)
        .fontWeight(this.chartMode === 1 ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.chartMode === 1 ? this.accentColor() : this.secondaryColor())
        .backgroundColor(this.chartMode === 1
          ? (this.store.isDark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
        .borderWidth(this.chartMode === 1 && this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .padding({ left: 12, right: 12 })
        .onClick(() => this.switchChartMode(1))
    }
    .padding(3)
    .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(18)
  }

  @Builder
  usageBarChartCard(title: string, series: UtilityChartSeries, isWater: boolean) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(title)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text(series.summary)
            .fontSize(11)
            .fontColor(this.secondaryColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (!isWater) {
          this.chartModeToggle()
        } else {
          Row({ space: 5 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(this.waterColor())
            Text('峰值')
              .fontSize(10.5)
              .fontColor(this.tertiaryColor())
          }
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (this.selectedTipPoint(isWater, series) !== null) {
        Row({ space: 8 }) {
          Text(this.selectedTipText(isWater, series))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(isWater ? this.waterColor() : this.accentColor())
            .layoutWeight(1)
            .maxLines(2)
          Text('×')
            .fontSize(14)
            .fontColor(isWater ? this.waterColor() : this.accentColor())
            .padding({ left: 6, right: 4 })
            .onClick(() => {
              if (isWater) {
                this.selectedWaterKey = '';
              } else {
                this.selectedElecKey = '';
              }
            })
        }
        .width('100%')
        .padding({ left: 10, right: 8, top: 6, bottom: 6 })
        .backgroundColor(isWater ? this.waterSoftColor() : this.accentSoftColor())
        .borderRadius(8)
        .alignItems(VerticalAlign.Center)
      }

      Stack({ alignContent: Alignment.TopStart }) {
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(this.cardBorderColor())
          .opacity(0.45)
          .margin({ top: 22 })
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(this.cardBorderColor())
          .opacity(0.45)
          .margin({ top: 78 })
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(this.cardBorderColor())
          .opacity(0.9)
          .margin({ top: 138 })

        Row({ space: 4 }) {
          ForEach(series.points, (point: UtilityUsagePoint) => {
            Column() {
              Row() {
                Text(point.valueText)
                  .fontSize(10)
                  .fontWeight(point.isPeak || this.isPointSelected(isWater, point.key)
                    ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.barValueColor(point, isWater))
                  .maxLines(1)
                  .margin({ bottom: 3 })
              }
              .width('100%')
              .height(22)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Bottom)

              Column() {
                Column()
                  .width('64%')
                  .constraintSize({ maxWidth: 28, minWidth: 10 })
                  .height(point.barHeight)
                  .backgroundColor(this.barBackgroundColor(point, isWater))
                  .borderWidth(point.hasValue ? 1 : 0)
                  .borderColor(this.barBorderColor(point, isWater))
                  .borderRadius(point.hasValue
                    ? { topLeft: 5, topRight: 5, bottomLeft: 2, bottomRight: 2 }
                    : 2)
                  .animation({ curve: curves.springMotion(0.35, 0.88) })
              }
              .width('100%')
              .height(116)
              .justifyContent(FlexAlign.End)
              .alignItems(HorizontalAlign.Center)

              Row() {
                Text(point.label)
                  .fontSize(10)
                  .fontWeight(this.isPointSelected(isWater, point.key)
                    ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.barLabelColor(point, isWater))
                  .maxLines(1)
              }
              .width('100%')
              .height(24)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
            }
            .layoutWeight(1)
            .height(162)
            .onClick(() => this.togglePointSelection(isWater, point.key))
          }, (point: UtilityUsagePoint) => this.pointForEachKey(isWater, point))
        }
        .width('100%')
        .height(162)
      }
      .width('100%')
      .height(162)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.surfaceSubColor())
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  usageStatisticsCard() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Row({ space: 2.5 }) {
          Column().width(3.5).height(12).borderRadius(1.5).backgroundColor(this.accentColor())
          Column().width(3.5).height(18).borderRadius(1.5).backgroundColor(this.accentColor())
          Column().width(3.5).height(14).borderRadius(1.5).backgroundColor(this.accentColor())
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .backgroundColor(this.accentSoftColor())
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Bottom)
        .padding({ bottom: 7 })

        Text('用量趋势')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.wide) {
        Row({ space: 12 }) {
          Column() {
            this.usageBarChartCard('用电（度）', this.electricitySeries(), false)
          }
          .layoutWeight(1)
          Column() {
            this.usageBarChartCard('用水量（m³ · 仅按月）', this.waterSeries(), true)
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        Column({ space: 12 }) {
          this.usageBarChartCard('用电（度）', this.electricitySeries(), false)
          this.usageBarChartCard('用水量（m³ · 仅按月）', this.waterSeries(), true)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  historyWaterCard() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Text('往期水费')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Text(`${WaterService.groupByMonth(this.store.waterCache.historyBills).length} 个月`)
          .fontSize(11.5)
          .fontColor(this.tertiaryColor())
      }
      .width('100%')

      Scroll() {
        Column({ space: 6 }) {
          ForEach(WaterService.groupByMonth(this.store.waterCache.historyBills), (group: WaterMonthlySummary) => {
            this.waterMonthRow(group)
          }, (group: WaterMonthlySummary) =>
            `hist-m-${group.monthKey}-${group.totalFee}-${group.totalUsage}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: 260 })
      .scrollBar(BarState.Auto)
      .nestedScroll({
        scrollForward: NestedScrollMode.PARENT_FIRST,
        scrollBackward: NestedScrollMode.SELF_FIRST
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(cardBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
    .borderWidth(this.immersive() ? 0.75 : 0)
    .borderColor(glassHighlightColor(this.dark(), this.immersive()))
    .borderRadius(20)
    .systemMaterial(cardMaterial(this.dark(), this.immersive()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  overviewContent() {
    Column({ space: 14 }) {
      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11.5)
          .fontColor(this.isErrorMessage() ? this.overdueColor() : this.tertiaryColor())
          .lineHeight(17)
          .width('100%')
      }

      if (this.wide) {
        Row({ space: 14 }) {
          Column() {
            this.electricityHeroCard()
          }
          .layoutWeight(1)
          Column() {
            this.waterHeroCard()
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        Column({ space: 14 }) {
          this.electricityHeroCard()
          this.waterHeroCard()
        }
        .width('100%')
      }

      this.usageStatisticsCard()

      if (this.store.settings.showWaterHistory && this.store.waterCache.historyBills.length > 0) {
        this.historyWaterCard()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  configurationContent() {
    Column({ space: 12 }) {
      Column({ space: 12 }) {
        Text('电费')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')

        Row({ space: 8 }) {
          TextInput({ text: this.accountInput, placeholder: '完美校园学号' })
            .layoutWeight(1)
            .height(40)
            .fontSize(13)
            .fontColor(this.textColor())
            .placeholderColor(this.tertiaryColor())
            .backgroundColor(this.surfaceSubColor())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(16)
            .onChange((value: string) => this.accountInput = value)
            .onSubmit(() => this.saveAccount())
          Button('保存', { type: ButtonType.Capsule })
            .height(40)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.dark()))
            .padding({ left: 16, right: 16 })
            .onClick(() => this.saveAccount())
        }
        .width('100%')

        if (this.store.electricityCache.rooms.length > 0) {
          Column({ space: 8 }) {
            Text(`绑定宿舍（${this.store.electricityCache.rooms.length}）`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.secondaryColor())

            ForEach(this.store.electricityCache.rooms, (room: ElectricityRoom) => {
              Row({ space: 10 }) {
                Text(room.roomName)
                  .fontSize(12)
                  .fontColor(this.selectedRoom()?.roomVerify === room.roomVerify
                    ? this.accentColor() : this.textColor())
                  .maxLines(2)
                  .layoutWeight(1)
                Text(`${room.odd.toFixed(2)} 度`)
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.accentColor())
                Text(room.statusText())
                  .fontSize(10.5)
                  .fontColor(room.status === 1 ? this.accentColor() : this.overdueColor())
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .backgroundColor(this.selectedRoom()?.roomVerify === room.roomVerify
                ? softAccentGlassBg(this.dark(), this.immersive()) : this.surfaceSubColor())
              .borderWidth(this.selectedRoom()?.roomVerify === room.roomVerify
                ? 1 : (this.immersive() ? 0.75 : 1))
              .borderColor(this.selectedRoom()?.roomVerify === room.roomVerify
                ? this.accentColor()
                : (this.immersive() ? glassHighlightColor(this.dark(), true) : this.cardBorderColor()))
              .borderRadius(14)
              .onClick(() => {
                this.selectedRoomVerify = room.roomVerify;
                this.selectedElecKey = '';
              })
            }, (room: ElectricityRoom) =>
              `${room.roomVerify}-${room.odd.toFixed(2)}-${room.status}-` +
              `${this.selectedRoom()?.roomVerify === room.roomVerify ? 1 : 0}-${this.dark() ? 1 : 0}-${this.immersive() ? 1 : 0}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }

        Row({ space: 8 }) {
          Text('低电量阈值')
            .fontSize(12.5)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Button('−', { type: ButtonType.Circle })
            .width(34)
            .height(34)
            .fontSize(17)
            .fontColor(this.accentColor())
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.adjustThreshold(-1))
          TextInput({ text: this.thresholdInput })
            .width(64)
            .height(34)
            .fontSize(13)
            .fontColor(this.textColor())
            .textAlign(TextAlign.Center)
            .type(InputType.Number)
            .backgroundColor(this.surfaceSubColor())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(16)
            .onChange((value: string) => this.thresholdInput = value)
            .onSubmit(() => this.saveAccount())
          Button('+', { type: ButtonType.Circle })
            .width(34)
            .height(34)
            .fontSize(16)
            .fontColor(this.accentColor())
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.adjustThreshold(1))
          Text('度')
            .fontSize(12)
            .fontColor(this.tertiaryColor())
        }
        .width('100%')

        Row() {
          Text('低电量提醒')
            .fontSize(12.5)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.notifyElectricityLowBalance })
            .width(42)
            .height(24)
            .onChange((value: boolean) => this.setLowBalanceNotification(value))
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .systemMaterial(cardMaterial(this.dark(), this.immersive()))
      .alignItems(HorizontalAlign.Start)

      Column({ space: 12 }) {
        Text('水费')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')

        Row() {
          Text('显示往期水费')
            .fontSize(12.5)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.showWaterHistory })
            .width(42)
            .height(24)
            .onChange((value: boolean) => this.setShowWaterHistory(value))
        }
        .width('100%')

        Row() {
          Text('新账单推送')
            .fontSize(12.5)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.store.settings.notifyWaterBill })
            .width(42)
            .height(24)
            .onChange((value: boolean) => this.setWaterBillNotification(value))
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
      .borderWidth(this.immersive() ? 0.75 : 0)
      .borderColor(glassHighlightColor(this.dark(), this.immersive()))
      .borderRadius(20)
      .systemMaterial(cardMaterial(this.dark(), this.immersive()))
      .alignItems(HorizontalAlign.Start)

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(11.5)
          .fontColor(this.isErrorMessage() ? this.overdueColor() : this.tertiaryColor())
          .lineHeight(17)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack() {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(17)
              .fontColor([this.textColor()])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('返回')
          .onClick(() => this.onBack())

          Text('水电费')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(17)
              .fontColor([this.textColor()])
          }
          .width(36)
          .height(36)
          .backgroundColor(controlBg(this.dark(), this.immersive()))
          .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
          .borderWidth(this.immersive() ? 0.75 : 0)
          .borderColor(glassHighlightColor(this.dark(), this.immersive()))
          .accessibilityText('全站搜索')
          .accessibilityDescription('全站搜索')
          .onClick(() => this.store.beginGlobalSearch(''))

          if (this.tab === 0) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .fontSize(13)
                  .fontColor([this.accentColor()])
                Text(this.store.electricityBusy ? '刷新中' : '刷新')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.accentColor())
              }
            }
            .height(36)
            .padding({ left: 14, right: 14 })
            .backgroundColor(softAccentGlassBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .enabled(!this.store.electricityBusy)
            .onClick(() => this.refresh())
          }
        }
        .width('100%')
        .padding({ left: 10, right: 16, top: 12, bottom: 10 })

        Row({ space: 4 }) {
          Button('概览', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.tab === 0 ? this.accentColor() : this.textColor())
            .backgroundColor(this.tab === 0 ? (this.dark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
            .borderWidth(this.tab === 0 && this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.tab = 0)
          Button('配置', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontWeight(this.tab === 1 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.tab === 1 ? this.accentColor() : this.textColor())
            .backgroundColor(this.tab === 1 ? (this.dark() ? '#343B49' : '#FFFFFF') : Color.Transparent)
            .borderWidth(this.tab === 1 && this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .onClick(() => this.tab = 1)
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(4)
        .margin({ left: 16, right: 16, bottom: 12 })
        .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)

        Scroll() {
          Column() {
            if (this.tab === 1) {
              this.configurationContent()
            } else {
              this.overviewContent()
            }
          }
          .width('100%')
          .padding({
            left: this.wide ? 22 : 16,
            right: this.wide ? 22 : 16,
            bottom: Math.max(96, this.bottomPadding + 16)
          })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
      }
      .width('100%')
      .height('100%')

      if (this.waterWebOpen) {
        WaterWebView({
          store: this.store,
          bottomPadding: this.bottomPadding,
          onClose: () => this.waterWebOpen = false
        })
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_: Area, area: Area) => {
      const width = Number(area.width);
      this.wide = width >= 720;
    })
  }
}
