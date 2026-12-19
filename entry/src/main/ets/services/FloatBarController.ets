import { window, display } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { barWidthVp, barHeightVp } from './BarMetrics';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/** 选择菜单行（需求 24-1/24-5/24-12/24-13/24-14 共用 PickView） */
export interface PickRow {
  /** 主行文本 */
  label: string;
  /** 点击后写入剪贴板 / 回传执行的值 */
  value: string;
  /** 说明小字（可空） */
  sub: string;
}

/** 全局 ESC 事件（需求 25-2：各弹层页面 onKeyEvent 发出，按弹层栈从后往前逐层退出） */
export const EVENT_ESC: number = 4399;
/** 弹层种类 */
type LayerKind = 'bar' | 'unitconv' | 'pick' | 'largetype';
/** 单位转换菜单区段（需求 27-1：多量词逐组列出，每组标题+行） */
export interface ConvSection {
  title: string;
  rows: string[];
}

/**
 * 文本选区锚点（屏幕 px 坐标）：来自 selectionManager 的 selectionCompleted 事件。
 * (x1,y1)/(x2,y2) 为选区起止点，弹条据此定位到选区上方/下方/右端右侧。
 */
export interface SelAnchor {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
}


/** 悬停提示区高度（vp）：窗口固定含此区域，杜绝 hover 时 resize/move 导致的闪烁 */
export const TOOLTIP_EXTRA: number = 54;
/** 隐藏时把窗口移出屏幕（Window 没有 hide 接口，这是最轻的做法） */
const HIDDEN_X: number = -10000;
const HIDDEN_Y: number = -10000;
/** 弹条自动收起时限（毫秒）：无人操作时自动消失，防止常驻遮挡 */
const AUTO_HIDE_MS: number = 30000;
/** 单位转换菜单窗尺寸（px） */
const UC_WIDTH: number = 400;
const UC_HEIGHT: number = 520;
/** Toast 自动消失时限（毫秒）：默认 1 秒，再次点击鼠标也会立即消失 */
const TOAST_MS: number = 1000;
/** Toast 窗尺寸（px） */
const TOAST_WIDTH: number = 640;
const TOAST_HEIGHT: number = 96;
/**
 * vp → 窗口像素换算。
 * 关键：window.resize/moveWindowTo 用 px，而 ArkUI 组件用 vp。
 * 模拟器/真机 densityPixels ≠ 1 时（如 PC 模拟器 1.9），若窗口仍按 vp 数值
 * 直接设 px，内容会按 vp 渲染导致溢出窗口底边（图标下半截被裁、点击落空）。
 */
export function winPx(v: number): number {
  const d: display.Display = display.getDefaultDisplaySync();
  const dens: number = d.densityPixels > 0 ? d.densityPixels : 1;
  return Math.round(v * dens);
}

/** Toast 用的模块级窗口（静态复用，避免循环依赖实例） */
let toastWin: window.Window | null = null;
let toastTimer: number = -1;

/**
 * 弹条窗口控制器
 * 首选：TYPE_FLOAT 全局悬浮窗（需 ohos.permission.SYSTEM_FLOAT_WINDOW，AGC 审核）
 * 兜底：TYPE_APP 普通子窗 + 置顶 + 不可聚焦
 */
export class FloatBarController {
  private win: window.Window | null = null;
  private ltWin: window.Window | null = null;
  private ucWin: window.Window | null = null;
  private pickWin: window.Window | null = null;
  private floating: boolean = false;
  private hideTimer: number = -1;
  /** Large Type 待展示文本（等待 View 就绪后投递，修复首次黑底无字） */
  private ltPendingText: string = '';
  private ltReady: boolean = false;
  /** 大字窗显示时刻：显示瞬间的 touchOutside 属于误伤，600ms 内忽略 */
  private ltShownAt: number = 0;
  /** 弹层栈（需求 25-2）：只记当前在屏的弹层，栈尾为最新（ESC 先退它） */
  private layers: LayerKind[] = [];

  private pushLayer(k: LayerKind): void {
    this.removeLayer(k);
    this.layers.push(k);
    hilog.debug(DOMAIN, TAG, 'layers push %{public}s -> [%{public}s]', k, this.layers.join(','));
  }

