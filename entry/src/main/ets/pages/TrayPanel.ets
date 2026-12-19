import { emitter } from '@kit.BasicServicesKit';
import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PluginRegistry, BarAction } from '../services/PluginRegistry';
import { SettingsService } from '../services/SettingsService';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';
/** 托盘弹窗关闭自身事件（本扩展进程内生效） */
const EVENT_CLOSE_PANEL: number = 4003;

/**
 * 托盘弹出操作面板（需求 13-3，风格仿 PopClip 设置）
 * 内容：调试开关 + 插件启停列表 + 打开主窗口/退出。
 * 插件开关经 AppStorage 'disabledPlugins' 广播，FloatBar 实时重排不渲染已关插件。
 */
@Entry
@Component
struct TrayPanel {
  /** 已禁用插件 JSON（与主进程 AppStorage 同步；本进程独立 init 读偏好兜底） */
  @StorageLink('disabledPlugins') disabledJson: string = '[]';
  /** 调试开关：隐藏「不适用」插件 */
  @StorageLink('hideInapplicable') debugHide: boolean = false;
  private plugins: BarAction[] = PluginRegistry.getActions();

  aboutToAppear(): void {
    // 扩展进程独立于主进程：自行加载偏好，保证开关初始状态正确
    SettingsService.init(getContext(this) as common.UIAbilityContext);
  }

  private pluginOn(key: string): boolean {
    return SettingsService.disabledKeys().indexOf(key) < 0;
  }

  private closeSelf(): void {
    emitter.emit({ eventId: EVENT_CLOSE_PANEL });
  }

  /**
   * 需求 14-1：扩展进程与主进程的 emitter 不互通，操作一律用 startAbility 带 menuCode 参数跨进程送达
   */
  private sendMenuCode(code: string): void {
    const ctx: common.UIExtensionContext = getContext(this) as common.UIExtensionContext;
    const want: Want = {
      bundleName: 'com.sky.clipbar',
      abilityName: 'EntryAbility',
      parameters: { 'menuCode': code }
    };
    ctx.startAbility(want).catch((e: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'panel startAbility %{public}s failed: %{public}s', code, e.message);
    });
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text('ClipBar 设置')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1A1A1A')
          .layoutWeight(1)
        Text('✕')
          .fontSize(14)
          .fontColor('#8A8A8A')
          .padding({ left: 8, right: 2, top: 2, bottom: 2 })
          .onClick(() => {
            this.closeSelf();
          })
      }
      .width('100%')
      .padding({ bottom: 8 })

      // 调试开关
      Row() {
        Column({ space: 2 }) {
          Text('调试模式').fontSize(13).fontColor('#1A1A1A')
          Text('隐藏「当前内容不适用」的插件图标')
            .fontSize(11)
            .fontColor('#9A9A9A')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.debugHide })
          .selectedColor('#1A1A1A')
          .onChange((on: boolean) => {
            SettingsService.setHideInapplicable(on);
            hilog.info(DOMAIN, TAG, 'panel debug toggle -> %{public}s', String(on));
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 10 })

      Divider().color('#14000000')

      // 插件启停列表
      Scroll() {
        Column() {
          ForEach(this.plugins, (item: BarAction) => {
            Row() {
              if (item.icon !== null) {
                Image(item.icon)
                  .width(18)
                  .height(18)
                  .objectFit(ImageFit.Contain)
                  .opacity(this.pluginOn(item.key) ? 1 : 0.35)
              } else {
                SymbolGlyph(item.symbol !== null ? item.symbol : $r('sys.symbol.plus'))
                  .fontSize(18)
                  .fontColor([this.pluginOn(item.key) ? '#1A1A1A' : '#B0B0B0'])
              }
              Text(item.title)
                .fontSize(13)
                .fontColor('#1A1A1A')
                .margin({ left: 10 })
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.pluginOn(item.key) })
                .selectedColor('#1A1A1A')
                .onChange((on: boolean) => {
                  SettingsService.setPluginEnabled(item.key, on);
                  hilog.info(DOMAIN, TAG, 'panel plugin %{public}s -> %{public}s', item.key, String(on));
                })
            }
            .width('100%')
            .height(34)
          }, (item: BarAction) => item.key)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Divider().color('#14000000')

      // 底部操作
      Row({ space: 10 }) {
        Button('打开主窗口')
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .backgroundColor('#1A1A1A')
          .fontColor('#FFFFFF')
          .onClick(() => {
            this.sendMenuCode('open');
            this.closeSelf();
          })
        Button('退出')
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .backgroundColor('#F0F0F2')
          .fontColor('#C0392B')
          .onClick(() => {
            this.sendMenuCode('exit');
            this.closeSelf();
          })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor('#F2FFFFFF')
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
  }
}
