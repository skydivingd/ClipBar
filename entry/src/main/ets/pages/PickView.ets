import { window } from '@kit.ArkUI';
import { pasteboard, emitter } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FloatBarController, PickRow, EVENT_ESC } from '../services/FloatBarController';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

const HIDDEN_X: number = -10000;
const HIDDEN_Y: number = -10000;

/**
 * 通用选择菜单（第二十四轮）：
 * - mode=copy：点行 → 复制 value 到剪贴板（大小写格式化/多行整理/词典复制等）
 * - mode=exec：点行 → emit 4312 {actionKey, value} 由 FloatBar 直接执行（多特征词选择/地图动作）
 * - ESC 收起（需求 24-2，窗口可聚焦）；点窗口外收起；行悬停浅高亮
 */
@Entry
@Component
struct PickView {
  @StorageProp('pickTitle') title: string = '选择';
  @StorageProp('pickMode') mode: string = 'copy';
  @StorageProp('pickRows') rowsJson: string = '[]';
  @StorageProp('pickActionKey') actionKey: string = '';
  @State rows: PickRow[] = [];
  @State hoverIdx: number = -1;
  private winNames: string[] = ['clipbar_pick_pinned', 'clipbar_pick'];

  aboutToAppear(): void {
    this.rows = this.decode(this.rowsJson);
    emitter.off(4311);
    emitter.on({ eventId: 4311 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const rj: string = rec['rows'];
      if (rj !== undefined && rj.length > 0) {
        this.rowsJson = rj;
        this.rows = this.decode(rj);
      }
      const t: string = rec['title'];
      if (t !== undefined) {
        AppStorage.setOrCreate<string>('pickTitle', t);
        this.title = t;
      }
      const m: string = rec['mode'];
      if (m !== undefined) {
        AppStorage.setOrCreate<string>('pickMode', m);
        this.mode = m;
      }
      const ak: string = rec['actionKey'];
      if (ak !== undefined) {
        AppStorage.setOrCreate<string>('pickActionKey', ak);
        this.actionKey = ak;
      }
    });
    hilog.info(DOMAIN, TAG, 'PickView ready, rows=%{public}d mode=%{public}s', this.rows.length, this.mode);
  }

  private decode(json: string): PickRow[] {
    try {
      const arr: PickRow[] = JSON.parse(json) as PickRow[];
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

  private async tapRow(row: PickRow): Promise<void> {
    if (this.mode === 'exec') {
      this.close();
      const p: emitter.EventData = { data: { actionKey: this.actionKey, value: row.value } };
      emitter.emit({ eventId: 4312 }, p);
      hilog.info(DOMAIN, TAG, 'pick exec: action=%{public}s value=%{public}s', this.actionKey, row.value);
      return;
    }
    // copy 模式：复制 value
    let copied: boolean = false;
    try {
      const pb: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      emitter.emit({ eventId: 4009 });
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, row.value);
      await pb.setData(data);
      copied = true;
    } catch (e) {
      // 复制失败继续关闭
    }
    this.close();
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    if (copied) {
      FloatBarController.showToast(ctx, `已复制：${row.value}`);
    } else {
      FloatBarController.showToast(ctx, `复制失败：${row.value}`);
    }
  }

  build() {
    Column() {
      Text(this.title.length > 0 ? this.title : '选择')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 340 })
        .padding({ left: 18, right: 18, top: 12, bottom: 6 })

      Scroll() {
        Column() {
          ForEach(this.rows, (row: PickRow, idx: number) => {
            Column() {
              Text(row.label)
                .fontSize(15)
                .fontColor('#F2FFFFFF')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              if (row.sub.length > 0) {
                Text(row.sub)
                  .fontSize(11)
                  .fontColor('#99FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: 1 })
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 18, right: 18, top: 9, bottom: 9 })
            .borderRadius(10)
            .backgroundColor(this.hoverIdx === idx ? '#33FFFFFF' : Color.Transparent)
            .onHover((h: boolean) => {
              this.hoverIdx = h ? idx : -1;
            })
            .onClick(() => {
              this.tapRow(row);
            })
          }, (row: PickRow, idx: number) => `${row.label}#${idx}`)
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .padding({ left: 8, right: 8, bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#BF2A2A2C')
    .borderRadius(18)
    .shadow({ radius: 14, color: '#3D000000', offsetY: 4 })
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => {
      // 需求 25-2：ESC 不再只关自己——发全局事件由弹层栈逐层退出（最新弹层先退）
      if (event.type === KeyType.Down && event.keyCode === 2070) {
        const p: emitter.EventData = { data: {} };
        emitter.emit({ eventId: EVENT_ESC }, p);
      }
    })
  }
}
