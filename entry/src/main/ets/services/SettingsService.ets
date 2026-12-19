import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';
const STORE: string = 'clipbar_settings';

/**
 * 应用设置（偏好持久化）：
 * - hideInapplicable：调试模式——弹条隐藏「不适用」插件（需求 13-1）
 * - disabledPlugins：被关闭的插件 key 列表（设置面板开关，需求 13-3）
 * - pluginOrder：用户自定义的插件顺序（需求 23-1，主窗口插件管理页）
 * 通过 AppStorage 向 Index / FloatBar / Settings 页面广播：
 *   'hideInapplicable': boolean
 *   'disabledPlugins': string（JSON 数组）
 *   'pluginOrder': string（JSON 数组）
 */
export class SettingsService {
  private static pref: preferences.Preferences | null = null;

  /** 应用启动时调用一次 */
  static async init(ctx: common.Context): Promise<void> {
    try {
      SettingsService.pref = await preferences.getPreferences(ctx, STORE);
      const hide: preferences.ValueType = await SettingsService.pref.get('hideInapplicable', false);
      const disabled: preferences.ValueType = await SettingsService.pref.get('disabledPlugins', '[]');
      const order: preferences.ValueType = await SettingsService.pref.get('pluginOrder', '[]');
      const ltEnabled: preferences.ValueType = await SettingsService.pref.get('largetypeEnabled', true);
      const custom: preferences.ValueType = await SettingsService.pref.get('customApps', '[]');
      const mapC: preferences.ValueType = await SettingsService.pref.get('mapChoice', '');
      AppStorage.setOrCreate<boolean>('hideInapplicable', hide as boolean);
      AppStorage.setOrCreate<string>('disabledPlugins', disabled as string);
      AppStorage.setOrCreate<string>('pluginOrder', order as string);
      AppStorage.setOrCreate<boolean>('largetypeEnabled', ltEnabled as boolean);
      AppStorage.setOrCreate<string>('customApps', custom as string);
      AppStorage.setOrCreate<string>('mapChoice', mapC as string);
      hilog.info(DOMAIN, TAG,
        'settings loaded: hideInapp=%{public}s disabled=%{public}s order=%{public}s',
        String(hide), disabled as string, order as string);
    } catch (e) {
      const err = e as Error;
      hilog.error(DOMAIN, TAG, 'settings init failed: %{public}s', err.message);
      AppStorage.setOrCreate<boolean>('hideInapplicable', false);
      AppStorage.setOrCreate<string>('disabledPlugins', '[]');
      AppStorage.setOrCreate<string>('pluginOrder', '[]');
      AppStorage.setOrCreate<boolean>('largetypeEnabled', true);
      AppStorage.setOrCreate<string>('customApps', '[]');
      AppStorage.setOrCreate<string>('mapChoice', '');
    }
  }

  /** 调试开关：隐藏不适用插件 */
  static hideInapplicable(): boolean {
    const v: boolean | undefined = AppStorage.get<boolean>('hideInapplicable');
    return v !== undefined ? v : false;
  }