  private removeLayer(k: LayerKind): void {
    const idx: number = this.layers.indexOf(k);
    if (idx >= 0) {
      this.layers.splice(idx, 1);
    }
  }

  private winOfLayer(k: LayerKind): window.Window | null {
    if (k === 'bar') {
      return this.win;
    }
    if (k === 'unitconv') {
      return this.ucWin;
    }
    if (k === 'pick') {
      return this.pickWin;
    }
    if (k === 'largetype') {
      return this.ltWin;
    }
    return null;
  }

  /**
   * 需求 25-2 / 26-2：ESC 逐层退出——收起栈顶（最新打开）弹层，再把焦点交给下一层，
   * 连续按 ESC 即按「菜单出现顺序从后往前」逐层隐藏；栈空时不动（主窗口 ESC 由 Index 处理）。
   * 需求 26-2：ESC 同时立即收起屏幕上的 Toast 提示。
   */
  async handleEsc(ctx: common.Context): Promise<void> {
    FloatBarController.hideToastNow();
    if (this.layers.length === 0) {
      return;
    }
    const top: LayerKind = this.layers[this.layers.length - 1];
    hilog.info(DOMAIN, TAG, 'esc -> close top layer: %{public}s (stack: %{public}s)', top, this.layers.join(','));
    if (top === 'bar') {
      await this.hide();
    } else if (top === 'unitconv') {
      await this.hideUnitConv();
    } else if (top === 'pick') {
      await this.hidePickMenu();
    } else if (top === 'largetype') {
      await this.hideLargeType();
    }
    // 剩余栈顶接管键盘（它就是下一个 ESC 该收的层）
    if (this.layers.length > 0) {
      const next: LayerKind = this.layers[this.layers.length - 1];
      const nextWin: window.Window | null = this.winOfLayer(next);
      if (nextWin !== null && next !== 'bar') {
        FloatBarController.shiftFocus(ctx, nextWin, next);
      }
    }
  }

  isFloating(): boolean {
    return this.floating;
  }

  /** 弹条图标数估算：常驻动作（启停后）+ custom Apps + 情景动作/计算结果兜底 */
  private estimatedIcons(text: string): number {
    let n: number = 10;
    try {
      const json: string | undefined = AppStorage.get<string>('disabledPlugins');
      if (json !== undefined) {
        const arr: string[] = JSON.parse(json) as string[];
        n = Math.max(4, 17 - arr.length);
      }
    } catch (e) {
      n = 10;
    }
    try {
      const custom: string | undefined = AppStorage.get<string>('customApps');
      if (custom !== undefined && custom.length > 2) {
        const arr2: object[] = JSON.parse(custom) as object[];
        n += arr2.length;
      }
    } catch (e2) {
      // ignore
    }
    // 上次实际图标数（FloatBar rebuild 回写，若已弹过条则更准）优先
    const lastCount: number | undefined = AppStorage.get<number>('barIconCount');
    if (lastCount !== undefined && lastCount > 0) {
      n = Math.max(n, lastCount - 1); // 减 1：情景动作数随本次内容变化
    }
    return n + 2; // 情景（appshare 命中 + calc）兜底两位
  }

  private async create(ctx: common.UIAbilityContext): Promise<boolean> {
    let created: window.Window | null = null;

    // 1. 优先走受限权限通道：全局悬浮窗
    try {
      created = await window.createWindow({
        name: 'clipbar_float',
        windowType: window.WindowType.TYPE_FLOAT,
        ctx: ctx
      });
      this.floating = true;
      hilog.info(DOMAIN, TAG, 'float window created (TYPE_FLOAT)');
    } catch (e) {
      const err = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'TYPE_FLOAT unavailable: code=%{public}d, fallback', err.code);
      // 2. 兜底：普通应用子窗
      try {
        created = await window.createWindow({
          name: 'clipbar_pinned',
          windowType: window.WindowType.TYPE_DIALOG,
          ctx: ctx
        });
        this.floating = false;
      } catch (e2) {
        const err2 = e2 as BusinessError;
        hilog.error(DOMAIN, TAG, 'fallback window failed: code=%{public}d msg=%{public}s', err2.code, err2.message);
        return false;
      }
    }

