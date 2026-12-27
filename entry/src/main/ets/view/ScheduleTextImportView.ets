import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppStore } from '../viewmodel/AppStore';
import { accentFill, accentPrimary, overduePrimary, textPrimary, textSecondary, textTertiary } from './Theme';
import {
  cardBg,
  cardBlur,
  controlBg,
  glassBlurOptions,
  glassHighlightColor,
  sheetBg,
  sheetBlur,
  subSurfaceBg
} from './Glass';

const MAX_SCHEDULE_TEXT_BYTES: number = 2 * 1024 * 1024;

@Component
export struct ScheduleTextImportView {
  @ObjectLink store: AppStore;
  onClose: () => void = () => {};
  @State private text: string = '';
  @State private message: string = '';
  @State private busy: boolean = false;
  private closeTimer: number = -1;
  private disposed: boolean = false;

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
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

  private async readSelectedFile(uri: string): Promise<string> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
    try {
      const stat = await fs.stat(file.fd);
      if (stat.size <= 0 || stat.size > MAX_SCHEDULE_TEXT_BYTES) {
        throw new Error('文件为空或超过 2 MB 限制');
      }
      const size = stat.size;
      const result = new Uint8Array(size);
      let total = 0;
      while (total < size) {
        const chunkSize = Math.min(262144, size - total);
        const buffer = new ArrayBuffer(chunkSize);
        const readLen = await fs.read(file.fd, buffer, { length: chunkSize });
        if (readLen <= 0) {
          break;
        }
        result.set(new Uint8Array(buffer, 0, readLen), total);
        total += readLen;
      }
      return util.TextDecoder.create('utf-8').decodeToString(result.subarray(0, total));
    } finally {
      try {
        await fs.close(file);
      } catch (_) {
      }
    }
  }

  private chooseFile(): void {
    const context = getContext(this);
    const pickerInstance = new picker.DocumentViewPicker(context);
    pickerInstance.select({
      maxSelectNumber: 1,
      fileSuffixFilters: ['.wakeup_schedule', '.ics', '.csv', '.tsv', '.txt']
    }).then(async (files: string[]): Promise<void> => {
      if (files.length === 0 || this.disposed) {
        return;
      }
      const content = await this.readSelectedFile(files[0]);
      if (this.disposed) {
        return;
      }
      this.text = content;
      this.message = '文件已读取，请确认内容后导入';
    }).catch((error: Error) => {
      if (this.disposed) {
        return;
      }
      this.message = `读取文件失败：${error.message}`;
    });
  }

  private exportIcs(): void {
    if (this.busy) {
      return;
    }
    const content = this.store.exportScheduleIcs();
    if (content.trim().length === 0) {
      this.message = '当前没有可导出的课程';
      return;
    }
    this.busy = true;
    const context = getContext(this) as common.UIAbilityContext;
    const pickerInstance = new picker.DocumentViewPicker(context);
    const now = new Date();
    const stamp = `${now.getFullYear()}${(now.getMonth() + 1).toString().padStart(2, '0')}${now.getDate().toString().padStart(2, '0')}`;
    pickerInstance.save({
      newFileNames: [`UniversityTodos-schedule-${stamp}.ics`],
      fileSuffixChoices: ['日历文件|.ics']
    }).then(async (targets: string[]): Promise<void> => {
      if (this.disposed) {
        return;
      }
      if (targets.length === 0) {
        this.message = '已取消导出';
        return;
      }
      const file = await fs.open(targets[0], fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        const encoded = new util.TextEncoder().encodeInto(content);
        await fs.write(file.fd, encoded.buffer);
      } finally {
        try {
          await fs.close(file);
        } catch (_) {
        }
      }
      if (!this.disposed) {
        this.message = '已导出 ICS 日历课表';
      }
    }).catch((error: Error) => {
      if (!this.disposed) {
        this.message = `导出 ICS 失败：${error.message}`;
      }
    }).finally(() => {
      if (!this.disposed) {
        this.busy = false;
      }
    });
  }

  private exportCsv(): void {
    if (this.busy) {
      return;
    }
    const content = this.store.exportScheduleCsv();
    if (content.trim().length === 0) {
      this.message = '当前没有可导出的课程';
      return;
    }
    this.busy = true;
    const context = getContext(this) as common.UIAbilityContext;
    const pickerInstance = new picker.DocumentViewPicker(context);
    const now = new Date();
    const stamp = `${now.getFullYear()}${(now.getMonth() + 1).toString().padStart(2, '0')}${now.getDate().toString().padStart(2, '0')}`;
    pickerInstance.save({
      newFileNames: [`UniversityTodos-schedule-${stamp}.csv`],
      fileSuffixChoices: ['CSV 课表|.csv']
    }).then(async (targets: string[]): Promise<void> => {
      if (this.disposed) {
        return;
      }
      if (targets.length === 0) {
        this.message = '已取消导出';
        return;
      }
      const file = await fs.open(targets[0], fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        const encoded = new util.TextEncoder().encodeInto('\uFEFF' + content);
        await fs.write(file.fd, encoded.buffer);
      } finally {
        try {
          await fs.close(file);
        } catch (_) {
        }
      }
      if (!this.disposed) {
        this.message = '已导出 CSV 课表';
      }
    }).catch((error: Error) => {
      if (!this.disposed) {
        this.message = `导出 CSV 失败：${error.message}`;
      }
    }).finally(() => {
      if (!this.disposed) {
        this.busy = false;
      }
    });
  }

  private importText(): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.message = '正在校验并合并课程…';
    this.store.importScheduleText(this.text).then((result: string) => {
      if (this.disposed) {
        return;
      }
      this.busy = false;
      this.message = result;
      if (result.startsWith('导入完成')) {
        this.closeTimer = setTimeout(() => {
          if (!this.disposed) {
            this.onClose();
          }
        }, 500);
      }
    }).catch((error: Error) => {
      if (this.disposed) {
        return;
      }
      this.busy = false;
      this.message = `导入失败：${error.message}`;
    });
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(17)
            .fontColor([this.textColor()])
        }
        .width(36)
        .height(36)
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .backgroundColor(controlBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .accessibilityText('返回')
        .onClick(() => this.onClose())
        Text('文本导入课表')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 8, right: 14, top: 10, bottom: 8 })
      .backgroundColor(cardBg(this.dark(), this.immersive()))
      .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))

      Column({ space: 12 }) {
        Column() {
          Text('支持 WakeUp（.wakeup_schedule / 7 列 CSV）、iCalendar（.ics）与智能表头/11 列 CSV/TSV 导入导出')
            .fontSize(11.5)
            .fontColor(textSecondary(this.dark()))
            .lineHeight(18)
            .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor(cardBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)

        Column() {
          TextArea({ text: this.text, placeholder: '课程名,教师,地点,周三,1,2,1,16,每周,8:00,9:40' })
            .width('100%')
            .height('100%')
            .fontSize(12)
            .fontColor(this.textColor())
            .placeholderColor(textTertiary(this.dark()))
            .backgroundColor(Color.Transparent)
            .padding(14)
            .onChange((value: string) => this.text = value)
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
        .borderWidth(this.immersive() ? 0.75 : 0)
        .borderColor(glassHighlightColor(this.dark(), this.immersive()))
        .borderRadius(20)

        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(11)
            .fontColor(this.message.indexOf('失败') >= 0 ? overduePrimary(this.dark()) : textTertiary(this.dark()))
            .lineHeight(18)
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .borderRadius(12)
            .backgroundColor(subSurfaceBg(this.dark(), this.immersive()))
        }

        Row({ space: 10 }) {
          Button('选 WakeUp/ICS/CSV', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(12.5)
            .fontColor(this.textColor())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.chooseFile())
          Button('导出 ICS', { type: ButtonType.Capsule })
            .height(42)
            .padding({ left: 14, right: 14 })
            .fontSize(12.5)
            .fontColor(accentPrimary(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.exportIcs())
          Button('导出 CSV', { type: ButtonType.Capsule })
            .height(42)
            .padding({ left: 14, right: 14 })
            .fontSize(12.5)
            .fontColor(accentPrimary(this.dark()))
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.exportCsv())
          Button('导入', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentFill(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.importText())
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(sheetBg(this.dark(), this.immersive()))
    .backgroundBlurStyle(sheetBlur(this.immersive()), glassBlurOptions(this.dark()))
  }
}
