import { pasteboard } from '@kit.BasicServicesKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

/** 剪贴板内容变化回调 */
export interface ClipTextListener {
  onClipText(text: string): void;
}

/**
 * 剪贴板监听器
 * 职责：拿到焦点变化后的文本，去重后抛给上层弹条。
 * 注意：读取剪贴板需要 ohos.permission.READ_PASTEBOARD（user_grant），
 *      首次调用会弹系统授权框，拒绝后必须由用户去设置页手动开启。
 * 需求 24-3：跨设备协同（短信/电话 App 投屏）同步可能延迟，getData 空/失败时重试一次。
 */
export class ClipWatcher {
  private pb: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
  private ctx: common.UIAbilityContext | null = null;
  private started: boolean = false;
  private listener: ClipTextListener | null = null;
  /** 抑制下一次剪贴板触发（如“换算结果复制回写”不应再唤醒弹条） */
  private suppressNextFlag: boolean = false;
  /** 抑制时间窗截止时刻：防止 update 事件与标志位设置的竞态（双保险） */
  private suppressUntil: number = 0;

  /** 标记：下一次剪贴板变化不要弹条（App 自身写回剪贴板时使用） */
  suppressNext(): void {
    this.suppressNextFlag = true;
    this.suppressUntil = Date.now() + 800;
    hilog.info(DOMAIN, TAG, 'next clipboard update will be suppressed');
  }

  /** 绑定 UIAbility 上下文，用于申请权限 */
  bindContext(ctx: common.UIAbilityContext): void {
    this.ctx = ctx;
  }

  setListener(listener: ClipTextListener): void {
    this.listener = listener;
  }

  /** 主动申请剪贴板读取权限，返回是否已授予 */
  async requestPermission(): Promise<boolean> {
    if (this.ctx === null) {
      hilog.warn(DOMAIN, TAG, 'requestPermission: context not bound');
      return false;
    }
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const perms: Permissions[] = ['ohos.permission.READ_PASTEBOARD'];
    try {
      const result = await atManager.requestPermissionsFromUser(this.ctx, perms);
      if (result.authResults.length === 0) {
        return false;
      }
      const granted: boolean = result.authResults[0] === 0;
      hilog.info(DOMAIN, TAG, 'READ_PASTEBOARD granted=%{public}s', String(granted));
      return granted;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'requestPermission failed: %{public}s', err.message);
      return false;
    }
  }

  /** 是否已授权（静默检查，不弹窗） */
  async isGranted(): Promise<boolean> {
    if (this.ctx === null) {
      return false;
    }
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const status = await atManager.checkAccessToken(
        this.ctx.applicationInfo.accessTokenId, 'ohos.permission.READ_PASTEBOARD');
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      return false;
    }
  }

  start(): void {
    if (this.started) {
      return;
    }
    this.started = true;
    this.pb.on('update', () => {
      this.handleUpdate();
    });
    hilog.info(DOMAIN, TAG, 'clipboard watcher started');
  }

  stop(): void {
    if (!this.started) {
      return;
    }
    this.started = false;
    this.pb.off('update');
    hilog.info(DOMAIN, TAG, 'clipboard watcher stopped');
  }

  isStarted(): boolean {
    return this.started;
  }

  private async handleUpdate(): Promise<void> {
    try {
      // 本次变化是 App 自身写回（如换算结果复制）→ 吞掉不弹条
      if (this.suppressNextFlag || Date.now() < this.suppressUntil) {
        this.suppressNextFlag = false;
        hilog.info(DOMAIN, TAG, 'clipboard update suppressed (self write-back)');
        return;
      }
      let text: string = '';
      try {
        const data: pasteboard.PasteData = await this.pb.getData();
        text = data.getPrimaryText();
      } catch (e) {
        // 需求 24-3：跨设备协同场景首次读取可能延迟，300ms 后重试一次
        hilog.warn(DOMAIN, TAG, 'getData first try failed, retry after 300ms');
        await new Promise<void>((r: (v: void) => void) => {
          setTimeout(() => {
            r();
          }, 300);
        });
        try {
          const data2: pasteboard.PasteData = await this.pb.getData();
          text = data2.getPrimaryText();
        } catch (e2) {
          const err2 = e2 as BusinessError;
          hilog.error(DOMAIN, TAG, 'getData retry failed: code=%{public}d msg=%{public}s', err2.code, err2.message);
          return;
        }
      }
      // 空内容（协同同步还没落地）也重试一次
      if (text.length === 0) {
        await new Promise<void>((r: (v: void) => void) => {
          setTimeout(() => {
            r();
          }, 300);
        });
        try {
          const data3: pasteboard.PasteData = await this.pb.getData();
          const t3: string = data3.getPrimaryText();
          if (t3.length > 0) {
            text = t3;
          }
        } catch (e3) {
          return;
        }
      }
      // 过滤空内容、超长内容（避免把整篇文档带进弹条）
      if (text.length === 0 || text.length > 5000) {
        return;
      }
      if (this.listener !== null) {
        this.listener.onClipText(text);
      }
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'handleUpdate failed: code=%{public}d msg=%{public}s', err.code, err.message);
    }
  }

}
