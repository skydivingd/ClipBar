import { Want, common, bundleManager } from '@kit.AbilityKit';
import { pasteboard, emitter, deviceInfo } from '@kit.BasicServicesKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UnitConverter, ConvResult } from './UnitConverter';
import { CalendarService } from './CalendarService';
import { FloatBarController } from './FloatBarController';
import { systemShare } from '@kit.ShareKit';
import { SettingsService, CustomApp, aliasBundles } from './SettingsService';
import { TextInsight, APP_SHARE_DEFS, AppShareDef } from './TextInsight';

import { TextTools, ToolRow } from './TextTools';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/** Large Type 展示事件 id（与 EntryAbility / FloatBar 约定） */
export const EVENT_LARGE_TYPE: number = 3001;
/** 单位转换菜单展示事件 id（EntryAbility 订阅后调 FloatBarController.showUnitConvMenu） */
export const EVENT_UNIT_CONV: number = 4004;
/** 分享时唤起主窗事件 id（需求 21-1：点分享 → 主窗口调到前台 + 分享菜单显示） */
export const EVENT_SHOW_MAIN: number = 4013;
/** 打开通用选择菜单（FloatBar → EntryAbility → showPickMenu，需求 24 系列） */
export const EVENT_PICK_MENU: number = 4301;
/** PickView 点行执行（PickView → FloatBar，需求 24-1 多目标选择 / 24-5 地图） */
export const EVENT_PICK_EXEC: number = 4312;
/** 分享面板收起（PluginRegistry → EntryAbility → hideAll，需求 24-0） */
export const EVENT_SHARE_DISMISS: number = 4310;

/** 动作执行类型 */
export type ActionType =
  'paste' | 'url' | 'mailto' | 'tel' | 'ability' | 'share' | 'sharekit' | 'calendar'
  | 'unitconv' | 'largetype' | 'map' | 'textcase' | 'tidy' | 'custom'
  | 'appshare' | 'calc' | 'none';

/** 弹条动作定义（插件注册表条目） */
export interface BarAction {
  key: string;
  title: string;
  /** 插件 PNG/SVG 图标 */
  icon: Resource | null;
  /** 系统符号图标（无插件图标时使用） */
  symbol: Resource | null;
  /** 无图标时的文字回退（白色单字/短文本，与系统符号风格统一） */
  label: string;
  type: ActionType;
  /** URL 模板，{popclip text} 占位（PopClip 官方语法） */
  urlTemplate: string;
  /** 拉起目标应用（ability/custom/appshare 类动作） */
  targetBundle: string;
  targetAbility: string;
  /** 适用性判定：复制内容不适用时图标置灰红。null 表示总是适用 */
  applicability: ((text: string) => boolean) | null;
}

/** 分享面板当前展示状态（需求 25-0：已打开时再点分享 → 新内容覆盖重开） */
let sharePanelOpen: boolean = false;

/** 需求 26-0：分享面板是否处于打开状态（EntryAbility 失焦监听据此收敛） */
export function isSharePanelOpen(): boolean {
  return sharePanelOpen;
}

function always(): boolean {
  return true;
}

/** 需求 24-1：使用「包含」语义——文本中包含链接/邮箱/电话/地址即认为可用 */
function hasUrl(text: string): boolean {
  return TextInsight.hasKind(text, 'url');
}

function hasEmail(text: string): boolean {
  return TextInsight.hasKind(text, 'email');
}

function hasPhone(text: string): boolean {
  return TextInsight.hasKind(text, 'phone');
}

function isMapable(text: string): boolean {
  return TextInsight.isAddress(text);
}

function isConvertible(text: string): boolean {
  // 需求 25-1（后半）：长段落不再整体放弃——先提取「数量+单位」候选再判定，
  // 避免复杂文本里明明有度量衡/货币却被误判不适用而标红
  return TextInsight.hasKind(text, 'amount');
}

/** 需求 24-13：含英文字母即可大小写格式化 */
function hasLetters(text: string): boolean {
  return /[A-Za-z]/.test(text);
}

/** 需求 24-14：多行/多空格可整理 */
function isTidyable(text: string): boolean {
  return TextTools.isTidyable(text);
}

/**
 * 动作注册表（第二十四轮：14 常驻 + LargeType 固定末位 + 情景动作按内容注入）。
 * 常驻顺序由用户顺序（pluginOrder）控制；custom Apps 固定在常驻尾部。
 */
export class PluginRegistry {
  private static actions: BarAction[] | null = null;

