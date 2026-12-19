import SelectionExtensionAbility from '@ohos.selectionInput.SelectionExtensionAbility';
import rpc from '@ohos.rpc';
import { Want } from '@kit.AbilityKit';
import { selectionManager, emitter, BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';
/** 划词文本事件（SelectionExtAbility → EntryAbility，同进程 emitter 直达） */
const EVENT_SELECTION_TEXT: number = 4200;
/** 弹条文本长度防御上限（与剪贴板路径一致） */
const MAX_LEN: number = 5000;

/** onConnect 要求返回 rpc.RemoteObject；系统仅连接保活，无自定义消息 */
class SelectionRemote extends rpc.RemoteObject {
  constructor() {
    super('ClipBarSelectionRemote');
  }
}

/**
 * 划词扩展能力（需求 22，API 24+ 划词服务 / Basic Services Kit）
 *
 * 机制：用户在任意应用用鼠标/触控板选中文本后按 CTRL →
 * 系统划词服务（设置 > 系统 > 智慧划词 中选中的应用）拉起本扩展 →
 * selectionCompleted 上报选区屏幕坐标 → getSelectionContent() 取文本
 * （内容带划词标记，不写入公共剪贴板，不污染用户复制粘贴）→
 * 同进程 emitter 转发给 EntryAbility 弹出工具条（定位到选区终点上方 5px）。
 *
 * 未配置本应用为划词应用、或设备不支持时，回落既有剪贴板监听路径（复制即弹条）。
 */
export default class SelectionExtAbility extends SelectionExtensionAbility {
  private listening: boolean = false;

  onConnect(want: Want): rpc.RemoteObject {
    hilog.info(DOMAIN, TAG, 'selection extension onConnect');
    this.register();
    return new SelectionRemote();
  }

  onDisconnect(): void {
    hilog.info(DOMAIN, TAG, 'selection extension onDisconnect');
    try {
      selectionManager.off('selectionCompleted');
      this.listening = false;
    } catch (e) {
      // 忽略
    }
  }

  private register(): void {
    if (this.listening) {
      return;
    }
    try {
      selectionManager.on('selectionCompleted', (info: selectionManager.SelectionInfo) => {
        hilog.info(DOMAIN, TAG,
          'selection completed: (%{public}d,%{public}d)-(%{public}d,%{public}d) bundle=%{public}s',
          info.startDisplayX, info.startDisplayY, info.endDisplayX, info.endDisplayY, info.bundleName);
        selectionManager.getSelectionContent().then((text: string) => {
          hilog.info(DOMAIN, TAG, 'selection text len=%{public}d', text.length);
          if (text.length === 0 || text.length > MAX_LEN) {
            return;
          }
          const data: emitter.EventData = {
            data: {
              'text': text,
              'x1': String(info.startDisplayX),
              'y1': String(info.startDisplayY),
              'x2': String(info.endDisplayX),
              'y2': String(info.endDisplayY)
            }
          };
          emitter.emit({ eventId: EVENT_SELECTION_TEXT }, data);
        }).catch((e2: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'getSelectionContent failed: %{public}s', e2.message);
        });
      });
      this.listening = true;
      hilog.info(DOMAIN, TAG, 'selection listener registered (extension)');
    } catch (e) {
      const err = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'selection listen failed: code=%{public}d %{public}s', err.code, err.message);
    }
  }
}
