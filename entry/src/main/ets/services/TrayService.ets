import { statusBarManager } from '@kit.DeskTopExtensionKit';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/**
 * 系统托盘（状态栏右下角图标）
 * 依赖 DeskTopExtensionKit 的 statusBarManager（仅 PC/2in1，无特殊权限）。
 * 关闭主窗口后进程驻留：图标在状态栏，不在任务栏 Dock 显示新条目。
 *
 * 需求 17-2（托盘功能全部取消）：不再挂快面板（quickOperation）、不再有暂停/退出等菜单项。
 * 仅保留两种唤起主窗口的方式：
 * - 单击/双击图标 → statusBarIconClick 事件 → open
 * - 右键图标 → 菜单仅一项「显示主窗口」（notifyOnly 事件通道）→ open
 */
export class TrayService {
  static async setup(ctx: common.UIAbilityContext): Promise<void> {
    try {
      const supported: boolean = await statusBarManager.isStatusBarCapabilitySupported(ctx);
      if (!supported) {
        hilog.warn(DOMAIN, TAG, 'statusBar capability not supported on this device');
        return;
      }

      // ① 事件监听先注册（先于 addToStatusBar，保证首次点击即可达）
      //    单击/双击：quickOperation 未配置时系统会派发 statusBarIconClick
      try {
        statusBarManager.on('statusBarIconClick', (data: emitter.EventData) => {
          hilog.info(DOMAIN, TAG, 'statusBarIconClick');
          const p: emitter.EventData = { data: { menuCode: 'open' } };
          emitter.emit({ eventId: 4010 }, p);
        });
        hilog.info(DOMAIN, TAG, 'statusBarIconClick listener registered');
      } catch (e0) {
        const err0 = e0 as BusinessError;
        hilog.warn(DOMAIN, TAG, 'statusBarIconClick listen failed: code=%{public}d', err0.code);
      }
      //    右键菜单项点击（唯一项「显示主窗口」）
      try {
        statusBarManager.on('rightMenuClick', (data: emitter.EventData) => {
          const d: object | undefined | null = data.data;
          if (d === undefined || d === null) {
            return;
          }
          const rec = d as Record<string, string>;
          const code: string = rec['menuCode'];
          hilog.info(DOMAIN, TAG, 'rightMenuClick menuCode=%{public}s', code);
          if (code !== undefined && code.length > 0) {
            const p: emitter.EventData = { data: { menuCode: code } };
            emitter.emit({ eventId: 4010 }, p);
          }
        });
        hilog.info(DOMAIN, TAG, 'rightMenuClick listener registered');
      } catch (e1) {
        const err1 = e1 as BusinessError;
        hilog.warn(DOMAIN, TAG, 'rightMenuClick listen failed: code=%{public}d', err1.code);
      }

      // ② 添加托盘图标（24 优先，失败退 48）：仅图标 + 单项菜单 + 悬停提示
      let added: boolean = false;
      for (let i: number = 0; i < 2 && !added; i++) {
        const size: number = i === 0 ? 24 : 48;
        added = await TrayService.tryAdd(ctx, size);
      }
      if (!added) {
        hilog.warn(DOMAIN, TAG, 'tray add failed at both sizes');
      }
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'tray setup failed: code=%{public}d %{public}s', err.code, err.message);
    }
  }

  /** 添加托盘图标（无快面板；右键菜单仅「显示主窗口」一项） */
  private static async tryAdd(ctx: common.UIAbilityContext, size: number): Promise<boolean> {
    let light: image.PixelMap;
    let dark: image.PixelMap;
    try {
      // 需求 24-1：新图标=系统复制符号（两个重叠圆角矩形），红色线条为主，简洁大方
      // icons.white 用于深色状态栏（亮红）；icons.black 用于浅色状态栏（正红）
      light = await TrayService.makeCopyIcon(size, '#FFFFFF');
      dark = await TrayService.makeCopyIcon(size, '#1A1A1A');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'makeIcon failed %{public}dpx: code=%{public}d', size, err.code);
      return false;
    }
    const item: statusBarManager.StatusBarItem = TrayService.buildItem(light, dark);
    try {
      statusBarManager.addToStatusBar(ctx, item);
      hilog.info(DOMAIN, TAG, 'tray added OK at %{public}dpx (open-window only)', size);
      return true;
    } catch (e2) {
      const err2 = e2 as BusinessError;
      hilog.error(DOMAIN, TAG, 'tray add %{public}dpx threw: code=%{public}d msg=%{public}s',
        size, err2.code, err2.message);
      return false;
    }
  }

  /**
   * 「C+B」品牌线条图标（需求 25-1）：红色 C 弧 + 白色 B（竖线+双碗），
   * 与应用图标同构的简版，托盘小尺寸下仍可辨识。
   * colorB 由调用方传入（深色状态栏用白，浅色状态栏用深灰）。
   */
  private static async makeCopyIcon(size: number, colorB: string): Promise<image.PixelMap> {
    const s: number = size;
    const w: number = s * 0.10;              // 线宽
    const red: string = '#E53935';
    // C：圆心偏左
    const ccx: number = s * 0.34, ccy: number = s * 0.5, cr: number = s * 0.26;
    const c: string = `<path d="M ${ccx + cr * Math.cos(38 * Math.PI / 180)} ${ccy + cr * Math.sin(38 * Math.PI / 180)} A ${cr} ${cr} 0 1 1 ${ccx + cr * Math.cos(322 * Math.PI / 180)} ${ccy + cr * Math.sin(322 * Math.PI / 180)}" fill="none" stroke="${red}" stroke-width="${w}" stroke-linecap="round"/>`;
    // B：竖线 + 上下两碗
    const bx: number = s * 0.64;
    const top: number = s * 0.22, mid: number = s * 0.5, bot: number = s * 0.78;
    const rt: number = (mid - top) / 2;
    const rb: number = (bot - mid) / 2 * 1.05;
    const b: string =
      `<line x1="${bx}" y1="${top}" x2="${bx}" y2="${bot}" stroke="${colorB}" stroke-width="${w}" stroke-linecap="round"/>` +
      `<path d="M ${bx} ${top} A ${rt} ${rt} 0 0 1 ${bx} ${mid}" fill="none" stroke="${colorB}" stroke-width="${w}"/>` +
      `<path d="M ${bx} ${mid} A ${rb} ${rb} 0 0 1 ${bx} ${bot}" fill="none" stroke="${colorB}" stroke-width="${w}"/>`;
    const svg: string = `<svg xmlns="http://www.w3.org/2000/svg" width="${s}" height="${s}" viewBox="0 0 ${s} ${s}">${c}${b}</svg>`;
    const bytes: Uint8Array = new util.TextEncoder().encodeInto(svg);
    const buffer: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    const src: image.ImageSource = image.createImageSource(buffer);
    const pm: image.PixelMap = await src.createPixelMap();
    return pm;
  }

  /** 构建托盘项：quickOperation.abilityName 传空串（无左键面板，单击走 statusBarIconClick）；右键菜单仅一项「显示主窗口」 */
  private static buildItem(light: image.PixelMap, dark: image.PixelMap): statusBarManager.StatusBarItem {
    const item: statusBarManager.StatusBarItem = {
      icons: { white: light, black: dark },
      quickOperation: {
        title: 'ClipBar',
        height: 460,
        abilityName: '',
        moduleName: 'entry',
        loadingStatus: false
      },
      statusBarGroupMenu: [[
        {
          title: '显示主窗口',
          menuCode: 'open',
          menuAction: { abilityName: 'EntryAbility', moduleName: 'entry', menuCode: 'open', notifyOnly: true }
        }
      ]],
      hoverTips: 'ClipBar（点击或右键打开主窗口）'
    };
    return item;
  }

  /** 退出时移除托盘图标 */
  static teardown(ctx: common.UIAbilityContext): void {
    try {
      statusBarManager.removeFromStatusBar(ctx);
      hilog.info(DOMAIN, TAG, 'status bar icon removed');
    } catch (e) {
      // 退出路径上的失败不阻塞
    }
  }
}