  static getActions(): BarAction[] {
    if (PluginRegistry.actions !== null) {
      return PluginRegistry.actions;
    }
    // 需求 27-4：默认顺序——链接、邮件、电话、百度、Bing、京东、淘宝、日历、度量衡、
    // 文字类（大小写/整理），其余（分享、地图）按原相对顺序排后
    PluginRegistry.actions = [
      {
        key: 'openlink', title: '打开链接', icon: $r('app.media.ext_link_chain'), symbol: null, label: '',
        type: 'url', urlTemplate: '{popclip text}', targetBundle: '', targetAbility: '', applicability: hasUrl
      },
      {
        key: 'email', title: '发邮件', icon: $r('app.media.ext_email'), symbol: null, label: '',
        type: 'mailto', urlTemplate: 'mailto:{popclip text}', targetBundle: '', targetAbility: '', applicability: hasEmail
      },
      {
        key: 'call', title: '拨号', icon: $r('app.media.ext_call'), symbol: null, label: '',
        type: 'tel', urlTemplate: 'tel:{popclip text}', targetBundle: '', targetAbility: '', applicability: hasPhone
      },
      {
        key: 'baidu', title: '百度', icon: $r('app.media.ext_baidu'), symbol: null, label: '',
        type: 'url', urlTemplate: 'http://www.baidu.com/s?wd={popclip text}', targetBundle: '', targetAbility: '',
        applicability: always
      },
      {
        key: 'bing', title: 'Bing', icon: $r('app.media.ext_bing'), symbol: null, label: '',
        type: 'url', urlTemplate: 'http://www.bing.com/search?q={popclip text}', targetBundle: '', targetAbility: '',
        applicability: always
      },
      {
        key: 'jd', title: '京东', icon: $r('app.media.ext_jd'), symbol: null, label: '',
        type: 'url', urlTemplate: 'http://search.jd.com/Search?keyword={popclip text}&enc=utf-8', targetBundle: '',
        targetAbility: '', applicability: always
      },
      {
        key: 'taobao', title: '淘宝', icon: $r('app.media.ext_taobao'), symbol: null, label: '',
        type: 'url', urlTemplate: 'http://s.taobao.com/search?q={popclip text}', targetBundle: '',
        targetAbility: '', applicability: always
      },
      {
        key: 'calendar', title: '日历', icon: null, symbol: $r('sys.symbol.calendar_badge_plus'), label: '',
        type: 'calendar', urlTemplate: '', targetBundle: 'com.huawei.hmos.calendar', targetAbility: 'MainAbility',
        applicability: always
      },
      {
        key: 'unitconv', title: '单位转换', icon: null, symbol: $r('sys.symbol.ruler'), label: '',
        type: 'unitconv', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: isConvertible
      },
      {
        // 需求 24-13：英文大小写格式化（点行输出剪贴板）
        key: 'textcase', title: '大小写', icon: null, symbol: $r('sys.symbol.textformat'), label: '',
        type: 'textcase', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: hasLetters
      },
      {
        // 需求 24-14：多行整理（去空行/去空格/换行替换/排序等）
        key: 'tidy', title: '整理', icon: null, symbol: $r('sys.symbol.line_3_horizontal'), label: '',
        type: 'tidy', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: isTidyable
      },
      {
        // 需求 24-5：地址 → 地图查看/导航（选择可记忆）
        key: 'map', title: '地图', icon: null, symbol: $r('sys.symbol.map'), label: '',
        type: 'map', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: isMapable
      },
      {
        key: 'share', title: '分享', icon: null, symbol: $r('sys.symbol.share'), label: '',
        type: 'sharekit', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: always
      }
    ];
    return PluginRegistry.actions;
  }

  /** 默认动作顺序 key 列表（不含 Large Type / custom） */
  static defaultKeys(): string[] {
    const list: BarAction[] = PluginRegistry.getActions();
    const keys: string[] = [];
    for (let i: number = 0; i < list.length; i++) {
      keys.push(list[i].key);
    }
    return keys;
  }

