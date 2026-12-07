import window from '@ohos.window';

interface WindowTarget {
  token: number;
  window: window.Window;
}

interface BarAppearance {
  background: string;
  content: string;
}

/** Project colors come from shared. ArkUI paints the edges; the window adjusts system icons. */
export class LocalSendSystemBars {
  private static sequence: number = 0;
  private static target: WindowTarget | null = null;
  private static appearance: BarAppearance | null = null;
  private static listeners: Set<(background: string) => void> = new Set();
  private static work: Promise<boolean> = Promise.resolve(true);

  static attach(mainWindow: window.Window): number {
    const token = ++LocalSendSystemBars.sequence;
    LocalSendSystemBars.target = { token: token, window: mainWindow };
    LocalSendSystemBars.appearance = null;
    return token;
  }

  static detach(token: number): void {
    if (LocalSendSystemBars.target?.token !== token) return;
    LocalSendSystemBars.target = null;
    LocalSendSystemBars.appearance = null;
  }

  static observe(listener: (background: string) => void): void {
    LocalSendSystemBars.listeners.add(listener);
    const appearance = LocalSendSystemBars.appearance;
    if (appearance !== null) listener(appearance.background);
  }

  static unobserve(listener: (background: string) => void): void {
    LocalSendSystemBars.listeners.delete(listener);
  }

  static update(background: number, darkIcons: boolean): Promise<boolean> {
    const target = LocalSendSystemBars.target;
    if (target === null) return Promise.resolve(false);
    const color = '#' + (background >>> 0).toString(16).padStart(8, '0');
    const appearance: BarAppearance = { background: color, content: darkIcons ? '#FF20232A' : '#FFFFFFFF' };
    LocalSendSystemBars.appearance = appearance;
    LocalSendSystemBars.listeners.forEach(listener => listener(color));
    return LocalSendSystemBars.apply(target, appearance);
  }

  static reapply(token: number): void {
    const target = LocalSendSystemBars.target;
    const appearance = LocalSendSystemBars.appearance;
    if (target?.token === token && appearance !== null) LocalSendSystemBars.apply(target, appearance);
  }

  private static apply(target: WindowTarget, appearance: BarAppearance): Promise<boolean> {
    const next = LocalSendSystemBars.work.then(async (): Promise<boolean> => {
      if (LocalSendSystemBars.target !== target || LocalSendSystemBars.appearance !== appearance) return false;
      try {
        await target.window.setWindowSystemBarProperties({
          statusBarColor: appearance.background,
          navigationBarColor: appearance.background,
          statusBarContentColor: appearance.content,
          navigationBarContentColor: appearance.content
        });
        return LocalSendSystemBars.target === target && LocalSendSystemBars.appearance === appearance;
      } catch (_) {
        return false;
      }
    });
    LocalSendSystemBars.work = next;
    return next;
  }
}
