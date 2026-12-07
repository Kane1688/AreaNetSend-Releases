import ConfigurationConstant from '@ohos.app.ability.ConfigurationConstant';

/** Forwards the system appearance to the active shared page. */
export class LocalSendAppearance {
  private static dark: boolean | undefined = undefined;
  private static listener: ((dark: boolean) => void) | undefined = undefined;

  static update(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    if (colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_DARK &&
        colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) return;
    const dark = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    LocalSendAppearance.dark = dark;
    LocalSendAppearance.listener?.(dark);
  }

  static current(): boolean | undefined { return LocalSendAppearance.dark; }
  static attach(listener: (dark: boolean) => void): void { LocalSendAppearance.listener = listener; }
  static detach(listener: (dark: boolean) => void): void {
    if (LocalSendAppearance.listener === listener) LocalSendAppearance.listener = undefined;
  }
}