  /** 按用户保存的顺序返回动作（含 custom Apps 固定尾部） */
  static orderedActions(): BarAction[] {
    const list: BarAction[] = PluginRegistry.getActions();
    const keys: string[] = SettingsService.resolveOrder(PluginRegistry.defaultKeys());
    const out: BarAction[] = [];
    for (let i: number = 0; i < keys.length; i++) {
      for (let j: number = 0; j < list.length; j++) {
        if (list[j].key === keys[i]) {
          out.push(list[j]);
          break;
        }
      }
    }
    // custom Apps（需求 24-4）：固定在常驻尾部，白字首字图标与系统符号风格统一
    const customs: CustomApp[] = SettingsService.customApps();
    for (let c = 0; c < customs.length; c++) {
      const app: CustomApp = customs[c];
      const ch: string = app.label.length > 0 ? app.label.substring(0, 1) : app.bundle.slice(-1).toUpperCase();
      out.push({
        key: app.key, title: app.label.length > 0 ? app.label : app.bundle, icon: null, symbol: null,
        label: ch, type: 'custom', urlTemplate: '', targetBundle: app.bundle, targetAbility: '', applicability: always
      });
    }
    return out;
  }

  /** Large Type 固定为弹条最后一项 */
  static largeTypeAction(): BarAction {
    return {
      key: 'largetype', title: 'Large Type', icon: $r('app.media.ext_large_type'), symbol: null, label: '',
      type: 'largetype', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: always
    };
  }

  /** 情景动作（需求 24-6 App 分享文案命中才出现；calc 由 FloatBar 单独生成） */
  static appShareActions(text: string): BarAction[] {
    const hits: AppShareDef[] = TextInsight.appShares(text);
    const out: BarAction[] = [];
    for (let i = 0; i < hits.length; i++) {
      const def: AppShareDef = hits[i];
      out.push({
        key: def.key, title: def.title, icon: null, symbol: null, label: def.glyph,
        type: 'appshare', urlTemplate: def.deeplink, targetBundle: def.bundles[0], targetAbility: '',
        applicability: always
      });
    }
    return out;
  }
}

/** 计算结果动态动作（需求 24-11：弹条开头显示结果，点击复制） */
export function calcAction(result: string): BarAction {
  return {
    key: 'calc', title: '计算结果', icon: null, symbol: null, label: `=${result}`,
    type: 'calc', urlTemplate: '', targetBundle: '', targetAbility: '', applicability: always
  };
}

/** 动作执行器 */
export class ActionRunner {
  static render(template: string, text: string): string {
    return template.replace('{popclip text}', encodeURIComponent(text));
  }

  /** 是否移动设备（手机或平板）：需求 11-3 京东/淘宝优先拉起 App */
  static isMobile(): boolean {
    const t: string = deviceInfo.deviceType;
    return t === 'phone' || t === 'tablet';
  }

