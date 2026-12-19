import { window } from '@kit.ArkUI';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { EVENT_ESC } from '../services/FloatBarController';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

const HIDDEN_X: number = -10000;
const HIDDEN_Y: number = -10000;

/**
 * Large Type 视图：PopClip「Large Type」扩展等效实现（第四轮升级）。
 * - 全屏深色背景（#F2000000），文字居中
 * - 字数多时鼠标滚轮 / 键盘（↑↓、PgUp/PgDn）可滚动
 * - 点击关闭
 */
@Entry
@Component
struct LargeTypeView {
  /** 初始值来自 AppStorage（窗口创建瞬间即可读到），后续更新走 emitter */
  @StorageProp('ltText') text: string = '';
  @State fontSize: number = 96;
  private scroller: Scroller = new Scroller();
  private winNames: string[] = ['largetype_float', 'largetype_pinned'];

  aboutToAppear(): void {
    this.updateFontSize(this.text);
    // 页面专用文本更新事件（3005）。切勿使用 3001：那是 EntryAbility 的显示触发事件，
    // emitter.off 无参调用会删除该事件的所有订阅者（包括 Ability 的全局监听），
    // 导致第二次点大字图标永远弹不出来（实测踩坑）
    emitter.off(3005);
    emitter.on({ eventId: 3005 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const t: string = rec['text'];
      if (t !== undefined && t.length > 0) {
        this.text = t;
        this.updateFontSize(t);
      }
    });
    // 通知 Ability：View 已就绪，可投递待展示文本
    emitter.emit({ eventId: 3002 });
    hilog.info(DOMAIN, TAG, 'LargeTypeView ready, initial text len=%{public}d', this.text.length);
  }

  /** 按文本长度自适应字号：短文本更大，长文本缩小以便阅读 */
  private updateFontSize(t: string): void {
    if (t.length <= 8) {
      this.fontSize = 140;
    } else if (t.length <= 24) {
      this.fontSize = 96;
    } else if (t.length <= 80) {
      this.fontSize = 64;
    } else {
      this.fontSize = 44;
    }
  }

  /** 关闭大字窗 */
  private close(): void {
    for (let i = 0; i < this.winNames.length; i++) {
      try {
        const w: window.Window = window.findWindow(this.winNames[i]);
        w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        return;
      } catch (e) {
        // 尝试下一个窗口名
      }
    }
  }

  build() {
    Stack() {
      // 全屏深色背景（80% 不透明度）
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#CC000000')

      // 居中大字 + 滚动（鼠标滚轮原生支持；键盘见 onKeyEvent）
      Scroll(this.scroller) {
        Column() {
          Text(this.text)
            .fontSize(this.fontSize)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .lineHeight(this.fontSize * 1.4)
            .padding({ left: 80, right: 80, top: 40, bottom: 40 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .scrollable(ScrollDirection.Vertical)
      .align(Alignment.Center)
      .onClick(() => {
        this.close();
      })
      .focusable(true)
      .onKeyEvent((event: KeyEvent) => {
        // 键盘滚动：↑↓ 单行（DPAD_UP=2012 / DPAD_DOWN=2013
        // 需求 25-2：ESC(2070) 发全局事件由弹层栈退出（若上方还有菜单则先退菜单）；
        // 空格(2050) 整页翻下一页（scrollPage）；Shift+空格翻回上一页；大字窗持有焦点，不串键到后台
        if (event.type === KeyType.Down) {
          const step: number = this.fontSize * 1.4;
          if (event.keyCode === 2070) {
            const p: emitter.EventData = { data: {} };
            emitter.emit({ eventId: EVENT_ESC }, p);
            return;
          }
          if (event.keyCode === 2050) {
            this.scroller.scrollPage({ next: true });
            return;
          }
          if (event.keyCode === 2012 || event.keyCode === 2068) {
            this.scroller.scrollBy(0, -step);
          } else if (event.keyCode === 2013 || event.keyCode === 2069) {
            this.scroller.scrollBy(0, event.keyCode === 2069 ? step * 8 : step);
          }
        }
      })
    }
    .width('100%')
    .height('100%')
    .onClick(() => {
      // 兜底关闭：点击任意位置（包括背景层）都关闭大字窗
      this.close();
    })
  }
}
