import { PinyinService } from './PinyinService';
import { deviceInfo } from '@kit.BasicServicesKit';
import { display } from '@kit.ArkUI';

/**
 * 弹条尺寸计算工具（FloatBar 页面与 FloatBarController 共用，保证布局一致）
 * 需求 26-1（第二十六轮改版）：
 * - 弹条高度 = 图标高度 × 130%（上版 120% 再调高）
 * - 图标 24vp（= 上一版 × 1.2 不变）
 * - 弹条长度：初始按估算，页面加载后按实测内容宽度自适应（无两端空白，见 FloatBar.onMeasured）
 */

/** 是否手机形态（deviceType=phone） */
export function isPhone(): boolean {
  return deviceInfo.deviceType === 'phone';
}

/** 屏幕宽（vp） */
export function screenWidthVp(): number {
  const d: display.Display = display.getDefaultDisplaySync();
  const dens: number = d.densityPixels > 0 ? d.densityPixels : 1;
  return d.width / dens;
}

/** 图标边长（vp）：PC/平板 24，手机 22（= 上一版 ×1.2） */
export function iconSizeVp(): number {
  return isPhone() ? 22 : 24;
}

/** 图标格边长（vp）：图标 + 4vp 呼吸空间（PC 28，手机 26） */
export function iconCellVp(): number {
  return isPhone() ? 26 : 28;
}

/** 图标左右外边距（vp） */
export function iconMarginVp(): number {
  return isPhone() ? 2 : 3;
}

/** 图标水平步进（vp） = 格宽 + 左右 margin */
export function iconPitchVp(): number {
  return iconCellVp() + iconMarginVp() * 2;
}

/** 手机双行布局：首行图标数（预览文本与首行同行） */
export function phoneRowSplit(): number {
  return 8;
}

/** 单行行高（vp）= 图标高度 × 130%（PC 24×1.3≈31；手机 22×1.3≈29） */
export function rowHeightVp(): number {
  return Math.round(iconSizeVp() * 1.3);
}

/** 弹条本体高度（vp）：PC 单行一行；手机两行 */
export function barHeightVp(): number {
  return isPhone() ? rowHeightVp() * 2 : rowHeightVp();
}

/**
 * 预览文本：中文生僻/多音（全部读音，需求 24-10）；英文不再做词典翻译（需求 25-12 去掉词典）。
 * 普通文本最长 4 个汉字宽度（CJK 记 2、非 CJK 记 1，预算 8）。
 */
export function previewOf(text: string): string {
  const s: string = PinyinService.previewFor(text);
  if (s.length === 0) {
    return s;
  }
  const budget: number = s.indexOf(' ') >= 0 || s.indexOf('(') >= 0 ? 44 : 8;
  return clipByBudget(s, budget);
}

/** 按半角单位预算截断（CJK=2、ASCII=1），超预算加省略号 */
function clipByBudget(s: string, budget: number): string {
  let width: number = 0;
  let out: string = '';
  for (let i: number = 0; i < s.length; i++) {
    const cw: number = s.charCodeAt(i) > 255 ? 2 : 1;
    if (width + cw > budget) {
      return out + '…';
    }
    out += s[i];
    width += cw;
  }
  return s;
}

/** 预览文本估算宽度（vp，fontSize 13 Medium：CJK 满宽 13、ASCII 约 7.2） */
export function previewWidthVp(preview: string): number {
  let w: number = 0;
  for (let i: number = 0; i < preview.length; i++) {
    w += preview.charCodeAt(i) > 255 ? 13 : 7.2;
  }
  return w;
}

/**
 * 弹条窗口宽度（vp）：仅作首帧估算（页面加载后由实测内容宽度接管，需求 26-1 去空白）。
 * 组成：padding left 2 + 预览 margin 12 + 预览宽 + margin 6
 *      + 图标格数×步进 + padding right 8 + 圆角余量 8
 * 上限为屏幕可用宽 - 32vp。
 */
export function barWidthVp(text: string, iconCount: number, calcWidthVp?: number): number {
  const chrome: number = 2 + 12 + 6 + 8 + 8;
  const previewW: number = previewWidthVp(previewOf(text));
  const maxW: number = Math.max(320, Math.round(screenWidthVp()) - 32);
  if (isPhone()) {
    const split: number = phoneRowSplit();
    const row0: number = 12 + previewW + 6 + Math.min(split, iconCount) * iconPitchVp();
    const row1: number = Math.max(iconCount - split, 0) * iconPitchVp();
    return Math.min(Math.ceil(Math.max(row0, row1) + chrome), Math.min(400, maxW));
  }
  const calcExtra: number = calcWidthVp !== undefined ? calcWidthVp : 0;
  const w: number = iconCount * iconPitchVp() + chrome + previewW + calcExtra;
  return Math.min(Math.ceil(w), maxW);
}