  /** 京东/淘宝 App 搜索深链（仅移动端尝试） */
  static appSearchUri(key: string, text: string): string | null {
    const kw: string = encodeURIComponent(text);
    if (key === 'jd') {
      const kwJson: string = text.replace(/"/g, '\\"');
      const params: string = encodeURIComponent(`{"category":"jump","des":"search","keyword":"${kwJson}"}`);
      return `openapp.jdmobile://virtual?params=${params}`;
    }
    if (key === 'taobao') {
      return `taobao://s.taobao.com/search?q=${kw}`;
    }
    return null;
  }

  /** 从文本中提取第一个 URL（打开链接动作用）；无协议时自动补 https://（需求 27-2） */
  static firstUrl(text: string): string {
    const urls: string[] = TextInsight.extract(text, 'url');
    if (urls.length > 0) {
      const u: string = urls[0];
      const hasProto: boolean = /^(https?|ftp|mailto|file):\/\//i.test(u);
      if (hasProto) {
        return u;
      }
      return u.startsWith('www.') ? 'https://' + u : 'https://' + u;
    }
    return text;
  }

  /** 复制文本到剪贴板（先抑制自身写回弹条） */
  static async copyText(text: string): Promise<boolean> {
    try {
      emitter.emit({ eventId: 4009 });
      const pb: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pb.setData(data);
      return true;
    } catch (e) {
      return false;
    }
  }

  /** 打开选择菜单（PickView） */
  static showPick(title: string, rows: ToolRow[], mode: string, actionKey: string): void {
    const payload: emitter.EventData = {
      data: { title: title, rows: JSON.stringify(rows), mode: mode, actionKey: actionKey }
    };
    emitter.emit({ eventId: EVENT_PICK_MENU }, payload);
  }

  static async run(action: BarAction, text: string, ctx: common.UIAbilityContext): Promise<void> {
    hilog.info(DOMAIN, TAG, 'run action %{public}s type=%{public}s', action.key, action.type);
    try {
      switch (action.type) {
        case 'calc': {
          // 需求 24-11：点击计算结果 → 复制（写入的是结果值，不带 = 前缀）
          const v: string = action.label.replace(/^=/, '');
          const ok: boolean = await ActionRunner.copyText(v);
          FloatBarController.showToast(ctx, ok ? `已复制：${v}` : '复制失败');
          break;
        }
        case 'textcase': {
          // 需求 24-13：大小写四式菜单（点行输出剪贴板）
          ActionRunner.showPick('大小写格式化', TextTools.caseRows(text), 'copy', 'textcase');
          break;
        }
        case 'tidy': {
          // 需求 24-14：多行整理菜单（点行输出剪贴板）
          ActionRunner.showPick('多行整理', TextTools.tidyRows(text), 'copy', 'tidy');
          break;
        }
        case 'map': {
          // 需求 24-5：地址 → 查看地点/导航；选择记忆
          const choice: string = SettingsService.mapChoice();
          if (choice === 'view' || choice === 'nav') {
            await ActionRunner.openMap(choice, text, ctx);
          } else {
            const rows: ToolRow[] = [
              { label: '在地图中查看', value: 'view', sub: '搜索该地址' },
              { label: '开始导航', value: 'nav', sub: '以该地址为目的地' }
            ];
            ActionRunner.showPick('地图 · 选择操作（将记住选择）', rows, 'exec', 'map');
          }
          break;
        }
        case 'appshare': {
          // 需求 24-6：App 分享文案 → 拉起对应 App
          await ActionRunner.openAppShare(action.key, text, ctx);
          break;
        }
        case 'custom': {
          // 需求 24-4：自定义 App 按钮 → 拉起用户设置的 App
          await ActionRunner.openCustomApp(action.targetBundle, ctx);
          break;
        }
        case 'paste': {
          const okP: boolean = await ActionRunner.copyText(text);
          if (!okP) {
            FloatBarController.showToast(ctx, '写剪贴板失败');
          }
          break;
        }
        case 'url': {
          if ((action.key === 'jd' || action.key === 'taobao') && ActionRunner.isMobile()) {
            const deeplink: string | null = ActionRunner.appSearchUri(action.key, text);
            if (deeplink !== null) {
              try {
                await ctx.startAbility({ uri: deeplink } as Want);
                break;
              } catch (e) {
                const err = e as BusinessError;
                hilog.warn(DOMAIN, TAG, 'deeplink %{public}s failed: code=%{public}d, fallback web',
                  action.key, err.code);
              }
            }
          }
          const url: string = action.key === 'openlink'
            ? ActionRunner.firstUrl(text)
            : ActionRunner.render(action.urlTemplate, text);
          const want: Want = {
            action: 'ohos.want.action.viewData',
            entities: ['entity.system.browsers'],
            uri: url
          };
          await ctx.startAbility(want);
          break;
        }
        case 'mailto':
        case 'tel': {
          const want: Want = {
            action: 'ohos.want.action.viewData',
            entities: action.type === 'mailto' ? [] : ['entity.system.home'],
            uri: ActionRunner.render(action.urlTemplate, text)
          };
          await ctx.startAbility(want);
          break;
        }
        case 'ability': {
          const want: Want = {
            bundleName: action.targetBundle,
            abilityName: action.targetAbility
          };
          if (action.key === 'localsearch') {
            const params: Record<string, string> = { 'keyword': text };
            want.parameters = params;
          }
          await ctx.startAbility(want);
          break;
        }
        case 'sharekit': {
          // 需求 24-0：面板拉起时屏幕提示同步消失——不再 Toast；面板收起时 hideAll
          // 需求 25-0：面板已打开时再次点分享 → 无 close API，直接用新文本重新 show 覆盖
          emitter.emit({ eventId: EVENT_SHOW_MAIN });
          await new Promise<void>((r: (v: void) => void) => {
            setTimeout(() => {
              r();
            }, 300);
          });
          let shown: boolean = false;
          try {
            const rec: systemShare.SharedRecord = {
              utd: 'general.text',
              content: text,
              title: text.length > 24 ? text.substring(0, 24) : text,
              label: 'TEXT'
            };
            const data: systemShare.SharedData = new systemShare.SharedData(rec);
            const controller: systemShare.ShareController = new systemShare.ShareController(data);
            controller.on('dismiss', () => {
              hilog.info(DOMAIN, TAG, 'share panel dismissed');
              sharePanelOpen = false;
              emitter.emit({ eventId: EVENT_SHARE_DISMISS });
            });
            const opts: systemShare.ShareControllerOptions = {};
            if (sharePanelOpen) {
              hilog.info(DOMAIN, TAG, 'share panel already open, re-show with new text');
            }
            await controller.show(ctx, opts);
            shown = true;
            sharePanelOpen = true;
            FloatBarController.hideToastNow();
          } catch (e) {
            const err = e as BusinessError;
            hilog.warn(DOMAIN, TAG, 'ShareKit panel failed: code=%{public}d %{public}s', err.code, err.message);
          }
          if (shown) {
            break;
          }
          try {
            const params: Record<string, Object> = {
              'ability.picker.yes': true,
              'ohos.extra.param.key.content': text,
              'content': text
            };
            const shareWant: Want = {
              action: 'ohos.want.action.sendData',
              type: 'text/plain',
              parameters: params
            };
            await ctx.startAbility(shareWant);
            FloatBarController.showToast(ctx, '已打开分享面板，请选择目标应用');
          } catch (e2) {
            FloatBarController.showToast(ctx, '分享面板不可用');
          }
          break;
        }
        case 'calendar': {
          try {
            const msg: string = await CalendarService.addToCalendar(text, ctx);
            FloatBarController.showToast(ctx, msg);
          } catch (err) {
            const m: string = err instanceof Error ? err.message : String(err);
            hilog.warn(DOMAIN, TAG, 'calendar add failed: %{public}s', m);
            FloatBarController.showToast(ctx, `添加日程失败：${m}，改用打开日历`);
            const want: Want = {
              bundleName: action.targetBundle,
              abilityName: action.targetAbility
            };
            await ctx.startAbility(want);
          }
          break;
        }
        case 'unitconv': {
          // 需求 27-1：全部量词逐组列出（长文本内多组命中各成一个区段）
          const sections: ConvResult[] = UnitConverter.parseMultiple(text);
          if (sections.length === 0) {
            FloatBarController.showToast(ctx, '未识别到可转换的数量+单位');
            break;
          }
          const ucPayload: emitter.EventData = { data: { sections: JSON.stringify(sections) } };
          emitter.emit({ eventId: EVENT_UNIT_CONV }, ucPayload);
          break;
        }
        case 'largetype': {
          const ltPayload: emitter.EventData = { data: { text: text } };
          emitter.emit({ eventId: EVENT_LARGE_TYPE }, ltPayload);
          break;
        }
        case 'none':
        default:
          break;
      }
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'run %{public}s failed: code=%{public}d %{public}s', action.key, err.code, err.message);
      let friendly: string = `「${action.title}」执行失败：${err.message}`;
      if (err.code === 16000001) {
        friendly = `「${action.title}」：设备未安装目标应用（模拟器缺少该应用，真机可用）`;
      } else if (err.code === 16000005) {
        friendly = `「${action.title}」：系统限制，第三方应用无权拉起该系统应用`;
      } else if (err.code === 16000002) {
        friendly = `「${action.title}」：目标能力类型不支持直接拉起`;
      } else if (err.code === 16000019) {
        friendly = `「${action.title}」：未找到匹配的目标应用`;
      }
      FloatBarController.showToast(ctx, friendly);
    }
  }

