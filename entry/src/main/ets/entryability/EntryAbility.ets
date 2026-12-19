import { AbilityConstant, UIAbility, Want, wantAgent, WantAgent, StartOptions } from '@kit.AbilityKit';
import { window, display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { ClipWatcher, ClipTextListener } from '../services/ClipWatcher';
import { FloatBarController, SelAnchor, PickRow, EVENT_ESC } from '../services/FloatBarController';
import { TrayService } from '../services/TrayService';
import { PinyinService } from '../services/PinyinService';
import { SettingsService } from '../services/SettingsService';
import { EVENT_PICK_MENU, EVENT_SHARE_DISMISS, isSharePanelOpen } from '../services/PluginRegistry';
import { ToolRow } from '../services/TextTools';
import { TextInsight } from '../services/TextInsight';
import { ConvSection } from '../services/FloatBarController';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

export default class EntryAbility extends UIAbility implements ClipTextListener {
  private watcher: ClipWatcher = new ClipWatcher();
  private bar: FloatBarController = new FloatBarController();
  /** 用户在托盘菜单主动暂停时挂起，不再弹条 */
  private suspended: boolean = false;
  /** 最近一次选区屏幕坐标（selectionCompleted 上报；普通应用无权限时恒为 null） */
  private lastSel: SelAnchor | null = null;
  /** 主窗口舞台与窗口引用（需求 14-2：关窗销毁后可重建） */
  private stage: window.WindowStage | null = null;
  private mainWin: window.Window | null = null;
  private winClosed: boolean = false;
  /** 分享失焦收敛防抖句柄（需求 26-0）：避免面板 show 瞬间自身夺焦误触 */
  private shareBlurTimer: number = -1;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate');

    // ---- 事件注册（进程生命周期内只注册一次，杜绝 onWindowStageCreate 重复累积）----

    // 自测弹条（Index 页面按钮）：循环切换测试样本文本，覆盖各 applicability 场景
    const samples: string[] = [
      '这是一段测试文本，用于验证弹条渲染与定位',
      'https://www.example.com/article?id=1',
      '龘',
      '3.5公斤等于多少磅',
      '13812345678',
      'someone@example.com',
      '犇腾',
      '12月20日 提交季度复盘报告',
      '25°C 室温',
      '2026年12月3日的前一天 交季度报告',
      '大前天 收到客户反馈',
      '半斤龙井多少钱',
      '两斤半苹果',
      '一共四块三',
      '买一打鸡蛋',
      '国庆节的前一天 团建',
      '七七事变纪念日的后一天 参观展览',
      '蚌埠',
      '仇',
      '重庆之行',
      '2000瓦 电磁炉',
      '3天 出差',
      '500MB 文件',
      '60公里每小时 车速',
      '101千帕 气压',
      '3kw 电机',
      '220V 电压',
      '5安 电流',
      '58分 会议',
      // 需求 24 系列验收样本
      '联系张工程师 138-1234-5678 或 010-88886666，邮箱 a@ex.com 与 b@test.cn',
      '北京市海淀区中关村大街27号 拜访客户',
      '(6+2*3^2)/4 等于多少',
      'H2SO4 摩尔质量',
      '100美元 换算',
      '$399 转换',
      '7.2 miles to km',
      'good morning',
      'copied',
      'hello world\n\n  extra  spaces  \n\nlast line',
      '9【淘宝】5口令€XyZabc123€打开手机淘宝',
      '複制这段文字打开抖音看视频',
      'xíng háng 複验多音字：银行里的行长在行走',
      '100usd to cny',
      // 需求 26 系列验收样本（中英文数字/适用性/失焦收敛）
      '四块三',
      '两斤半荔枝多少钱',
      '一百块零五毛',
      'twenty dollars',
      'ninety days countdown',
      'two hours thirty minutes training',
      'one hundred and five dollars only',
      '90 days = ? weeks',
      'a meeting at 3pm in room five',
      // 需求 27 系列验收样本（多量词/裸域名/误报）
      '这个包裹重3.5公斤长20厘米宽15厘米高10厘米',
      '小明考了100分，全班第2名',
      '百度的搜索结果',
      '手机支持5G网络',
      '十万个为什么',
      '详见 example.com/article?id=1 或 shop.demo.cn/x 下载',
      '天气 25度 转多云，湿度60%，风速12公里 每小时'
    ];
    let sampleIdx: number = 0;
    emitter.on({ eventId: 2001 }, () => {
      const text: string = samples[sampleIdx % samples.length];
      sampleIdx++;
      hilog.info(DOMAIN, TAG, 'self-test sample[%{public}d]: %{public}s', sampleIdx - 1, text);
      this.bar.show(this.context, text);
    });

    // Large Type 展示请求（FloatBar / 单位转换动作发出）
    emitter.on({ eventId: 3001 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const t: string = rec['text'];
      if (t !== undefined && t.length > 0) {
        this.bar.showLargeType(this.context, t);
      }
    });

    // LargeTypeView 就绪信号 → 让 controller flush 待展示文本
    emitter.on({ eventId: 3002 }, () => {
      this.bar.onLargeTypeViewReady();
    });

    // 单位转换菜单展示请求（ActionRunner 发出；需求 27-1 支持多区段 JSON）
    emitter.on({ eventId: 4004 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const sectionsJson: string = rec['sections'];
      if (sectionsJson !== undefined && sectionsJson.length > 0) {
        this.bar.showUnitConvSections(this.context, sectionsJson);
        return;
      }
      // 兼容旧单组 payload（title+rows）
      const title: string = rec['title'];
      const rowsJson: string = rec['rows'];
      let rows: string[] = [];
      try {
        rows = JSON.parse(rowsJson) as string[];
      } catch (e) {
        rows = [];
      }
      const sec: ConvSection = { title: title, rows: rows };
      this.bar.showUnitConvSections(this.context, JSON.stringify([sec]));
    });

    // 换算结果复制回写剪贴板 → 抑制下一次剪贴板触发（本次复制不要唤醒弹条）
    emitter.on({ eventId: 4009 }, () => {
      this.watcher.suppressNext();
    });

    // 需求 24-2：主窗口 ESC → 隐藏主窗口（Index 页面 onKeyEvent 发出）
    emitter.on({ eventId: 2110 }, () => {
      hilog.info(DOMAIN, TAG, 'esc on main window -> hide');
      this.hideMainWindow();
    });

    // 需求 24 系列：通用选择菜单（多目标 / 地图 / 词典 / 大小写 / 整理）
    emitter.on({ eventId: EVENT_PICK_MENU }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const title: string = rec['title'];
      const mode: string = rec['mode'];
      const actionKey: string = rec['actionKey'];
      const rowsJson: string = rec['rows'];
      let rows: ToolRow[] = [];
      try {
        rows = JSON.parse(rowsJson) as ToolRow[];
      } catch (e) {
        rows = [];
      }
      // ToolRow → PickRow 结构兼容（字段同名）
      const pickRows: PickRow[] = [];
      for (let i = 0; i < rows.length; i++) {
        pickRows.push({ label: rows[i].label, value: rows[i].value, sub: rows[i].sub });
      }
      this.bar.showPickMenu(this.context, title, pickRows, mode, actionKey);
    });

    // 需求 24-0：分享面板收起 → 全部弹层收敛
    emitter.on({ eventId: EVENT_SHARE_DISMISS }, () => {
      hilog.info(DOMAIN, TAG, 'share dismissed -> hide all overlays');
      this.bar.hideAllExceptBar();
    });

    // 需求 25-2：全局 ESC → 弹层栈逐层退出（PickView/UnitConvView/LargeTypeView 的 onKeyEvent 发出）
    emitter.on({ eventId: EVENT_ESC }, () => {
      hilog.info(DOMAIN, TAG, 'global esc -> layer stack');
      this.bar.handleEsc(this.context);
    });

    // 托盘面板「打开设置」
    emitter.on({ eventId: 4002 }, () => {
      this.openMainWindow();
    });

    // 托盘面板「退出」（需求 13-3）：与菜单 exit 同款路径
    emitter.on({ eventId: 4011 }, () => {
      TrayService.teardown(this.context);
      this.context.terminateSelf();
    });

    // 分享时把主窗口调到前台（需求 21-1：点分享 → 主窗口回前台 + 分享菜单一同显示）
    emitter.on({ eventId: 4013 }, () => {
      hilog.info(DOMAIN, TAG, 'bring main window to front for share');
      this.openMainWindow();
    });

    // 划词服务（需求 22）：任意应用选中文字 + CTRL → 系统划词服务取文本直达弹条
    // （内容不写入公共剪贴板，与剪贴板监听路径并存互补）
    emitter.on({ eventId: 4200 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const text: string = rec['text'];
      if (text === undefined || text.length === 0) {
        return;
      }
      const x2: number = Number(rec['x2']);
      const y2: number = Number(rec['y2']);
      const x1: number = Number(rec['x1']);
      const y1: number = Number(rec['y1']);
      hilog.info(DOMAIN, TAG, 'selection text via service len=%{public}d', text.length);
      if (this.suspended) {
        return;
      }
      const sel: SelAnchor = { x1: x1, y1: y1, x2: x2, y2: y2 };
      this.bar.show(this.context, text, sel);
    });

    // 需求 24-3：记录多屏情况（跨设备协同窗口可能挂在虚拟屏上，弹条默认主屏）
    try {
      const disp = display.getDefaultDisplaySync();
      hilog.info(DOMAIN, TAG, 'display: w=%{public}d h=%{public}d id=%{public}d', disp.width, disp.height, disp.id);
      display.getAllDisplays((err: BusinessError, ds: Array<display.Display>) => {
        if (ds.length > 1) {
          hilog.warn(DOMAIN, TAG, 'multi displays detected: %{public}d (collab window may live on another display)', ds.length);
        }
      });
    } catch (eD) {
      // 单屏设备
    }

    // 托盘右键菜单（TrayService 的 rightMenuClick 事件转发，menuCode 携带）
    emitter.on({ eventId: 4010 }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const code: string = rec['menuCode'];
      if (code !== undefined && code.length > 0) {
        this.handleMenuCode(code);
      }
    });

    // 生僻字拼音数据预载
    PinyinService.init(this.context);

    // 用户设置加载（调试开关/插件启停，AppStorage 广播给 Index/FloatBar/TrayPanel）
    SettingsService.init(this.context);

    // 托盘菜单点击（menuAction 带回 want.parameters.menuCode）
    const code: string | undefined = want.parameters?.menuCode as string | undefined;
    if (code !== undefined && code.length > 0) {
      this.handleMenuCode(code);
    }
  }

  /** 新实例被拉起（应用已存在时点托盘菜单） */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const code: string | undefined = want.parameters?.menuCode as string | undefined;
    if (code !== undefined && code.length > 0) {
      this.handleMenuCode(code);
    }
  }

  private handleMenuCode(code: string): void {
    hilog.info(DOMAIN, TAG, 'tray menu code=%{public}s', code);
    if (code === 'open') {
      this.openMainWindow();
    } else if (code === 'pause') {
      this.suspended = !this.suspended;
      hilog.info(DOMAIN, TAG, 'suspended=%{public}s', String(this.suspended));
    } else if (code === 'exit') {
      TrayService.teardown(this.context);
      this.context.terminateSelf();
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.stage = windowStage;
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', err.message);
        return;
      }
      hilog.info(DOMAIN, TAG, 'Index loaded');
    });

    // 关窗策略（需求 14-2）：windowWillClose 拦截 → 彻底销毁主窗口，仅保留托盘图标；
    // 无论任务栏/桌面均不再显示窗口，托盘「打开主窗口」可重建。

    // 1. 绑定上下文（权限申请需要）
    this.watcher.bindContext(this.context);
    // 2. 注册回调：剪贴板变化 → 弹条
    this.watcher.setListener(this);
    // 3. 启动监听
    this.watcher.start();
    // 4. 挂托盘图标（状态栏右下角，关窗后程序驻留于此）
    TrayService.setup(this.context);
    // 5. 申请常驻后台（长时任务）
    this.startKeepAlive();
    // 6. 关窗拦截（需求 14-2）：点关闭 → 拦截并销毁主窗口，仅留托盘图标
    this.setupCloseIntercept(windowStage);
  }

  /** 关窗拦截：windowWillClose → 阻住系统默认关闭，再主动销毁窗口以实现「完全隐藏」 */
  private setupCloseIntercept(windowStage: window.WindowStage): void {
    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}s', err.message);
        return;
      }
      this.mainWin = win;
      this.winClosed = false;
      // 需求 26-0：分享面板打开期间主窗口失焦 → 收敛全部弹层并隐藏主窗口。
      // ShareKit 无 close API，分享面板绑定在宿主窗口上，minimize 主窗口即可带走面板。
      try {
        win.on('windowEvent', (event: window.WindowEventType) => {
          if (event !== window.WindowEventType.WINDOW_INACTIVE) {
            return;
          }
          hilog.info(DOMAIN, TAG, 'main window inactive (shareOpen=%{public}s)', String(isSharePanelOpen()));
          if (this.shareBlurTimer >= 0) {
            clearTimeout(this.shareBlurTimer);
          }
          if (!isSharePanelOpen()) {
            return;
          }
          // 800ms 防抖：面板拉起瞬间可能短暂夺焦，真在别处点击时才收敛
          this.shareBlurTimer = setTimeout(() => {
            this.shareBlurTimer = -1;
            if (!isSharePanelOpen()) {
              return; // 面板已被分享/关闂自然 dismiss
            }
            hilog.info(DOMAIN, TAG, 'blur while share open -> hide all + main window');
            this.bar.hideAllExceptBar();
            this.hideMainWindow();
          }, 800);
        });
        hilog.info(DOMAIN, TAG, 'windowEvent listener registered (share blur guard)');
      } catch (eW) {
        const errW = eW as BusinessError;
        hilog.warn(DOMAIN, TAG, 'windowEvent register failed: code=%{public}d', errW.code);
      }
      try {
        win.on('windowWillClose', () => {
          return new Promise<boolean>((resolve: (v: boolean) => void) => {
            resolve(true);
            // 需求 20-1（正规做法）：拦截系统关闭，延迟到关闭事务结束后隐藏窗口——
            // minimize 保留窗口对象（不销毁、恢复不闪），随后再尝试退后台
            setTimeout(() => {
              this.hideMainWindow();
            }, 150);
          });
        });
        hilog.info(DOMAIN, TAG, 'windowWillClose intercept registered');
      } catch (e) {
        const err2 = e as BusinessError;
        hilog.warn(DOMAIN, TAG, 'windowWillClose register failed: code=%{public}d %{public}s',
          err2.code, err2.message);
      }
    });
  }

  /**
   * 需求 20-1（按用户指导的正规做法）：隐藏主窗口——minimize() 保留窗口对象、随时可恢复；
   * 不再销毁窗口（销毁后要重新 loadContent，托盘点击恢复会闪）。
   * 随后调 moveAbilityToBackground() 退后台（要求 Ability 在前台；不支持的场景返回
   * Operation not supported，静默忽略）。窗口对象保留在 this.mainWin，恢复走 restore()/showWindow()。
   */
  private hideMainWindow(): void {
    const win: window.Window | null = this.mainWin;
    if (win === null) {
      return;
    }
    this.winClosed = true; // 先置位：onForeground 守卫据此阻止系统把主窗带回来
    try {
      win.minimize();
      hilog.info(DOMAIN, TAG, 'main window minimized (hidden, restorable)');
    } catch (e) {
      const err = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'minimize failed: code=%{public}d %{public}s', err.code, err.message);
      try {
        win.moveWindowTo(-10000, -10000);
      } catch (e2) {
        // 兜底失败不阻塞
      }
    }
    // 退后台（支持的设备生效；2in1 模拟器返回 16000061，静默忽略）
    this.context.moveAbilityToBackground().then(() => {
      hilog.info(DOMAIN, TAG, 'ability moved to background');
    }).catch((e3: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'moveAbilityToBackground not supported: code=%{public}d', e3.code);
    });
  }

  /**
   * 打开主窗口（需求 20-1）：优先 restore()/showWindow() 恢复被隐藏的窗口——
   * 窗口对象还在，不重建、恢复不闪；再用 startAbility 前台化（singleton 同实例）。
   * 自启动路径携带 excludeFromDock/excludeFromRecent（WindowCreateParams，需绑定托盘图标——
   * TrayService 已挂状态栏图标），若系统需新建窗口则不在 Dock/多任务中心显示。
   */
  private openMainWindow(): void {
    this.winClosed = false;
    const win: window.Window | null = this.mainWin;
    if (win !== null) {
      win.restore().then(() => {
        hilog.info(DOMAIN, TAG, 'main window restored (from minimize)');
      }).catch((e0: BusinessError) => {
        // 非最小化状态时 restore 可能报错，忽略，showWindow 兜底
        hilog.warn(DOMAIN, TAG, 'restore not applicable: %{public}s', e0.message);
      });
      win.showWindow().then(() => {
        hilog.info(DOMAIN, TAG, 'main window shown');
      }).catch((e1: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'showWindow failed: %{public}s', e1.message);
      });
    } else {
      // 兜底：窗口不存在（异常路径）→ loadContent 重建
      const stage: window.WindowStage | null = this.stage;
      if (stage !== null) {
        try {
          stage.loadContent('pages/Index', (err: BusinessError) => {
            if (err.code !== 0) {
              hilog.error(DOMAIN, TAG, 'recreate main window failed: %{public}s', err.message);
              return;
            }
            hilog.info(DOMAIN, TAG, 'main window recreated');
            this.setupCloseIntercept(stage);
          });
        } catch (e2) {
          const err2 = e2 as BusinessError;
          hilog.warn(DOMAIN, TAG, 'loadContent throw: %{public}s', err2.message);
        }
      }
    }
    // 前台化（singleton 同实例；若系统需新建窗口则带 Dock 排除参数）
    const opts: StartOptions = {
      windowCreateParams: {
        excludeFromDock: true,
        excludeFromRecent: true
      }
    };
    this.context.startAbility({
      bundleName: this.context.abilityInfo.bundleName,
      abilityName: this.context.abilityInfo.name
    }, opts).catch(() => {
    });
  }

  /** ClipTextListener 实现：拿到文本后弹条（若已知选区坐标则定位到选区上方） */
  onClipText(text: string): void {
    if (this.suspended) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'clip text len=%{public}d', text.length);
    this.bar.show(this.context, text, this.lastSel);
  }

  setSuspended(value: boolean): void {
    this.suspended = value;
  }

  isSuspended(): boolean {
    return this.suspended;
  }

  getBarController(): FloatBarController {
    return this.bar;
  }

  getWatcher(): ClipWatcher {
    return this.watcher;
  }

  /** 长时任务：让进程在后台不被回收（依赖 module.json5 的 backgroundModes） */
  private async startKeepAlive(): Promise<void> {
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(
        this.context,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER,
        agent
      );
      hilog.info(DOMAIN, TAG, 'background running started');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'startBackgroundRunning failed: code=%{public}d msg=%{public}s', err.code, err.message);
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageDestroy (main window closed, process should stay for tray)');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'onBackground');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'onForeground');
    // 需求 17-4：用户已关闭主窗口时，任何前台化（分享面板等）都不得把主窗口带出来。
    // 若系统恢复了最小化窗口（destroy 失败时的 minimize 兑底路径），在此再次隐藏。
    if (this.winClosed && this.mainWin !== null) {
      hilog.info(DOMAIN, TAG, 'foreground brought back closed window, hide again');
      this.hideMainWindow();
    }
  }

  onDestroy(): void {
    this.watcher.stop();
    backgroundTaskManager.stopBackgroundRunning(this.context).catch((e: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'stopBackgroundRunning failed: %{public}s', e.message);
    });
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}