  static async setHideInapplicable(value: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>('hideInapplicable', value);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put('hideInapplicable', value);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save hideInapplicable failed');
      }
    }
    hilog.info(DOMAIN, TAG, 'hideInapplicable set: %{public}s', String(value));
  }

  /** 已关闭插件 key 列表 */
  static disabledKeys(): string[] {
    const json: string | undefined = AppStorage.get<string>('disabledPlugins');
    if (json === undefined || json.length === 0) {
      return [];
    }
    try {
      return JSON.parse(json) as string[];
    } catch (e) {
      return [];
    }
  }

  static isEnabled(key: string): boolean {
    return SettingsService.disabledKeys().indexOf(key) < 0;
  }

  /** 开关某插件；更新 AppStorage 并持久化 */
  static async setPluginEnabled(key: string, enabled: boolean): Promise<void> {
    const cur: string[] = SettingsService.disabledKeys();
    const idx: number = cur.indexOf(key);
    if (enabled && idx >= 0) {
      cur.splice(idx, 1);
    } else if (!enabled && idx < 0) {
      cur.push(key);
    } else {
      return;
    }
    const json: string = JSON.stringify(cur);
    AppStorage.setOrCreate<string>('disabledPlugins', json);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put('disabledPlugins', json);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save disabledPlugins failed');
      }
    }
    hilog.info(DOMAIN, TAG, 'plugin %{public}s -> %{public}s', key, String(enabled));
  }

  /** 用户保存的插件顺序（可能缺项/多废项，使用前需与注册表对齐） */
  static savedOrder(): string[] {
    const json: string | undefined = AppStorage.get<string>('pluginOrder');
    if (json === undefined || json.length === 0) {
      return [];
    }
    try {
      return JSON.parse(json) as string[];
    } catch (e) {
      return [];
    }
  }

  /**
   * 把保存顺序与默认顺序对齐：忽略已不存在的 key，补齐新增 key（追加到末尾）。
   * defaults 为注册表默认 key 序列（不含 Large Type）。
   */
  static resolveOrder(defaults: string[]): string[] {
    const saved: string[] = SettingsService.savedOrder();
    const out: string[] = [];
    for (let i = 0; i < saved.length; i++) {
      if (defaults.indexOf(saved[i]) >= 0 && out.indexOf(saved[i]) < 0) {
        out.push(saved[i]);
      }
    }
    for (let j = 0; j < defaults.length; j++) {
      if (out.indexOf(defaults[j]) < 0) {
        out.push(defaults[j]);
      }
    }
    return out;
  }

  /** 移动插件一位（delta = -1 上移 / +1 下移）；到达边界返回 false */
  static async movePlugin(key: string, delta: number, defaults: string[]): Promise<boolean> {
    const cur: string[] = SettingsService.resolveOrder(defaults);
    const from: number = cur.indexOf(key);
    if (from < 0) {
      return false;
    }
    const to: number = from + delta;
    if (to < 0 || to >= cur.length) {
      return false;
    }
    cur.splice(from, 1);
    cur.splice(to, 0, key);
    await SettingsService.saveOrder(cur);
    return true;
  }

  /** 恢复默认顺序 */
  static async resetOrder(): Promise<void> {
    await SettingsService.saveOrder([]);
  }

  private static async saveOrder(keys: string[]): Promise<void> {
    const json: string = JSON.stringify(keys);
    AppStorage.setOrCreate<string>('pluginOrder', json);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put('pluginOrder', json);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save pluginOrder failed');
      }
    }
    hilog.info(DOMAIN, TAG, 'pluginOrder -> %{public}s', json);
  }

  // ==================== 需求 24 系列（第二十四轮）====================

  /** 通用 bool 开关持久化（restoreClipboard / largetypeEnabled 等） */
  static async setBool(key: string, value: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>(key, value);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put(key, value);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save bool %{public}s failed', key);
      }
    }
    hilog.info(DOMAIN, TAG, 'bool %{public}s -> %{public}s', key, String(value));
  }

  static getBool(key: string, fallback: boolean): boolean {
    const v: boolean | undefined = AppStorage.get<boolean>(key);
    return v !== undefined ? v : fallback;
  }

  /** 需求 24-15：Large Type 显隐（默认开） */
  static isLargeTypeEnabled(): boolean {
    return SettingsService.getBool('largetypeEnabled', true);
  }

  /** 通用 JSON 持久化 */
  private static async saveJson(key: string, json: string): Promise<void> {
    AppStorage.setOrCreate<string>(key, json);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put(key, json);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save json %{public}s failed', key);
      }
    }
    hilog.info(DOMAIN, TAG, 'json %{public}s -> %{public}s', key, json);
  }

  private static loadJson(key: string): string {
    const v: string | undefined = AppStorage.get<string>(key);
    return v !== undefined ? v : '';
  }

  // ==================== 需求 24-4：自定义 App 按钮 ====================

  /** 添加自定义 App（key 自动生成）；返回新列表 */
  static async addCustomApp(bundle: string, label: string): Promise<void> {
    const list: CustomApp[] = SettingsService.customApps();
    const key: string = `custom_${bundle.replace(/\./g, '_')}`;
    for (let i = 0; i < list.length; i++) {
      if (list[i].bundle === bundle) {
        return; // 已存在
      }
    }
    list.push({ key: key, bundle: bundle, label: label });
    await SettingsService.saveJson('customApps', JSON.stringify(list));
  }

  static async removeCustomApp(key: string): Promise<void> {
    const list: CustomApp[] = SettingsService.customApps();
    for (let i = 0; i < list.length; i++) {
      if (list[i].key === key) {
        list.splice(i, 1);
        break;
      }
    }
    await SettingsService.saveJson('customApps', JSON.stringify(list));
  }

  static customApps(): CustomApp[] {
    const json: string = SettingsService.loadJson('customApps');
    if (json.length === 0) {
      return [];
    }
    try {
      const arr: CustomApp[] = JSON.parse(json) as CustomApp[];
      return arr;
    } catch (e) {
      return [];
    }
  }

  // ==================== 需求 24-5：地图选择记忆 ====================

  /** 上次地图动作（'view' 查看地点 / 'nav' 导航；空串=未记忆） */
  static mapChoice(): string {
    const v: string | undefined = AppStorage.get<string>('mapChoice');
    return v !== undefined ? v : '';
  }

  static async setMapChoice(choice: string): Promise<void> {
    AppStorage.setOrCreate<string>('mapChoice', choice);
    if (SettingsService.pref !== null) {
      try {
        await SettingsService.pref.put('mapChoice', choice);
        await SettingsService.pref.flush();
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'save mapChoice failed');
      }
    }
    hilog.info(DOMAIN, TAG, 'mapChoice -> %{public}s', choice);
  }

  static async clearMapChoice(): Promise<void> {
    await SettingsService.setMapChoice('');
  }
}