  /**
   * 需求 24-5 / 25-5：打开地图并自动定位到选中地址。
   * URI 链逐个尝试（startAbility 失败才走下一个）：
   * - PC（2in1）：优先 Web 地图（浏览器打开即定位到地址——PC 上 Petal Maps 深链
   *   实测只开应用不带查询），原生深链与 geo: 作后备
   * - 手机/平板：优先原生深链（Petal Maps route/search），geo: 与 Web 后备
   */
  static async openMap(choice: string, text: string, ctx: common.UIAbilityContext): Promise<void> {
    const addr: string = TextInsight.firstAddress(text);
    if (addr.length === 0) {
      FloatBarController.showToast(ctx, '未识别到地址');
      return;
    }
    const kw: string = encodeURIComponent(addr);
    const webSearch: string = `https://uri.amap.com/search?keyword=${kw}&src=ClipBar`;
    const webNav: string = `https://uri.amap.com/navigation?to[name]=${kw}&policy=1&src=ClipBar`;
    const petalSearch: string[] = [`petalmaps://search?keyword=${kw}`, `petalmaps://search?query=${kw}`, `geo:0,0?q=${kw}`];
    const petalNav: string[] = [`petalmaps://route?destination=${kw}`, `petalmaps://navigation?destination=${kw}`, `geo:0,0?q=${kw}`];
    const isPc: boolean = deviceInfo.deviceType === '2in1';
    const uris: string[] = choice === 'nav'
      ? (isPc ? [webNav].concat(petalNav) : petalNav.concat([webNav]))
      : (isPc ? [webSearch].concat(petalSearch) : petalSearch.concat([webSearch]));
    for (let i = 0; i < uris.length; i++) {
      try {
        const isWeb: boolean = uris[i].startsWith('http');
        const want: Want = isWeb
          ? { action: 'ohos.want.action.viewData', entities: ['entity.system.browsers'], uri: uris[i] } as Want
          : { uri: uris[i] } as Want;
        await ctx.startAbility(want);
        FloatBarController.showToast(ctx, choice === 'nav'
          ? `开始导航：${addr}` : `在地图中查看：${addr}`);
        hilog.info(DOMAIN, TAG, 'map opened via uri[%{public}d]: %{public}s', i, uris[i]);
        return;
      } catch (e) {
        const err = e as BusinessError;
        hilog.warn(DOMAIN, TAG, 'map uri[%{public}d] failed: code=%{public}d', i, err.code);
      }
    }
    await ActionRunner.copyText(addr);
    FloatBarController.showToast(ctx, '未安装地图应用，已复制地址');
  }

