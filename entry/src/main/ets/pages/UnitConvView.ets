import { window } from '@kit.ArkUI';
import { pasteboard, emitter } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FloatBarController, ConvSection } from '../services/FloatBarController';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

const HIDDEN_X: number = -10000;
const HIDDEN_Y: number = -10000;

/**
 * 单位转换菜单视图（需求 27-1 升级：多区段）。
 * 一段文字含多个量词时，每个「数量+单位」命中各成一个区段（组标题 + 换算行）。
 * 点击任一行 → 复制该结果并关闭；点窗口外关闭；ESC 逐层退出。
 */
@Entry
@Component
struct UnitConvView {
  /** 多区段 JSON（初始值来自 AppStorage，后续更新走 emitter 4005） */
  @StorageProp('ucSections') sectionsJson: string = '[]';
  @State sections: ConvSection[] = [];
  private winNames: string[] = ['clipbar_unitconv', 'clipbar_unitconv_pinned'];

  aboutToAppear(): void {
    this.sections = this.decode(this.sectionsJson);
    emitter.off(4005);
    emitter.on({ eventId: 4005 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const sj: string = rec['sections'];
      if (sj !== undefined && sj.length > 0) {
        AppStorage.setOrCreate<string>('ucSections', sj);
        this.sectionsJson = sj;
        this.sections = this.decode(sj);
      }
    });
    hilog.info(DOMAIN, TAG, 'UnitConvView ready, sections=%{public}d', this.sections.length);
  }

  private decode(json: string): ConvSection[] {
    try {
      const arr: ConvSection[] = JSON.parse(json) as ConvSection[];
      return arr;
    } catch (e) {
      return [];
    }
  }

  private close(): void {
    for (let i = 0; i < this.winNames.length; i++) {
      try {
        const w: window.Window = window.findWindow(this.winNames[i]);
        w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        return;
      } catch (e) {
        // 尝试下一个
      }
    }
  }

  /** 点击某行换算结果 → 复制到剪贴板（抑制自身写回触发弹条）并关闭；成功后 Toast 提示含复制内容 */
  private async copyRow(value: string): Promise<void> {
    let copied: boolean = false;
    try {
      const pb: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      // 先注册抑制再写剪贴板：setData 会立即触发系统 update 事件，
      // 若先 setData 后 emit，监听回调可能抢先执行导致弹条误唤醒（实测竞态）
      emitter.emit({ eventId: 4009 });
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
      await pb.setData(data);
      copied = true;
      hilog.info(DOMAIN, TAG, 'unitconv row copied: %{public}s', value);
    } catch (e) {
      // 复制失败不阻塞关闭
    }
    this.close();
    // 提醒中包含被复制的内容（需求 9-1）
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    if (copied) {
      FloatBarController.showToast(ctx, `已复制：${value}`);
    } else {
      FloatBarController.showToast(ctx, `复制失败：${value}`);
    }
  }

  build() {
    Column() {
      Text('单位转换')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .padding({ left: 18, right: 18, top: 10, bottom: 6 })

      Scroll() {
        Column() {
          ForEach(this.sections, (sec: ConvSection, sIdx: number) => {
            // 区段标题：命中的「数量+单位」（需求 27-1：多组量词分组展示）
            Text(sec.title)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#B3FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding({ left: 18, right: 18, top: sIdx > 0 ? 12 : 2, bottom: 2 })
            ForEach(sec.rows, (row: string, rIdx: number) => {
              Row() {
                Text(`≈ ${row}`)
                  .fontSize(18)
                  .fontColor('#E6FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .height(34)
              .padding({ left: 18, right: 18 })
              .borderRadius(8)
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                this.copyRow(row);
              })
            }, (row: string, rIdx: number) => `${row}#${sIdx}`)
          }, (sec: ConvSection, sIdx: number) => `${sec.title}#${sIdx}#${sec.rows.length}`)
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .padding({ left: 8, right: 8, bottom: 10 })
    }
    .width(400)
    .backgroundColor('#BF2A2A2C')
    .borderRadius(18)
    .shadow({ radius: 14, color: '#3D000000', offsetY: 4 })
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => {
      // 需求 25-2/27-2：ESC 发全局事件由弹层栈逐层退出（KEYCODE_ESCAPE = 2070）
      if (event.type === KeyType.Down && event.keyCode === 2070) {
        const p: emitter.EventData = { data: {} };
        emitter.emit({ eventId: EVENT_ESC_ID }, p);
      }
    })
  }
}

/** 全局 ESC 事件 id（与 FloatBarController.EVENT_ESC 一致） */
const EVENT_ESC_ID: number = 4399;
