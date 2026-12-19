import { window } from '@kit.ArkUI';
import { bundleManager, common, Want } from '@kit.AbilityKit';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PluginRegistry, ActionRunner, BarAction, calcAction, EVENT_PICK_EXEC } from '../services/PluginRegistry';
import { previewOf, iconSizeVp, iconCellVp, iconMarginVp, iconPitchVp, phoneRowSplit, barHeightVp, rowHeightVp, isPhone, previewWidthVp } from '../services/BarMetrics';
import { TOOLTIP_EXTRA, winPx } from '../services/FloatBarController';
import { SettingsService, aliasBundles } from '../services/SettingsService';
import { SymbolIcons } from '../services/SymbolIcons';
import { MathService } from '../services/MathService';
import { TextInsight, FeatureKind, APP_SHARE_DEFS } from '../services/TextInsight';
import { ToolRow } from '../services/TextTools';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/**
 * 划词工具条（PopClip 官方外观还原）
 * 外观基准：
 * - 哑光深炭黑背景 #2A2A2C，胶囊圆角（半径 = 高度一半）
 * - 无边框、无分隔线；柔和向下的浅灰弥散阴影
 * - 白色图标垂直居中；条高 = 图标格 × 110%（需求 24-1）
 * 产品规则：
 * - 全部插件图标常显；复制内容不适用时图标变红
 * - 目标应用缺失（不可用）的动作：标红 + 排在 LargeType 之后
 * - 计算结果显示在弹条开头（需求 24-11）；App 分享文案命中追加情景图标（需求 24-6）
 * - 末位 Large Type（其后才是不可用动作）；Large Type 可在设置关闭（需求 24-15）
 * - 多特征词：点击链/邮件/电话/度量衡动作时若有多个候选，弹选择菜单（需求 24-1）
 * - 预览：最长 4 个汉字宽度；生僻/多音字显示全部读音（需求 24-10）；英文词直显释义（需求 24-12）
 */
@Entry
@Component
struct FloatBar {
  @StorageProp('clipBarText') @Watch('onTextChanged') clipText: string = '';
  @State hoveredKey: string = '';
  @State actions: BarAction[] = [];
  /** 设备上不可用的动作（目标 ability 不存在）：标红且排在 LargeType 之后 */
  @State unavailableKeys: string[] = [];
  /** 排序版本号：每次重排自增，参与 ForEach key，强制节点重建（规避 ForEach 顺序缓存不刷新） */
  @State rev: number = 0;
  /** 调试开关（需求 13-1）：true 时隐藏「不适用」插件（不可用的仍显示标红） */
  @StorageProp('hideInapplicable') @Watch('onSettingsChanged') hideInapplicable: boolean = false;
  /** 已禁用插件 JSON（需求 13-3 设置面板控制）：被关掉的插件不渲染 */
  @StorageProp('disabledPlugins') @Watch('onSettingsChanged') disabledJson: string = '[]';
  /** 用户自定义插件顺序 JSON */
  @StorageProp('pluginOrder') @Watch('onSettingsChanged') orderJson: string = '[]';
  /** Large Type 显隐（需求 24-15） */
  @StorageProp('largetypeEnabled') @Watch('onSettingsChanged') ltEnabled: boolean = true;
  /** 弹条实体宽度（vp）：首帧用估算，随后由实测内容宽度接管（需求 26-1 去两端空白） */
  @State barW: number = 360;
  /** 最近一次同步给窗口的像素宽（防 resize 循环） */
  private lastWinW: number = -1;
  private ctx: common.UIAbilityContext | null = null;
  private collapseTimer: number = -1;

