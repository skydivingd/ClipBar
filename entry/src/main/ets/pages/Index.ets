import { abilityAccessCtrl, bundleManager, common, Permissions, Want } from '@kit.AbilityKit';
import { emitter } from '@kit.BasicServicesKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SettingsService, CustomApp, aliasBundles } from '../services/SettingsService';
import { PluginRegistry, BarAction } from '../services/PluginRegistry';
import { SymbolIcons } from '../services/SymbolIcons';
import { FloatBarController } from '../services/FloatBarController';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';
/** 弹条状态事件（FloatBarController 发出） */
const EVENT_STATUS: number = 2002;

/**
 * 常用鸿蒙 App 包名预设（需求 24-4 / 25-4）：
 * 预设取真机形态包名，模拟器/另一命名空间的候选别名见 SettingsService.aliasBundles
 * （如应用市场真机 com.huawei.hmos.appmarket / 模拟器 com.huawei.hmsapp.appgallery）。
 */
const PRESET_APPS: CustomApp[] = [
  { key: 'p_settings', bundle: 'com.huawei.hmos.settings', label: '设置' },
  { key: 'p_calculator', bundle: 'com.huawei.hmos.calculator', label: '计算器' },
  { key: 'p_notes', bundle: 'com.huawei.hmos.notes', label: '备忘录' },
  { key: 'p_calendars', bundle: 'com.huawei.hmos.calendar', label: '日历' },
  { key: 'p_clock', bundle: 'com.huawei.hmos.clock', label: '时钟' },
  { key: 'p_files', bundle: 'com.huawei.hmos.filemanager', label: '文件管理' },
  { key: 'p_browser', bundle: 'com.huawei.hmos.browser', label: '浏览器' },
  { key: 'p_gallery', bundle: 'com.huawei.hmos.photos', label: '图库' },
  { key: 'p_emailapp', bundle: 'com.huawei.hmos.email', label: '邮件' },
  { key: 'p_contact', bundle: 'com.huawei.hmos.contacts', label: '联系人' },
  { key: 'p_music', bundle: 'com.huawei.hmos.musicplayer', label: '音乐' },
  { key: 'p_video', bundle: 'com.huawei.hmos.videoplayer', label: '视频' },
  { key: 'p_appgallery', bundle: 'com.huawei.hmos.appmarket', label: '应用市场' },
  { key: 'p_jd', bundle: 'com.jingdong.app.mall', label: '京东' },
  { key: 'p_taobao', bundle: 'com.taobao.taobao', label: '淘宝' },
  { key: 'p_tiktok', bundle: 'com.ss.android.ugc.aweme', label: '抖音' },
  { key: 'p_pdd', bundle: 'com.xunmeng.pinduoduo', label: '拼多多' },
  { key: 'p_zhihu', bundle: 'com.zhihu.android', label: '知乎' },
  { key: 'p_bilibili', bundle: 'tv.danmaku.bili', label: '哔哩哔哩' },
  { key: 'p_weibo', bundle: 'com.sina.weibo', label: '微博' }
];

@Entry
@Component
struct Index {
  @State status: string = '监听中';
  @State mode: string = '未创建';
  @State granted: boolean = false;
  /** 调试开关（需求 13-1）：双向绑定 AppStorage，持久化由 SettingsService 负责 */
  @StorageLink('hideInapplicable') debugHide: boolean = false;
  /** 需求 24-15：Large Type 显隐 */
  @StorageLink('largetypeEnabled') ltEnabled: boolean = true;
  /** 已禁用插件 JSON（需求 13-3）：变化后刷新列表开关状态 */
  @StorageProp('disabledPlugins') @Watch('onPluginsChanged') disabledJson: string = '[]';
  /** 用户自定义插件顺序（需求 23-1） */
  @StorageProp('pluginOrder') @Watch('onPluginsChanged') orderJson: string = '[]';
  /** 自定义 App 列表（需求 24-4） */
  @StorageProp('customApps') @Watch('onPluginsChanged') customJson: string = '[]';
  /** 自定义 App 添加区：包名/显示名输入 */
  @State inputBundle: string = '';
  @State inputLabel: string = '';
  /** 插件列表（已按用户顺序排列） */
  @State plugins: BarAction[] = [];
  /** 已添加的自定义 App */
  @State customs: CustomApp[] = [];
  /** 地图记忆当前值（需求 24-5） */
  @StorageProp('mapChoice') @Watch('onMapChoiceChanged') mapChoice: string = '';
  @State mapChoiceText: string = '';
  /** 列表版本号：参与 ForEach key，强制重建（规避 ForEach 顺序缓存不刷新，见坑 40） */
  @State rev: number = 0;

