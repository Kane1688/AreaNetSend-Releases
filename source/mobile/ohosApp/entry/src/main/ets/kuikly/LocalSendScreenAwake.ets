import window from '@ohos.window';
import { nativeErrorCode, transportTrace } from './LocalSendDiagnostics';

interface ScreenWindow {
  token: number;
  window: window.Window;
  foreground: boolean;
  previous: boolean;
}

/** Foreground window lease only; this never starts a background task or changes system settings. */
export class LocalSendScreenAwake {
  private static sequence: number = 0;
  private static current: ScreenWindow | null = null;
  private static applied: ScreenWindow | null = null;
  private static owners: Set<string> = new Set();
  private static work: Promise<void> = Promise.resolve();

  static attach(mainWindow: window.Window, foreground: boolean): number {
    const token = ++LocalSendScreenAwake.sequence;
    LocalSendScreenAwake.current = { token: token, window: mainWindow, foreground: foreground, previous: false };
    LocalSendScreenAwake.enqueue();
    return token;
  }

  static foreground(token: number, foreground: boolean): void {
    const current = LocalSendScreenAwake.current;
    if (current === null || current.token !== token) return;
    current.foreground = foreground;
    LocalSendScreenAwake.enqueue();
  }

  static detach(token: number): void {
    if (LocalSendScreenAwake.current?.token !== token) return;
    LocalSendScreenAwake.current = null;
    LocalSendScreenAwake.enqueue();
  }

  static update(owner: string, active: boolean): Promise<void> {
    if (active) LocalSendScreenAwake.owners.add(owner);
    else LocalSendScreenAwake.owners.delete(owner);
    return LocalSendScreenAwake.enqueue();
  }

  private static enqueue(): Promise<void> {
    const work = LocalSendScreenAwake.work.catch((_error: Error): void => {})
      .then(() => LocalSendScreenAwake.reconcile());
    LocalSendScreenAwake.work = work;
    return work;
  }

  private static async reconcile(): Promise<void> {
    while (true) {
      const target = LocalSendScreenAwake.current;
      const wanted = target !== null && target.foreground && LocalSendScreenAwake.owners.size > 0;
      const applied = LocalSendScreenAwake.applied;
      if (applied !== null && (applied !== target || !wanted)) {
        try {
          await applied.window.setWindowKeepScreenOn(applied.previous);
          LocalSendScreenAwake.applied = null;
          transportTrace('', 0, 'screenKeepOnReleased');
        } catch (error) {
          const code = nativeErrorCode(error as Error);
          // A destroyed window cannot retain a screen-on request. Other failures may retry on the next transition.
          transportTrace('', 0, 'screenKeepOnReleaseFailed', 0, 0, false, code);
          if (code === 1300002) {
            LocalSendScreenAwake.applied = null;
            continue;
          }
          return;
        }
        continue;
      }
      if (!wanted || target === null || applied === target) return;
      try {
        target.previous = target.window.getWindowProperties().isKeepScreenOn;
        await target.window.setWindowKeepScreenOn(true);
        LocalSendScreenAwake.applied = target;
        transportTrace('', 0, 'screenKeepOnEnabled');
      } catch (error) {
        transportTrace('', 0, 'screenKeepOnEnableFailed', 0, 0, false, nativeErrorCode(error as Error));
        return;
      }
      // Re-read foreground, ownership and window identity after the asynchronous OS call.
    }
  }
}
