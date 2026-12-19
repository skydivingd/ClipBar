/**
 * 红色状态图标映射（需求 17-1）
 * 「不适用 / 设备不可用」统一使用系统 SymbolGlyph（与旧版「度量衡转换」标红样式一致）：
 * 系统符号字体 + fontColor 红，无背景。白色正常态仍用原版 PopClip 图标，不受影响。
 * 全部符号名经编译器实测有效：share_up/magnifier/globe/shopping_bag/tag 等并不存在，
 * 实际可用的是 share/magnifyingglass/compass/bag/label/link/envelope/phone/ruler/calendar_badge_plus。
 * 需求 18-3：小艺插件已移除。
 */
export class SymbolIcons {
  static forKey(key: string): Resource | null {
    if (key === 'openlink') {
      return $r('sys.symbol.link');
    }
    if (key === 'email') {
      return $r('sys.symbol.envelope');
    }
    if (key === 'share') {
      return $r('sys.symbol.share');
    }
    if (key === 'baidu') {
      return $r('sys.symbol.magnifyingglass');
    }
    if (key === 'bing') {
      return $r('sys.symbol.compass');
    }
    if (key === 'jd') {
      return $r('sys.symbol.bag');
    }
    if (key === 'taobao') {
      return $r('sys.symbol.label');
    }
    if (key === 'calendar') {
      return $r('sys.symbol.calendar_badge_plus');
    }
    if (key === 'call') {
      return $r('sys.symbol.phone');
    }
    if (key === 'unitconv') {
      return $r('sys.symbol.ruler');
    }
    // 需求 24 系列（第二十四轮新动作）
    if (key === 'map') {
      return $r('sys.symbol.map');
    }
    if (key === 'textcase') {
      return $r('sys.symbol.textformat');
    }
    if (key === 'tidy') {
      return $r('sys.symbol.line_3_horizontal');
    }
    return null;
  }
}