  aboutToAppear(): void {
    // 订阅弹条状态事件：跨窗口用 emitter 推送（AppStorage 跨窗口刷新不可靠，已实测踩坑）
    emitter.on({ eventId: EVENT_STATUS }, (data: emitter.EventData) => {
      const d: object | undefined | null = data.data;
      if (d === undefined || d === null) {
        return;
      }
      const rec = d as Record<string, string>;
      const mode: string = rec['mode'];
      const status: string = rec['status'];
      if (mode.length > 0) {
        this.mode = mode;
      }
      if (status.length > 0) {
        this.status = status;
      }
    });
    this.refreshPlugins();
    this.refreshCustoms();
    this.mapChoiceText = this.mapChoiceTextOf(this.mapChoice);
    // 进页面时查询真实的剪贴板授权状态（而非依赖缓存）
    this.refreshPermission();
  }

  private async refreshPermission(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const st = await atManager.checkAccessToken(
        ctx.applicationInfo.accessTokenId, 'ohos.permission.READ_PASTEBOARD');
      this.granted = st === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      this.granted = false;
    }
  }

  private async requestPermission(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const perms: Permissions[] = ['ohos.permission.READ_PASTEBOARD'];
    try {
      const res = await atManager.requestPermissionsFromUser(ctx, perms);
      const ok: boolean = res.authResults.length > 0 && res.authResults[0] === 0;
      this.granted = ok;
      hilog.info(DOMAIN, TAG, 'index requestPermission granted=%{public}s', String(ok));
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'index requestPermission failed: %{public}s', err.message);
    }
  }

  /** 自测：通知 Ability 走真实的弹条创建 + 显示流程 */
  private testShow(): void {
    emitter.emit({ eventId: 2001 });
  }

  private onPluginsChanged(): void {
    this.refreshPlugins();
    this.refreshCustoms();
  }

  private onMapChoiceChanged(): void {
    this.mapChoiceText = this.mapChoiceTextOf(this.mapChoice);
  }

  private mapChoiceTextOf(v: string): string {
    if (v === 'view') {
      return '在地图中查看（记住）';
    }
    if (v === 'nav') {
      return '开始导航（记住）';
    }
    return '每次询问';
  }

  private refreshPlugins(): void {
    this.plugins = PluginRegistry.orderedActions();
    this.rev++;
  }

  private refreshCustoms(): void {
    this.customs = SettingsService.customApps();
  }

  private pluginOn(key: string): boolean {
    return SettingsService.disabledKeys().indexOf(key) < 0;
  }

  /** 上移/下移一位并持久化 */
  private async movePlugin(key: string, delta: number): Promise<void> {
    const moved: boolean = await SettingsService.movePlugin(key, delta, PluginRegistry.defaultKeys());
    if (moved) {
      this.refreshPlugins();
    }
  }

  private async resetOrder(): Promise<void> {
    await SettingsService.resetOrder();
    this.refreshPlugins();
  }

  private hasCustom(bundle: string): boolean {
    for (let i = 0; i < this.customs.length; i++) {
      if (this.customs[i].bundle === bundle) {
        return true;
      }
    }
    return false;
  }

  /**
   * 需求 27-3：安装检查——包名（含别名候选）已安装才允许添加；返回 null=通过，否则返回错误文案
   */
  private async checkBundleInstalled(bundle: string): Promise<string | null> {
    const candidates: string[] = aliasBundles(bundle);
    for (let i = 0; i < candidates.length; i++) {
      try {
        await bundleManager.getBundleInfo(candidates[i], 0);
        return null; // 任一候选已安装即通过
      } catch (e) {
        // 该候选未装
      }
    }
    return `设备未安装 ${bundle}（含别名候选均未检出），已阻止添加`;
  }

  private async addCustom(): Promise<void> {
    const b: string = this.inputBundle.trim();
    if (b.length === 0) {
      return;
    }
    if (!/^[a-zA-Z][a-zA-Z0-9._]*$/.test(b)) {
      FloatBarController.showToast(getContext(this) as common.UIAbilityContext, '包名格式应为 com.xxx.yyy');
      return;
    }
    if (this.hasCustom(b)) {
      FloatBarController.showToast(getContext(this) as common.UIAbilityContext, '该应用已在列表中');
      return;
    }
    // 需求 27-3：测试成功（已安装）才允许添加
    const err: string | null = await this.checkBundleInstalled(b);
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    if (err !== null) {
      FloatBarController.showToast(ctx, err);
      return;
    }
    SettingsService.addCustomApp(b, this.inputLabel.trim()).then(() => {
      this.inputBundle = '';
      this.inputLabel = '';
      this.refreshCustoms();
      this.refreshPlugins();
      FloatBarController.showToast(ctx, `已添加：${this.inputLabel.trim().length > 0 ? this.inputLabel.trim() : b}`);
    });
  }

  /** 行内副标题：一句话说明动作效果（停用时改为「已停用」） */
  private hintOf(item: BarAction): string {
    if (item.type === 'url') {
      return item.key === 'openlink' ? '原样打开链接' : '网页搜索';
    }
    if (item.type === 'mailto') {
      return '拉起邮件应用';
    }
    if (item.type === 'tel') {
      return '拉起拨号';
    }
    if (item.type === 'calendar') {
      return '写入全天日程';
    }
    if (item.type === 'unitconv') {
      return '弹出换算菜单（含汇率）';
    }
    if (item.type === 'sharekit') {
      return '系统分享面板';
    }
    if (item.type === 'map') {
      return '地址 → 地图/导航（可记忆）';
    }
    if (item.type === 'textcase') {
      return '英文大小写四式';
    }
    if (item.type === 'tidy') {
      return '去空行/空格/排序等';
    }
    if (item.type === 'custom') {
      return `自定义 · ${item.targetBundle}`;
    }
    if (item.type === 'largetype') {
      return '全屏大字展示';
    }
    return '';
  }

  /** 插件行图标：优先插件原图；无原图用系统符号（无映射时退回通用符号） */
  @Builder
  pluginIcon(item: BarAction) {
    if (item.icon !== null) {
      Image(item.icon)
        .width(20)
        .height(20)
        .objectFit(ImageFit.Contain)
        .opacity(this.pluginOn(item.key) ? 1 : 0.35)
    } else {
      SymbolGlyph(this.symbolOf(item))
        .fontSize(20)
        .fontColor([this.pluginOn(item.key) ? '#1A1A1A' : '#B0B0B0'])
    }
  }

  private symbolOf(item: BarAction): Resource {
    if (item.symbol !== null) {
      return item.symbol;
    }
    const mapped: Resource | null = SymbolIcons.forKey(item.key);
    return mapped !== null ? mapped : $r('sys.symbol.plus');
  }

  /** 排序按钮（圆形浅底，首/末位自动变灰） */
  @Builder
  moveButton(label: string, enabled: boolean, onTap: () => void) {
    Text(label)
      .fontSize(13)
      .fontColor(enabled ? '#1A1A1A' : '#C8C8C8')
      .width(28)
      .height(28)
      .textAlign(TextAlign.Center)
      .borderRadius(14)
      .backgroundColor(enabled ? '#EDEDF0' : '#F7F7F9')
      .onClick(() => {
        if (enabled) {
          onTap();
        }
      })
  }

  @Builder
  pluginRow(item: BarAction, index: number, total: number) {
    Row() {
      this.pluginIcon(item)
      Column({ space: 1 }) {
        Text(item.title)
          .fontSize(14)
          .fontColor(this.pluginOn(item.key) ? '#1A1A1A' : '#9A9A9A')
        Text(this.pluginOn(item.key) ? this.hintOf(item) : '已停用')
          .fontSize(10)
          .fontColor(this.pluginOn(item.key) ? '#B0B0B0' : '#C0392B')
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)

      this.moveButton('↑', index > 0, () => {
        this.movePlugin(item.key, -1);
      })
      this.moveButton('↓', index < total - 1, () => {
        this.movePlugin(item.key, 1);
      })
      Toggle({ type: ToggleType.Switch, isOn: this.pluginOn(item.key) })
        .selectedColor('#1A1A1A')
        .margin({ left: 8 })
        .onChange((on: boolean) => {
          SettingsService.setPluginEnabled(item.key, on).then(() => {
            this.refreshPlugins();
          });
          hilog.info(DOMAIN, TAG, 'index plugin %{public}s -> %{public}s', item.key, String(on));
        })
    }
    .width('100%')
    .height(52)
  }

  build() {
    Scroll() {
      Column() {
        // 顶部标题
        Column() {
          Text('ClipBar')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1A1A1A')
          Text('复制即用的划词工具条 · 鸿蒙 PC 版')
            .fontSize(13)
            .fontColor('#7A7A7A')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 24, right: 24, top: 32, bottom: 16 })

        // 状态卡片
        Column() {
          Row() {
            Text('运行状态').fontSize(14).fontColor('#8A8A8A').width(96)
            Text(this.status).fontSize(14).fontColor('#1A1A1A').layoutWeight(1)
          }.width('100%').padding({ top: 10, bottom: 10 })

          Divider().color('#10000000')

          Row() {
            Text('窗口模式').fontSize(14).fontColor('#8A8A8A').width(96)
            Text(this.mode)
              .fontSize(14)
              .fontColor(this.mode === '全局悬浮窗' ? '#0A7C42' : '#B26A00')
              .layoutWeight(1)
          }.width('100%').padding({ top: 10, bottom: 10 })

          Divider().color('#10000000')

          Row() {
            Text('剪贴板权限').fontSize(14).fontColor('#8A8A8A').width(96)
            Text(this.granted ? '已授权' : '未授权')
              .fontSize(14)
              .fontColor(this.granted ? '#0A7C42' : '#C0392B')
              .layoutWeight(1)
          }.width('100%').padding({ top: 10, bottom: 10 })

          Divider().color('#10000000')

          // 调试开关（需求 13-1）：打开后弹条隐藏「不适用」插件，仅验证可用插件
          Row() {
            Text('调试模式').fontSize(14).fontColor('#1A1A1A').width(96)
            Text(this.debugHide ? '已隐藏不适用插件' : '不适用插件标红显示')
              .fontSize(14)
              .fontColor(this.debugHide ? '#0A7C42' : '#8A8A8A')
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.debugHide })
              .selectedColor('#1A1A1A')
              .onChange((on: boolean) => {
                SettingsService.setHideInapplicable(on);
                hilog.info(DOMAIN, TAG, 'debug toggle -> %{public}s', String(on));
              })
          }.width('100%').padding({ top: 10, bottom: 10 })

        }
        .width('100%')
        .padding(16)
        .backgroundColor('#F5F5F7')
        .borderRadius(14)
        .margin({ left: 24, right: 24 })

        // 按钮区
        Column({ space: 10 }) {
          Button(this.granted ? '重新申请剪贴板权限' : '授权读取剪贴板')
            .width('100%')
            .height(46)
            .backgroundColor('#1A1A1A')
            .fontColor('#FFFFFF')
            .fontSize(15)
            .onClick(() => {
              this.requestPermission();
            })

          Button('自测弹条')
            .width('100%')
            .height(46)
            .backgroundColor('#FFFFFF')
            .fontColor('#1A1A1A')
            .borderRadius(23)
            .border({ width: 1, color: '#D0D0D0' })
            .fontSize(15)
            .onClick(() => {
              this.testShow();
            })
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 16 })

        // 插件管理（需求 23-1 / 24-15）：启停 + 排序 + Large Type 显隐，弹条实时生效
        Column() {
          Row() {
            Column({ space: 2 }) {
              Text('插件管理').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
              Text('关闭后弹条不再显示该图标；↑↓ 调整顺序，Large Type 固定末位')
                .fontSize(11)
                .fontColor('#9A9A9A')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text('恢复默认')
              .fontSize(12)
              .fontColor('#0A6CD0')
              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
              .onClick(() => {
                this.resetOrder();
              })
          }
          .width('100%')
          .padding({ bottom: 6 })

          ForEach(this.plugins, (item: BarAction, index: number) => {
            this.pluginRow(item, index, this.plugins.length)
            if (index < this.plugins.length - 1) {
              Divider().color('#0F000000').margin({ left: 32 })
            }
          }, (item: BarAction, index: number) => `${item.key}_${index}_${this.rev}`)

          Divider().color('#0F000000').margin({ left: 32, top: 4, bottom: 4 })

          // 需求 24-15：Large Type 独立显隐开关（固定末位，不可排序）
          Row() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(20)
              .fontColor([this.ltEnabled ? '#1A1A1A' : '#B0B0B0'])
              .opacity(0)
            Column({ space: 1 }) {
              Text('Large Type').fontSize(14).fontColor(this.ltEnabled ? '#1A1A1A' : '#9A9A9A')
              Text(this.ltEnabled ? '全屏大字展示（固定末位）' : '已隐藏')
                .fontSize(10)
                .fontColor(this.ltEnabled ? '#B0B0B0' : '#C0392B')
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 12 })
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.ltEnabled })
              .selectedColor('#1A1A1A')
              .onChange((on: boolean) => {
                SettingsService.setBool('largetypeEnabled', on);
                hilog.info(DOMAIN, TAG, 'largetypeEnabled -> %{public}s', String(on));
              })
          }
          .width('100%')
          .height(46)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 8 })
        .backgroundColor('#F5F5F7')
        .borderRadius(14)
        .margin({ left: 24, right: 24, top: 20 })

        // 自定义 App（需求 24-4）：弹条加一个按钮直达指定 App，图标为白字首字，风格统一
        Column() {
          Column({ space: 2 }) {
            Text('自定义 App 按钮').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
            Text('显示为弹条上的白字图标（与系统符号风格统一）；添加后固定在常规动作尾部')
              .fontSize(11)
              .fontColor('#9A9A9A')
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding({ bottom: 8 })

          if (this.customs.length > 0) {
            ForEach(this.customs, (app: CustomApp) => {
              Row() {
                Text(app.label.length > 0 ? app.label.substring(0, 1) : 'A')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .width(28)
                  .height(28)
                  .textAlign(TextAlign.Center)
                  .borderRadius(14)
                  .backgroundColor('#1A1A1A')
                Column({ space: 1 }) {
                  Text(app.label.length > 0 ? app.label : app.bundle)
                    .fontSize(13)
                    .fontColor('#1A1A1A')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(app.bundle)
                    .fontSize(10)
                    .fontColor('#B0B0B0')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 12 })
                .layoutWeight(1)
                Text('删除')
                  .fontSize(12)
                  .fontColor('#C0392B')
                  .padding({ left: 10, right: 2, top: 6, bottom: 6 })
                  .onClick(() => {
                    SettingsService.removeCustomApp(app.key).then(() => {
                      this.refreshCustoms();
                      this.refreshPlugins();
                    });
                  })
              }
              .width('100%')
              .height(48)
            }, (app: CustomApp) => app.key)
            Divider().color('#0F000000').margin({ top: 4, bottom: 8 })
          }

          // 手动输入添加
          Row({ space: 8 }) {
            TextInput({ placeholder: '输入 App 包名，如 com.huawei.hmos.notes' })
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .backgroundColor('#FFFFFF')
              .onChange((v: string) => {
                this.inputBundle = v;
              })
            TextInput({ placeholder: '显示名' })
              .width(88)
              .height(36)
              .fontSize(12)
              .backgroundColor('#FFFFFF')
              .onChange((v: string) => {
                this.inputLabel = v;
              })
            Button('添加')
              .height(36)
              .fontSize(12)
              .backgroundColor('#1A1A1A')
              .onClick(() => {
                this.addCustom();
              })
          }
          .width('100%')

          // 快速添加预设：点击加入
          Text('或快速添加常用 App：')
            .fontSize(11)
            .fontColor('#9A9A9A')
            .width('100%')
            .margin({ top: 10, bottom: 4 })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(PRESET_APPS, (app: CustomApp) => {
              Text(app.label)
                .fontSize(12)
                .fontColor(!this.hasCustom(app.bundle) ? '#1A1A1A' : '#C0C0C0')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .margin(4)
                .borderRadius(14)
                .backgroundColor('#FFFFFF')
                .onClick(async () => {
                  if (this.hasCustom(app.bundle)) {
                    return;
                  }
                  // 需求 27-3：预设也要测试成功（已安装）才允许添加
                  const err: string | null = await this.checkBundleInstalled(app.bundle);
                  const ctxA: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
                  if (err !== null) {
                    FloatBarController.showToast(ctxA, `${app.label}：${err}`);
                    return;
                  }
                  SettingsService.addCustomApp(app.bundle, app.label).then(() => {
                    this.refreshCustoms();
                    this.refreshPlugins();
                    FloatBarController.showToast(ctxA, `已添加：${app.label}`);
                  });
                })
            }, (app: CustomApp) => `${app.key}_${this.customs.length}`)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 12 })
        .backgroundColor('#F5F5F7')
        .borderRadius(14)
        .margin({ left: 24, right: 24, top: 12 })

        // 地图选择记忆（需求 24-5）
        Column() {
          Row() {
            Column({ space: 2 }) {
              Text('地图操作记忆').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
              Text(`当前：${this.mapChoiceText}。点地图图标时按记忆直接执行`)
                .fontSize(11)
                .fontColor('#9A9A9A')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text('清除记忆')
              .fontSize(12)
              .fontColor('#0A6CD0')
              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
              .onClick(() => {
                SettingsService.clearMapChoice().then(() => {
                  this.mapChoiceText = this.mapChoiceTextOf('');
                });
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor('#F5F5F7')
        .borderRadius(14)
        .margin({ left: 24, right: 24, top: 12 })

        // 使用说明
        Column({ space: 6 }) {
          Text('使用方式').fontSize(13).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
          Text('1. 点右上角关闭或按 ESC：窗口隐藏，托盘图标驻留；单击或右键托盘图标重新打开')
            .fontSize(12).fontColor('#7A7A7A')
          Text('2. 在任意应用里复制一段文字，工具条自动弹出')
            .fontSize(12).fontColor('#7A7A7A')
          Text('3. 点条外任意位置或按 ESC 收起；Large Type 支持空格翻页')
            .fontSize(12).fontColor('#7A7A7A')
          Text('4. 文本含多个链接/邮箱/电话/度量衡时，点击动作可选择目标片段')
            .fontSize(12).fontColor('#7A7A7A')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 24, right: 24, top: 22, bottom: 10 })

        // 关于（需求 28-4：作者与 bug 反馈邮箱）
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Image($r('app.media.foreground'))
              .width(34)
              .height(34)
              .borderRadius(8)
            Column({ space: 2 }) {
              Text('ClipBar').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
              Text('v1.0.0 · 划词工具条').fontSize(11).fontColor('#9A9A9A')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')

          Divider().color('#EAEAEA').strokeWidth(1)

          Row() {
            Text('作者').fontSize(12).fontColor('#7A7A7A')
            Text('sky').fontSize(12).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
              .margin({ left: 12 })
            Blank()
            Text('bug 反馈：')
              .fontSize(12)
              .fontColor('#7A7A7A')
            Text('skydiving@qq.com')
              .fontSize(12)
              .fontColor('#0A6CD0')
              .onClick(() => {
                // 点击邮箱：拉起邮件应用（mailto，收件人已填）
                const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
                ctx.startAbility({
                  action: 'ohos.want.action.sendData',
                  uri: 'mailto:skydiving@qq.com?subject=ClipBar%20Bug%E5%8F%8D%E9%A6%88'
                } as Want).catch(() => {
                  // 无邮件应用时静默；用户可手动复制邮箱
                });
              })
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 24, right: 24, top: 8, bottom: 32 })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
    .backgroundColor('#FFFFFF')
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => {
      // 需求 24-2：主窗口 ESC → 隐藏主窗口（emit 转 EntryAbility.minimize）
      if (event.type === KeyType.Down && event.keyCode === 2070) {
        hilog.info(DOMAIN, TAG, 'esc on index page');
        emitter.emit({ eventId: 2110 });
      }
    })
  }
}