/** 自定义 App 按钮定义（需求 24-4） */
export interface CustomApp {
  key: string;
  /** 目标应用包名 */
  bundle: string;
  /** 显示名（弹条图标以首字白字呈现，与系统符号风格统一） */
  label: string;
}

/**
 * 需求 25-4 / 26-4：同一系统应用在真机/模拟器/不同系统版本上的包名候选表。
 * 预设包名（真机形态）+ 已知别名（模拟器或另一命名空间），逐个探测安装状态。
 * 注：计算器/备忘录/时钟在鸿蒙 PC 真机上的确切包名尚未获得用户设备验证，
 * 表内已附 EMUI 时代的旧包名候选（openCustomApp 会逐个尝试），待真机 dump 确认后可再补。
 */
const BUNDLE_ALIASES: Record<string, string[]> = {
  'com.huawei.hmos.appmarket': ['com.huawei.hmsapp.appgallery'],
  'com.huawei.hmos.musicplayer': ['com.huawei.hmsapp.music'],
  'com.huawei.hmos.videoplayer': ['com.huawei.hmsapp.video'],
  'com.huawei.hmos.email': ['com.huawei.hmsapp.email'],
  'com.huawei.hmos.notes': ['com.huawei.hmsapp.notes', 'com.huawei.notepad'],
  'com.huawei.hmos.clock': ['com.huawei.hmsapp.clock'],
  'com.huawei.hmos.calculator': ['com.huawei.calculator', 'com.huawei.hmos.calculators'],
  'com.huawei.hmos.contacts': ['com.huawei.contacts']
};

/** 包名多候选：预设包名置首，附带全部已知别名（需求 25-4，模拟器/真机通吃） */
export function aliasBundles(bundle: string): string[] {
  const out: string[] = [bundle];
  const aliases: string[] | undefined = BUNDLE_ALIASES[bundle];
  if (aliases !== undefined) {
    for (let i = 0; i < aliases.length; i++) {
      if (aliases[i] !== bundle) {
        out.push(aliases[i]);
      }
    }
  }
  return out;
}