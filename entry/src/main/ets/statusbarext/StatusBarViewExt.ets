import StatusBarViewExtensionAbility from '@hms.pcService.StatusBarViewExtensionAbility';
import UIExtensionContentSession from '@ohos.app.ability.UIExtensionContentSession';
import { Want } from '@kit.AbilityKit';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/**
 * 状态栏托盘左键弹窗承载（DeskTopExtensionKit 要求 quickOperation 指向此类型）
 */
export default class StatusBarViewExt extends StatusBarViewExtensionAbility {
  onCreate(): void {
    hilog.info(DOMAIN, TAG, 'StatusBarViewExt onCreate');
  }

  private session: UIExtensionContentSession | null = null;

  onSessionCreate(want: Want, session: UIExtensionContentSession): void {
    hilog.info(DOMAIN, TAG, 'StatusBarViewExt onSessionCreate');
    this.session = session;
    session.loadContent('pages/TrayPanel');
    // 面板请求关闭（TrayPanel emit 4003）
    emitter.off(4003);
    emitter.on({ eventId: 4003 }, () => {
      if (this.session !== null) {
        try {
          this.session.terminateSelf();
        } catch (e) {
          // 忽略
        }
      }
    });
  }

  onSessionDestroy(session: UIExtensionContentSession): void {
    hilog.info(DOMAIN, TAG, 'StatusBarViewExt onSessionDestroy');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'StatusBarViewExt onDestroy');
  }
}