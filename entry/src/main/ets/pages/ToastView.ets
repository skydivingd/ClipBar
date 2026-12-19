import { window } from '@kit.ArkUI';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/**
 * Toast 轻提示视图：深色圆角条，居中显示一条消息，由 FloatBarController 控制显隐。
 */
@Entry
@Component
struct ToastView {
  @StorageProp('toastMsg') message: string = '';

  aboutToAppear(): void {
    emitter.off(4006);
    emitter.on({ eventId: 4006 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const m: string = rec['msg'];
      if (m !== undefined && m.length > 0) {
        AppStorage.setOrCreate<string>('toastMsg', m);
        this.message = m;
      }
    });
    hilog.info(DOMAIN, TAG, 'ToastView ready');
  }

  /** 点击提示本体 → 立即隐藏（需求 10-2：再次点击鼠标提示消失） */
  private closeSelf(): void {
    const names: string[] = ['clipbar_toast', 'clipbar_toast_pinned'];
    for (let i = 0; i < names.length; i++) {
      try {
        const w: window.Window = window.findWindow(names[i]);
        w.moveWindowTo(-10000, -10000);
        return;
      } catch (e) {
        // 尝试下一个窗口名
      }
    }
  }

  build() {
    Row() {
      Text(this.message)
        .fontSize(16)
        .fontColor('#E6FFFFFF')
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 20, right: 20 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor('#BF2A2A2C')
    .borderRadius(16)
    .onClick(() => {
      this.closeSelf();
    })
    .shadow({ radius: 10, color: '#3D000000', offsetY: 3 })
  }
}