  /** 需求 24-5：地图菜单点行执行 + 记忆选择 */
  static async runMapChoice(choice: string, text: string, ctx: common.UIAbilityContext): Promise<void> {
    await SettingsService.setMapChoice(choice);
    await ActionRunner.openMap(choice, text, ctx);
  }

  /** 需求 24-6：App 分享文案 → 拉起对应 App（探测安装 → 深链 → Web 回退） */
  static async openAppShare(key: string, text: string, ctx: common.UIAbilityContext): Promise<void> {
    let def: AppShareDef | null = null;
    for (let i = 0; i < APP_SHARE_DEFS.length; i++) {
      if (APP_SHARE_DEFS[i].key === key) {
        def = APP_SHARE_DEFS[i];
        break;
      }
    }
    if (def === null) {
      return;
    }
    const d: AppShareDef = def;
    // ① 探测已安装包（多候选包名逐个试）
    for (let b = 0; b < d.bundles.length; b++) {
      try {
        await bundleManager.getBundleInfo(d.bundles[b], 0);
        const want: Want = bundleManager.getLaunchWantForBundleSync(d.bundles[b]);
        await ctx.startAbility(want);
        FloatBarController.showToast(ctx, `已打开${d.title.replace('打开', '')}App`);
        return;
      } catch (e) {
        // 该包名未装或拉起失败，试下一个
      }
    }
    // ② 深链
    try {
      await ctx.startAbility({ uri: d.deeplink } as Want);
      return;
    } catch (e2) {
      const err2 = e2 as BusinessError;
      hilog.warn(DOMAIN, TAG, 'appshare deeplink %{public}s failed: %{public}d', d.key, err2.code);
    }
    // ③ Web 回退
    try {
      const webUri: string = d.webTemplate.replace('{query}', encodeURIComponent(text.substring(0, 40)));
      const webWant: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsers'],
        uri: webUri
      };
      await ctx.startAbility(webWant);
      FloatBarController.showToast(ctx, `设备未安装对应 App，已用网页版${d.title.replace('打开', '')}`);
    } catch (e3) {
      FloatBarController.showToast(ctx, '目标 App 与深链均不可用');
    }
  }

  /**
   * 需求 24-4 / 25-4：拉起自定义 App。
   * 包名多候选（真机/模拟器别名逐个试，见 SettingsService.aliasBundles）：
   * LaunchWant 优先 → MainAbility 回退，全部候选遍历后才报错。
   */
  static async openCustomApp(bundle: string, ctx: common.UIAbilityContext): Promise<void> {
    const candidates: string[] = aliasBundles(bundle);
    for (let c = 0; c < candidates.length; c++) {
      try {
        const want: Want = bundleManager.getLaunchWantForBundleSync(candidates[c]);
        await ctx.startAbility(want);
        return;
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'custom app %{public}s launchwant failed', candidates[c]);
      }
    }
    for (let c = 0; c < candidates.length; c++) {
      try {
        await ctx.startAbility({ bundleName: candidates[c], abilityName: 'MainAbility' } as Want);
        return;
      } catch (e2) {
        const err2 = e2 as BusinessError;
        hilog.warn(DOMAIN, TAG, 'custom app %{public}s mainability failed: %{public}d', candidates[c], err2.code);
      }
    }
    FloatBarController.showToast(ctx, `无法打开 ${bundle}：请检查包名`);
  }
}