    if (created === null) {
      return false;
    }
    const w: window.Window = created;

    // 先移出屏幕，避免创建瞬间在默认位置闪一下
    await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    await w.loadContent('pages/FloatBar');
    await w.setWindowBackgroundColor('#00000000');
    // 需求 24-1：去掉窗口系统装饰外框（TYPE_FLOAT 底层默认带一圈不明显边框，全部窗口统一清理）
    try {
      await w.setWindowDecorVisible(false);
    } catch (eD) {
      // TYPE_FLOAT 不支持 decor 时静默
    }
    // 关键：不抢焦点
    await w.setWindowFocusable(false);
    // 首帧预热：先 showWindow 再立即移出屏幕，确保首次真实弹出时内容已绘制（偶发白屏）
    await w.showWindow();
    await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    // 点窗口外部任意位置 → 自动收起弹条
    w.on('touchOutside', () => {
      hilog.info(DOMAIN, TAG, 'touchOutside -> hide bar');
      this.hide();
    });
    if (!this.floating) {
      // 需求 28：TYPE_DIALOG 不支持 setWindowTopmost（1300004 仅主窗支持），失败不能阻断显示——
      // 子窗层级随应用窗口，应用在前台时弹条可正常显示；应用在后台时不可见属平台限制
      try {
        await w.setWindowTopmost(true);
      } catch (eT) {
        hilog.warn(DOMAIN, TAG, 'subwindow topmost unsupported (ok)');
      }
      try {
        await w.setWindowDecorVisible(false);
      } catch (eD2) {
        // 忽略
      }
    }
    this.win = w;
    return true;
  }

  async show(ctx: common.UIAbilityContext, text: string, sel?: SelAnchor | null): Promise<boolean> {
    try {
      if (this.win === null) {
        const okC: boolean = await this.create(ctx);
        if (!okC) {
          return false;
        }
      }
      const w: window.Window | null = this.win;
      if (w === null) {
        return false;
      }

      // 每次弹出前：先把提示/菜单全部收起（需求 24-0：任何新弹层不残留旧提示）
      this.hideAllExceptBar();

      // 先写文本再显示，避免第一帧渲染空内容
      AppStorage.setOrCreate<string>('clipBarText', text);
      // 弹条图标数估算（窗口宽度据此设定；页面内容宽自适应不回写窗口）
      const estIcons: number = Math.max(8, Math.min(24, this.estimatedIcons(text)));

      const d: display.Display = display.getDefaultDisplaySync();
      // 宽度随内容自适应；高度固定含提示区（不再随 hover 变化，避免菜单闪烁）
      const barW: number = winPx(barWidthVp(text, estIcons));
      const barH: number = winPx(barHeightVp() + TOOLTIP_EXTRA);
      let x: number = Math.max(0, Math.round((d.width - barW) / 2));
      let y: number = Math.round(d.height * 0.22);

      // 弹条定位（需求 24-1：参考系统划词小艺菜单的弹出位置策略）——
      // 水平：以选区【中点】为中心（小艺菜单始终在选中内容正上方居中），左右镐制在屏内；
      // 垂直：选区上方 gap 8px（不遮挡选区），上方放不下翻到下方，仍不够钳屏幕底。
      const cursorGap: number = 8;
      if (sel !== null && sel !== undefined) {
        const midX: number = Math.round((Math.min(sel.x1, sel.x2) + Math.max(sel.x1, sel.x2)) / 2);
        const selBottom: number = Math.max(sel.y1, sel.y2);
        x = Math.min(Math.max(0, Math.round(midX - barW / 2)), Math.max(0, d.width - barW));
        y = selBottom - barH - cursorGap;
        if (y < 0) {
          y = selBottom + cursorGap;
        }
        if (y + barH > d.height) {
          y = Math.max(0, d.height - barH - cursorGap);
        }
        hilog.info(DOMAIN, TAG, 'selection-center anchor: x=%{public}d y=%{public}d (celia-like)', x, y);
      } else {
        // 无选区信息：默认中上部（窗口顶部是固定占位提示区，故 y 上移提示区高度）
        y = Math.max(0, Math.round(d.height * 0.22) - winPx(TOOLTIP_EXTRA));
      }

      const estIconsCopy: number = estIcons;
      await w.resize(barW, winPx(barHeightVp() + TOOLTIP_EXTRA));
      await w.moveWindowTo(x, y);
      await w.showWindow();
      this.pushLayer('bar');
      FloatBarController.hideToastNow();
      // 窗口尺寸以本方法估算为准（图标数 estIconsCopy 仅供宽度估算，页面内自适应宽度不再回写窗口）
      hilog.info(DOMAIN, TAG, 'bar shown with estIcons=%{public}d', estIconsCopy);

      // 跨窗口状态用 emitter 推送，Index 页面订阅刷新（AppStorage 跨窗口刷新不可靠）
      const payload: emitter.EventData = {
        data: {
          mode: this.floating ? '全局悬浮窗' : '普通置顶窗',
          status: '监听中'
        }
      };
      emitter.emit({ eventId: 2002 }, payload);
      // 无人操作时自动收起
      this.armAutoHide();
      return true;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'show failed: code=%{public}d msg=%{public}s', err.code, err.message);
      return false;
    }
  }

  private armAutoHide(): void {
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
    }
    this.hideTimer = setTimeout(() => {
      this.hideTimer = -1;
      this.hide();
    }, AUTO_HIDE_MS);
  }

  async hide(): Promise<void> {
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
      this.hideTimer = -1;
    }
    this.removeLayer('bar');
    const w: window.Window | null = this.win;
    if (w === null) {
      return;
    }
    try {
      await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'hide failed: %{public}s', err.message);
    }
  }

  /** Large Type：全屏深色背景大字窗（点击关闭；滚轮/键盘可滚动长文本） */
  async showLargeType(ctx: common.UIAbilityContext, text: string): Promise<boolean> {
    try {
      if (this.ltWin === null) {
        let created: window.Window | null = null;
        try {
          created = await window.createWindow({
            name: 'largetype_float',
            windowType: window.WindowType.TYPE_FLOAT,
            ctx: ctx
          });
        } catch (e) {
          created = await window.createWindow({
            name: 'largetype_pinned',
            windowType: window.WindowType.TYPE_DIALOG,
            ctx: ctx
          });
        }
        const w: window.Window = created;
        await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        await w.loadContent('pages/LargeTypeView');
        // 窗口背景全透明：透明度由 LargeTypeView 页面统一控制（#CC000000）。
        // 若窗口与页面都设 80%，两层叠加后实际透光仅 4%，视觉上近乎全黑
        await w.setWindowBackgroundColor('#00000000');
        // 大字窗可以聚焦：点击关闭、键盘滚动
        await w.setWindowFocusable(true);
        w.on('touchOutside', () => {
          if (Date.now() - this.ltShownAt < 600) {
            return; // 显示瞬间的 touchOutside 误伤保护
          }
          this.hideLargeType();
        });
        await w.setWindowDecorVisible(false);
        // 首帧预热：避免首次弹出时内容未绘制（偶发白屏）
        await w.showWindow();
        await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        this.ltWin = w;
      }
      const w: window.Window | null = this.ltWin;
      if (w === null) {
        return false;
      }
      // 三通道投递：AppStorage 初值 + pendingText 暂存 + ready 后 flush
      this.ltPendingText = text;
      AppStorage.setOrCreate<string>('ltText', text);
      if (this.ltReady) {
        const p0: emitter.EventData = { data: { text: text } };
        emitter.emit({ eventId: 3005 }, p0);
      }

      // 全屏：铺满整个屏幕
      const d: display.Display = display.getDefaultDisplaySync();
      await w.resize(d.width, d.height);
      await w.moveWindowTo(0, 0);
      await w.showWindow();
      this.pushLayer('largetype');
      // 需求 24-2：大字窗尽量接管键盘——shiftAppWindowFocus 把本应用当前持有焦点的窗口
      // 的焦点转移给大字窗（源为其他应用时系统不允许跨应用抢焦点，失败则键盘仍走原窗口）。
      // 大字窗 focusable=true，用户点击后必然持有焦点，键盘（ESC/空格/方向键）只进大字窗。
      FloatBarController.shiftFocus(ctx, w, 'largetype');
      this.ltShownAt = Date.now();
      hilog.info(DOMAIN, TAG, 'large type window shown fullscreen (text len=%{public}d, ready=%{public}s)',
        text.length, String(this.ltReady));
      return true;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'showLargeType failed: code=%{public}d msg=%{public}s', err.code, err.message);
      return false;
    }
  }

  async hideLargeType(): Promise<void> {
    this.removeLayer('largetype');
    const w: window.Window | null = this.ltWin;
    if (w === null) {
      return;
    }
    try {
      await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    } catch (e) {
      // 忽略
    }
  }

  /** LargeTypeView 就绪回调（View 的 aboutToAppear 发 3002，经 Ability 转发至此） */
  onLargeTypeViewReady(): void {
    this.ltReady = true;
    if (this.ltPendingText.length > 0) {
      const p: emitter.EventData = { data: { text: this.ltPendingText } };
      emitter.emit({ eventId: 3005 }, p);
      hilog.info(DOMAIN, TAG, 'lt flush after ready (len=%{public}d)', this.ltPendingText.length);
    }
  }

  /**
   * 单位转换菜单（需求 27-1：多区段）；sectionsJson 为 ConvSection[] JSON。
   * 菜单高度按总行数自适应（上限屏幕内）。
   */
  async showUnitConvSections(ctx: common.UIAbilityContext, sectionsJson: string): Promise<boolean> {
    try {
      let sections: ConvSection[] = [];
      try {
        sections = JSON.parse(sectionsJson) as ConvSection[];
      } catch (eP) {
        sections = [];
      }
      let rowCount: number = 0;
      for (let i = 0; i < sections.length; i++) {
        rowCount += sections[i].rows.length;
      }
      const w: window.Window | null = await this.makeMenuWindow(ctx, () => { return this.ucWin; },
        (win: window.Window) => { this.ucWin = win; }, 'pages/UnitConvView', 'clipbar_unitconv', 'clipbar_unitconv_pinned',
        () => { this.hideUnitConv(); });
      if (w === null) {
        return false;
      }
      // 初始值走 AppStorage（View aboutToAppear 可读），后续更新走 emitter
      AppStorage.setOrCreate<string>('ucSections', sectionsJson);
      await this.placeMenu(w, rowCount + sections.length);
      await w.showWindow();
      this.pushLayer('unitconv');
      // 需求 25-2：菜单接管键盘（模拟器 defaultFocus 无效，主动转移焦点才收得到 ESC）
      FloatBarController.shiftFocus(ctx, w, 'unitconv');
      const p: emitter.EventData = { data: { sections: sectionsJson } };
      emitter.emit({ eventId: 4005 }, p);
      hilog.info(DOMAIN, TAG, 'unitconv sections shown (sections=%{public}d rows=%{public}d)', sections.length, rowCount);
      return true;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'showUnitConvSections failed: %{public}s', err.message);
      return false;
    }
  }

  /** 单位转换菜单（旧单组接口，保留兼容；新调用请用 showUnitConvSections） */
  async showUnitConvMenu(ctx: common.UIAbilityContext, title: string, rows: string[]): Promise<boolean> {
    const sec: ConvSection = { title: title, rows: rows };
    return this.showUnitConvSections(ctx, JSON.stringify([sec]));
  }

  async hideUnitConv(): Promise<void> {
    this.removeLayer('unitconv');
    const w: window.Window | null = this.ucWin;
    if (w === null) {
      return;
    }
    try {
      await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    } catch (e) {
      // 忽略
    }
  }

  // ==================== 需求 24 系列：通用选择菜单 + 全局收起 ====================

  /**
   * 菜单窗口工厂（单位转换 / PickView 共用）：
   * TYPE_FLOAT 优先 → DIALOG 回退；背景透明、无装饰边框（需求 24-1）、
   * 可聚焦（需求 24-2：页面 onKeyEvent 响应 ESC）、touchOutside 收起、首帧预热。
   */
  private async makeMenuWindow(
    ctx: common.UIAbilityContext,
    getter: () => window.Window | null,
    setter: (w: window.Window) => void,
    page: string,
    nameFloat: string,
    nameFallback: string,
    onOutside: () => void
  ): Promise<window.Window | null> {
    if (getter() !== null) {
      return getter();
    }
    let created: window.Window | null = null;
    try {
      created = await window.createWindow({
        name: nameFloat,
        windowType: window.WindowType.TYPE_FLOAT,
        ctx: ctx
      });
    } catch (e) {
      created = await window.createWindow({
        name: nameFallback,
        windowType: window.WindowType.TYPE_DIALOG,
        ctx: ctx
      });
    }
    const w: window.Window = created;
    await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    await w.loadContent(page);
    await w.setWindowBackgroundColor('#00000000');
    // 需求 24-2：菜单可聚焦 → 页面 onKeyEvent 收 ESC；不主动 focus() 以免打断用户输入法
    await w.setWindowFocusable(true);
    w.on('touchOutside', () => {
      onOutside();
    });
    try {
      await w.setWindowDecorVisible(false);
    } catch (eD) {
      // 个别窗型不支持
    }
    // 首帧预热：避免首次弹出时内容未绘制
    await w.showWindow();
    await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    setter(w);
    return w;
  }

  /** 菜单窗口自适应尺寸与居中放置（行高 42vp × 行数 + 60 标题区，上限 480vp） */
  private async placeMenu(w: window.Window, rowCount: number): Promise<void> {
    const d: display.Display = display.getDefaultDisplaySync();
    const dens: number = d.densityPixels > 0 ? d.densityPixels : 1;
    const h: number = Math.max(150, Math.min(rowCount * 42 + 60, 480));
    const wvp: number = Math.min(UC_WIDTH, Math.round(d.width / dens) - 24);
    const wpx: number = winPx(wvp);
    await w.resize(wpx, winPx(h));
    await w.moveWindowTo(Math.max(0, Math.round((d.width - wpx) / 2)), Math.round(d.height * 0.34));
  }

  /**
   * 通用选择菜单（需求 24-1 多特征词 / 24-5 地图 / 24-12 词典 / 24-13 大小写 / 24-14 整理）。
   * mode：'copy' 点行复制 value；'exec' 点行 emit 4312 执行 value（actionKey 随行回传）。
   */
  async showPickMenu(ctx: common.UIAbilityContext, title: string, rows: PickRow[], mode: string,
    actionKey?: string): Promise<boolean> {
    try {
      const ak: string = actionKey !== undefined ? actionKey : '';
      const w: window.Window | null = await this.makeMenuWindow(ctx, () => { return this.pickWin; },
        (win: window.Window) => { this.pickWin = win; }, 'pages/PickView', 'clipbar_pick', 'clipbar_pick_pinned',
        () => { this.hidePickMenu(); });
      if (w === null) {
        return false;
      }
      AppStorage.setOrCreate<string>('pickTitle', title);
      AppStorage.setOrCreate<string>('pickMode', mode);
      AppStorage.setOrCreate<string>('pickRows', JSON.stringify(rows));
      AppStorage.setOrCreate<string>('pickActionKey', ak);
      await this.placeMenu(w, rows.length);
      await w.showWindow();
      this.pushLayer('pick');
      // 需求 25-2：菜单接管键盘（模拟器 defaultFocus 无效，主动转移焦点才收得到 ESC）
      FloatBarController.shiftFocus(ctx, w, 'pick');
      const p: emitter.EventData = { data: { title: title, rows: JSON.stringify(rows), mode: mode, actionKey: ak } };
      emitter.emit({ eventId: 4311 }, p);
      hilog.info(DOMAIN, TAG, 'pick menu shown (mode=%{public}s rows=%{public}d)', mode, rows.length);
      return true;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'showPickMenu failed: %{public}s', err.message);
      return false;
    }
  }

  async hidePickMenu(): Promise<void> {
    this.removeLayer('pick');
    const w: window.Window | null = this.pickWin;
    if (w === null) {
      return;
    }
    try {
      await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
    } catch (e) {
      // 忽略
    }
  }

  /** 需求 24-0：点击鼠标后一切提示/菜单收敛——收菜单但不收弹条本体 */
  hideAllExceptBar(): void {
    FloatBarController.hideToastNow();
    this.hideUnitConv();
    this.hidePickMenu();
  }

  /** 需求 24-0/24-2：全部弹层收敛（弹条+菜单+提示；不含 LargeType 与主窗口） */
  hideAll(): void {
    this.hide();
    this.hideAllExceptBar();
  }

  /** 同应用窗口焦点转移（尽力而为：焦点在其他应用时失败静默） */
  static shiftFocus(ctx: common.Context, target: window.Window, tag: string): void {
    (async (): Promise<void> => {
      try {
        const src: window.Window = await window.getLastWindow(ctx);
        const srcProps: window.WindowProperties = await src.getWindowProperties();
        const tgtProps: window.WindowProperties = await target.getWindowProperties();
        if (srcProps.id === tgtProps.id) {
          return;
        }
        await window.shiftAppWindowFocus(srcProps.id, tgtProps.id);
        hilog.info(DOMAIN, TAG, 'focus shifted to %{public}s window', tag);
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'shiftFocus %{public}s failed（焦点在其他应用）', tag);
      }
    })();
  }

  /** Toast 静态即时隐藏（任何场景调用立即可见地消失） */
  static hideToastNow(): void {
    if (toastTimer >= 0) {
      clearTimeout(toastTimer);
      toastTimer = -1;
    }
    try {
      if (toastWin !== null) {
        toastWin.moveWindowTo(HIDDEN_X, HIDDEN_Y);
      }
    } catch (e) {
      // 忽略
    }
  }

  /** 轻提示 Toast：屏幕中上部显示 3 秒后自动隐藏 */
  static async showToast(ctx: common.UIAbilityContext, message: string): Promise<void> {
    try {
      if (toastWin === null) {
        let created: window.Window | null = null;
        try {
          created = await window.createWindow({
            name: 'clipbar_toast',
            windowType: window.WindowType.TYPE_FLOAT,
            ctx: ctx
          });
        } catch (e) {
          created = await window.createWindow({
            name: 'clipbar_toast_pinned',
            windowType: window.WindowType.TYPE_DIALOG,
            ctx: ctx
          });
        }
        const w: window.Window = created;
        await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        await w.loadContent('pages/ToastView');
        await w.setWindowBackgroundColor('#00000000');
        await w.setWindowFocusable(false);
        await w.setWindowDecorVisible(false);
        // 再次点击鼠标 → 提示立即消失（点窗外也收起；点窗内由 ToastView 自身 onClick 收起）
        w.on('touchOutside', () => {
          if (toastTimer >= 0) {
            clearTimeout(toastTimer);
            toastTimer = -1;
          }
          try {
            if (toastWin !== null) {
              toastWin.moveWindowTo(HIDDEN_X, HIDDEN_Y);
            }
          } catch (e) {
            // 忽略
          }
          hilog.info(DOMAIN, TAG, 'toast dismissed by click');
        });
        // 首帧预热：避免首次 Toast 内容未绘制
        await w.showWindow();
        await w.moveWindowTo(HIDDEN_X, HIDDEN_Y);
        toastWin = w;
      }
      AppStorage.setOrCreate<string>('toastMsg', message);
      const d: display.Display = display.getDefaultDisplaySync();
      const tW: number = Math.min(winPx(TOAST_WIDTH), d.width - 16);
      const x: number = Math.max(0, Math.round((d.width - tW) / 2));
      const y: number = Math.round(d.height * 0.42);
      await toastWin.resize(tW, winPx(TOAST_HEIGHT));
      await toastWin.moveWindowTo(x, y);
      await toastWin.showWindow();
      const p: emitter.EventData = { data: { msg: message } };
      emitter.emit({ eventId: 4006 }, p);
      if (toastTimer >= 0) {
        clearTimeout(toastTimer);
      }
      toastTimer = setTimeout(() => {
        toastTimer = -1;
        try {
          if (toastWin !== null) {
            toastWin.moveWindowTo(HIDDEN_X, HIDDEN_Y);
          }
        } catch (e) {
          // 忽略
        }
      }, TOAST_MS);
      hilog.info(DOMAIN, TAG, 'toast shown: %{public}s', message);
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'showToast failed: %{public}s', err.message);
    }
  }
}
