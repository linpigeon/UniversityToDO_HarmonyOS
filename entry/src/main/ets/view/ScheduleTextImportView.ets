import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppStore } from '../viewmodel/AppStore';
import { TodoColors, accentPrimary, overduePrimary, textPrimary, textSecondary, textTertiary } from './Theme';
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
  @State private message: string = '可粘贴 CSV/TSV 文本，或选择本地文件';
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
      fileSuffixFilters: ['.csv', '.tsv', '.txt']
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
        Text('CSV / TSV 课表导入')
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
          Text('每行 11 列：课程名、教师、地点、星期、起始节、结束节、起始周、结束周、单双周、开始时间、结束时间。两个时间同时留空时使用节次时间表；支持多行引号、中文星期和 H:mm。')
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
            .placeholderColor(this.dark() ? TodoColors.secondaryDark : TodoColors.tertiary)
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

        Row({ space: 10 }) {
          Button('选择文件', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13.5)
            .fontColor(this.textColor())
            .borderWidth(this.immersive() ? 0.75 : 0)
            .borderColor(glassHighlightColor(this.dark(), this.immersive()))
            .backgroundColor(controlBg(this.dark(), this.immersive()))
            .backgroundBlurStyle(cardBlur(this.immersive()), glassBlurOptions(this.dark()))
            .enabled(!this.busy)
            .onClick(() => this.chooseFile())
          Button('校验并导入', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(42)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor(accentPrimary(this.dark()))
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