  aboutToAppear(): void {
    this.ctx = getContext(this) as common.UIAbilityContext;
    this.rebuild();
    this.detectUnavailable();
    // PickView 点行执行（需求 24-1 多目标 / 24-5 地图）：exec 菜单回值在此分发
    emitter.off(EVENT_PICK_EXEC);
    emitter.on({ eventId: EVENT_PICK_EXEC }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null || this.ctx === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const actionKey: string = rec['actionKey'];
      const value: string = rec['value'];
      this.execPick(actionKey, value);
    });
  }

  /** exec 菜单点行：map 直接执行选择；其他动作对选中片段执行 */
  private async execPick(actionKey: string, value: string): Promise<void> {
    hilog.info(DOMAIN, TAG, 'pick exec: %{public}s', actionKey);
    const ctx: common.UIAbilityContext | null = this.ctx;
    if (ctx === null) {
      return;
    }
    if (actionKey === 'map') {
      await ActionRunner.runMapChoice(value, this.clipText, ctx);
      return;
    }
    const all: BarAction[] = this.actions;
    for (let i = 0; i < all.length; i++) {
      if (all[i].key === actionKey) {
        await ActionRunner.run(all[i], value, ctx);
        return;
      }
    }
  }

  /** 文本变化（新剪贴内容）→ 重新分拣可用/不可用、适用/不适用 */
  private onTextChanged(): void {
    this.rebuild();
  }

  /** 设置变化（调试开关/插件启停/顺序/LargeType）→ 重排 */
  private onSettingsChanged(): void {
    this.rebuild();
  }

  /**
   * 排序：计算结果(需求 24-11) + 可用且适用 + 情景 App 动作 + LargeType + （不可用 或 不适用）
   */
  private rebuild(): void {
    const base: BarAction[] = PluginRegistry.orderedActions();
    const hide: boolean = this.hideInapplicable;
    const ok: BarAction[] = [];
    const bad: BarAction[] = [];
    let skipped: number = 0;
    for (let i = 0; i < base.length; i++) {
      if (!SettingsService.isEnabled(base[i].key)) {
        skipped++;
        continue;
      }
      if (hide && !this.isApplicable(base[i])) {
        skipped++;
        continue;
      }
      if (this.unavailableKeys.indexOf(base[i].key) >= 0 || !this.isApplicable(base[i])) {
        bad.push(base[i]);
      } else {
        ok.push(base[i]);
      }
    }
    // 计算结果显示在开头（需求 24-11）
    const head: BarAction[] = [];
    const result: string | null = MathService.evaluate(this.clipText);
    if (result !== null) {
      head.push(calcAction(result.length > 14 ? result.substring(0, 13) + '…' : result));
    }
    // App 分享文案情景动作（需求 24-6）：命中才出现
    const contextual: BarAction[] = [];
    if (SettingsService.isEnabled('appshare_situational')) {
      const shares: BarAction[] = PluginRegistry.appShareActions(this.clipText);
      for (let s = 0; s < shares.length; s++) {
        if (this.unavailableKeys.indexOf(shares[s].key) < 0) {
          contextual.push(shares[s]);
        }
      }
    }
    const tail: BarAction[] = this.ltEnabled ? [PluginRegistry.largeTypeAction()] : [];
    this.actions = head.concat(ok).concat(contextual).concat(tail).concat(bad);
    this.barW = this.contentWidthVp();
    this.rev++;
    // 需求 28-1：文本变化后清空旧实测宽度——修复连续显示时上一次文本的 measuredW
    // 覆盖本次估算（新内容更宽时胶囊偏窄 → 图标溢出黑底之外）。
    // 收敛流程：首帧按估算（图标数已准确）→ 布局后 onAreaChange 实测收敛
    this.measuredW = 0;
    this.syncWindowWidth();
    // 窗口实际图标数回写（控制器下次 show 用其估算宽度）
    AppStorage.setOrCreate<number>('barIconCount', this.actions.length);
    hilog.info(DOMAIN, TAG,
      'bar rebuilt: n=%{public}d calc=%{public}s ctx=%{public}d bad=%{public}d skipped=%{public}d',
      this.actions.length, result !== null ? '1' : '0', contextual.length, bad.length, skipped);
  }

  /** 红色状态用系统 SymbolGlyph（同旧版度量衡转换标红样式），无映射时回退原图标/红字 */
  private offIconOf(a: BarAction): Resource | null {
    return SymbolIcons.forKey(a.key);
  }

  /** 实体内容宽度（vp）：预览宽 + 实际图标数 × 步进 + 计算结果文本宽 + 内边距 */
  private contentWidthVp(): number {
    const chrome: number = 2 + 12 + 6 + 8 + 8;
    const previewW: number = previewWidthVp(this.previewText());
    const pitch: number = iconPitchVp();
    let iconsW: number = 0;
    for (let i = 0; i < this.actions.length; i++) {
      const a: BarAction = this.actions[i];
      if (a.key === 'calc') {
        iconsW += previewWidthVp(a.label) + 14;
      } else {
        iconsW += pitch;
      }
    }
    if (isPhone()) {
      const split: number = phoneRowSplit();
      const row0: number = 12 + previewW + 6 + Math.min(Math.max(split - 1, 1), this.actions.length - 1) * pitch;
      const row1: number = Math.max(this.actions.length - split, 0) * pitch;
      return Math.ceil(Math.max(row0, row1) + chrome);
    }
    return Math.ceil(iconsW + chrome + previewW);
  }

  private isUnavailable(a: BarAction): boolean {
    return this.unavailableKeys.indexOf(a.key) >= 0;
  }

  /** 检测 ability/custom/appshare 型动作的目标应用是否安装（完成后标红+重排） */
  private async detectUnavailable(): Promise<void> {
    const checked: string[] = [];
    const bad: string[] = [];
    const checkBundle = async (key: string, bundles: string[]): Promise<void> => {
      if (bundles.length === 0 || checked.indexOf(key) >= 0) {
        return;
      }
      checked.push(key);
      let okBundle: boolean = false;
      for (let b = 0; b < bundles.length && !okBundle; b++) {
        try {
          await bundleManager.getBundleInfo(bundles[b], 0);
          okBundle = true;
        } catch (e) {
          // 该候选包名未装
        }
      }
      if (!okBundle) {
        bad.push(key);
      }
    };
    const base: BarAction[] = PluginRegistry.getActions();
    for (let i = 0; i < base.length; i++) {
      const a: BarAction = base[i];
      if (a.type === 'ability' && a.targetBundle.length > 0) {
        await checkBundle(a.key, [a.targetBundle]);
      }
    }
    // custom Apps（需求 24-4 / 25-4）：包名无效 → 标红提示（多候选别名逐个探测）
    const customs: BarAction[] = PluginRegistry.orderedActions();
    for (let c = 0; c < customs.length; c++) {
      if (customs[c].type === 'custom') {
        await checkBundle(customs[c].key, aliasBundles(customs[c].targetBundle));
      }
    }
    // App 分享平台（需求 24-6）：只在命中文本时检测对应平台包名（多候选包名有一个安装即可）
    const shares: BarAction[] = PluginRegistry.appShareActions(this.clipText);
    for (let s = 0; s < shares.length; s++) {
      const key: string = shares[s].key;
      const bundles: string[] = [];
      for (let d = 0; d < APP_SHARE_DEFS.length; d++) {
        if (APP_SHARE_DEFS[d].key === key) {
          for (let bi = 0; bi < APP_SHARE_DEFS[d].bundles.length; bi++) {
            bundles.push(APP_SHARE_DEFS[d].bundles[bi]);
          }
          break;
        }
      }
      await checkBundle(key, bundles);
    }
    hilog.info(DOMAIN, TAG, 'unavailable actions: %{public}s', bad.join(','));
    this.unavailableKeys = bad;
    this.rebuild();
  }

  /** 图标置红：内容不适用 或 设备不可用 */
  private isOff(a: BarAction): boolean {
    return !this.isApplicable(a) || this.isUnavailable(a);
  }

  /** 实时计算动作是否适用（红色标记）：依赖 this.clipText（@StorageProp） */
  private isApplicable(a: BarAction): boolean {
    const text: string = this.clipText;
    if (a.applicability === null || text.length === 0) {
      return true;
    }
    return a.applicability(text);
  }

  /** 预览文本：中文生僻/多音（全部读音）→ 英文释义 → 原文 */
  private previewText(): string {
    return previewOf(this.clipText);
  }

  /** 行拆分（需求 11-3）：PC/平板单行；手机双行（预览与首行同行） */
  private rowsOf(): BarAction[][] {
    if (isPhone()) {
      const split: number = phoneRowSplit();
      return [this.actions.slice(0, split), this.actions.slice(split)];
    }
    return [this.actions];
  }

  /** 悬停提示文本：预览→完整原文；图标→功能名称（不可用时注明） */
  private tooltipText(): string {
    if (this.hoveredKey === 'preview') {
      return this.clipText;
    }
    for (let i = 0; i < this.actions.length; i++) {
      if (this.actions[i].key === this.hoveredKey) {
        if (this.actions[i].key === 'calc') {
          return this.actions[i].label;
        }
        if (this.isUnavailable(this.actions[i])) {
          return `${this.actions[i].title}（设备未安装，点击尝试）`;
        }
        if (!this.isApplicable(this.actions[i])) {
          return `${this.actions[i].title}（当前内容不适用）`;
        }
        return this.actions[i].title;
      }
    }
    return '';
  }

  /**
   * 悬停进入/离开。防抖要点：
   * - 离开延迟 220ms 收起，跨图标滑动/短暂移出不闪烁
   * - 同一图标重复 enter 不重复更新（防重绘抖动）
   */
  private onIconHover(key: string, hovering: boolean): void {
    if (hovering) {
      if (this.collapseTimer >= 0) {
        clearTimeout(this.collapseTimer);
        this.collapseTimer = -1;
      }
      if (this.hoveredKey === key) {
        return;
      }
      this.hoveredKey = key;
    } else {
      if (this.hoveredKey !== key) {
        return;
      }
      if (this.collapseTimer >= 0) {
        clearTimeout(this.collapseTimer);
      }
      this.collapseTimer = setTimeout(() => {
        this.collapseTimer = -1;
        this.hoveredKey = '';
      }, 220);
    }
  }

  /** 隐藏弹条自身：移出屏幕 */
  private hideSelf(): void {
    const names: string[] = ['clipbar_float', 'clipbar_pinned'];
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

  /** 实测内容宽度（onAreaChange 回写；0=尚未测得） */
  private measuredW: number = 0;

  /** 内容区实测回调（需求 26-1）：胶囊宽度=实测内容 + 左右 padding，两端零空白 */
  private onMeasured(contentW: number): void {
    const w: number = Math.ceil(contentW);
    if (w > 0 && (this.measuredW === 0 || Math.abs(w - this.measuredW) > 0.5)) {
      this.measuredW = w;
      const capsuleW: number = w + 10; // 胶囊水平 padding 2 + 8
      if (Math.abs(capsuleW - this.barW) > 1) {
        this.barW = capsuleW;
      }
      this.syncWindowWidth();
    }
  }

  /** 窗口宽度跟随胶囊（仅本页可感知实际图标数），变化>2vp 才 resize 防循环 */
  private syncWindowWidth(): void {
    try {
      const wpx: number = winPx(this.barW);
      if (this.lastWinW > 0 && Math.abs(wpx - this.lastWinW) <= winPx(2)) {
        return;
      }
      this.lastWinW = wpx;
      const names: string[] = ['clipbar_float', 'clipbar_pinned'];
      const h: number = winPx(barHeightVp() + TOOLTIP_EXTRA);
      for (let i = 0; i < names.length; i++) {
        try {
          const win: window.Window = window.findWindow(names[i]);
          win.resize(wpx, h);
          return;
        } catch (e) {
          // 尝试下一个窗口名
        }
      }
    } catch (e2) {
      // 隐藏状态下窗口已被移出屏幕，忽略
    }
  }

  /** 目标类动作（需求 24-1）：多候选时弹选择菜单 */
  private targetKindOf(item: BarAction): FeatureKind | null {
    if (item.key === 'openlink') {
      return 'url';
    }
    if (item.key === 'email') {
      return 'email';
    }
    if (item.key === 'call') {
      return 'phone';
    }
    if (item.key === 'unitconv') {
      return 'amount';
    }
    return null;
  }

  private async runAction(item: BarAction): Promise<void> {
    const text: string = this.clipText;
    hilog.info(DOMAIN, TAG, 'bar click %{public}s', item.key);
    this.hoveredKey = '';
    if (this.collapseTimer >= 0) {
      clearTimeout(this.collapseTimer);
      this.collapseTimer = -1;
    }
    // 需求 24-0：点击图标弹条立收（提示/菜单也一并消失，不遮挡后续窗口）
    this.hideSelf();
    if (text.length === 0 || this.ctx === null) {
      return;
    }
    // 需求 24-1：多特征词 → 提取候选选择
    const kind: FeatureKind | null = this.targetKindOf(item);
    if (kind !== null) {
      const cands: string[] = TextInsight.extract(text, kind);
      if (cands.length > 1) {
        ActionRunner.showPick(`${item.title} · 选择目标`, toRows(cands), 'exec', item.key);
        return;
      }
      if (cands.length === 1) {
        await ActionRunner.run(item, cands[0], this.ctx);
        return;
      }
    }
    await ActionRunner.run(item, text, this.ctx);
  }

  build() {
    Column() {
      // 固定占位提示区（窗口高度恒定）：仅当悬停时渲染提示条，无窗口尺寸变化 → 不闪
      Column() {
        if (this.hoveredKey !== '') {
          Text(this.tooltipText())
            .fontSize(13)
            .fontColor('#F2FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '92%' })
            .padding({ left: 16, right: 16, top: 6, bottom: 6 })
            .backgroundColor('#000000')
            .borderRadius(14)
            .shadow({ radius: 8, color: '#30000000', offsetY: 2 })
            .onHover((hovering: boolean) => {
              this.onIconHover(this.hoveredKey, hovering);
            })
        }
      }
      .width('100%')
      .height(TOOLTIP_EXTRA)
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Center)
      .padding({ bottom: 6 })

      // 弹条本体（尺寸取自 BarMetrics；高度 = 图标 × 130%；宽度 = 实测内容宽，需求 26-1 两端零空白）
      Column() {
        Column() {
          ForEach(this.rowsOf(), (row: BarAction[], rowIdx: number) => {
            Row() {
              if (rowIdx === 0) {
                Text(this.previewText())
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#E6FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ left: 12, right: 6 })
                  .onHover((hovering: boolean) => {
                    this.onIconHover('preview', hovering);
                  })
              }
              ForEach(row, (item: BarAction, index: number) => {
                Column() {
                  // 需求 26-1 统一图标风格：可用=黑底白色图标；不可用=黑底红色线条。
                  // 红色态一律 SymbolGlyph/红字（PNG colorBlend 实测变红底白图，弃用）
                  if (this.isOff(item)) {
                    if (this.offIconOf(item) !== null) {
                      SymbolGlyph(this.offIconOf(item))
                        .fontSize(iconSizeVp())
                        .fontColor(['#FFFF3B30'])
                    } else if (item.symbol !== null) {
                      SymbolGlyph(item.symbol)
                        .fontSize(iconSizeVp())
                        .fontColor(['#FFFF3B30'])
                    } else {
                      Text(item.label.length > 0 ? item.label : item.title.substring(0, 1))
                        .fontSize(item.key === 'calc' ? 14 : 17)
                        .fontWeight(FontWeight.Medium)
                        .fontColor('#FFFF3B30')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .constraintSize({ maxWidth: 120 })
                        .margin({ left: 4, right: 4 })
                    }
                  } else if (item.icon !== null) {
                    Image(item.icon)
                      .width(iconSizeVp())
                      .height(iconSizeVp())
                      .objectFit(ImageFit.Contain)
                  } else if (item.symbol !== null) {
                    SymbolGlyph(item.symbol)
                      .fontSize(iconSizeVp())
                      .fontColor([Color.White])
                  } else {
                    // 文字图标（calc 结果 / appshare 汉字 / custom 首字）：白色，风格与系统符号统一
                    Text(item.label.length > 0 ? item.label : item.title.substring(0, 1))
                      .fontSize(item.key === 'calc' ? 14 : 17)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Color.White)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .constraintSize({ maxWidth: 120 })
                      .margin({ left: 4, right: 4 })
                  }
                }
                .height(iconCellVp())
                .justifyContent(FlexAlign.Center)
                .margin({ left: iconMarginVp(), right: iconMarginVp() })
                .onHover((hovering: boolean) => {
                  this.onIconHover(item.key, hovering);
                })
                .onClick(() => {
                  this.runAction(item);
                })
              }, (item: BarAction, index: number) => `${item.key}#${rowIdx}#${index}#${this.rev}#${this.isOff(item) ? 1 : 0}`)
            }
            .height(rowHeightVp())
            .justifyContent(FlexAlign.Center)
          }, (row: BarAction[], rowIdx: number) => `row${rowIdx}#${this.rev}`)
        }
        .alignItems(HorizontalAlign.Center)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          // 需求 26-1：实测内容宽度 → 胶囊与窗口同步收敛，两端不再有黑色空白
          this.onMeasured(Number(newArea.width));
        })
      }
      .width(this.barW)
      .height(barHeightVp())
      .padding({ left: 2, right: 8, top: 0, bottom: 0 })
      .backgroundColor('#000000')
      .borderRadius(Math.round(barHeightVp() / 2))
      .shadow({ radius: 16, color: '#55000000', offsetY: 5 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.End)
  }
}

/** 候选 → 菜单行 */
function toRows(cands: string[]): ToolRow[] {
  const rows: ToolRow[] = [];
  for (let i = 0; i < cands.length; i++) {
    rows.push({ label: cands[i], value: cands[i], sub: '' });
  }
  return rows;
}
