import { KuiklyRenderBaseView, KuiklyRenderCallback, KRAny } from '@kuikly-open/render';
import { ComponentContent } from '@ohos.arkui.node';
import { UIContext } from '@ohos.arkui.UIContext';
import { LocalSendFiles } from './LocalSendFiles';
import { NativeResult } from './LocalSendWire';

/** Real ArkUI security control. Layout, descriptions and import decisions belong to shared. */
@Observed
export class LocalSendPasteView extends KuiklyRenderBaseView {
  static readonly VIEW_NAME: string = 'LocalSendPasteView';
  foreground: number = 0xFF000000;
  background: number = 0xFFFFFFFF;
  iconSize: number = 22;
  cornerRadius: number = 10;
  busy: boolean = false;
  private destroyed: boolean = false;
  private generation: number = 0;
  private session: number = 0;
  private pending: number = 0;
  private timer: number = -1;
  private result: KuiklyRenderCallback | null = null;

  setProp(key: string, value: KRAny | KuiklyRenderCallback): boolean {
    if (this.destroyed) return false;
    if (key === 'pasteResult') {
      if (typeof value !== 'function') return false;
      if (this.result !== value) this.cancelPending();
      this.result = value as KuiklyRenderCallback;
      this.updateArkUI();
      return true;
    }
    if (key === 'pasteSession') {
      if (typeof value !== 'number' && typeof value !== 'string') return false;
      const session = Number(value);
      if (!Number.isSafeInteger(session)) return false;
      if (this.session !== session) this.cancelPending();
      this.session = session;
      return true;
    }
    if (key === 'pasteForeground' || key === 'pasteBackground' ||
      key === 'pasteIconSize' || key === 'pasteCornerRadius') {
      if (typeof value !== 'number' && typeof value !== 'string') return false;
      const number = Number(value);
      if (key === 'pasteIconSize') {
        if (!Number.isFinite(number) || number < 16 || number > 24) return false;
        this.iconSize = number;
      } else if (key === 'pasteCornerRadius') {
        if (!Number.isFinite(number) || number < 0 || number > 18) return false;
        this.cornerRadius = number;
      } else {
        // Shared supplies opaque colors; never turn a security button into a hidden hit target.
        if (!Number.isInteger(number) || number < 0xFF000000 || number > 0xFFFFFFFF) return false;
        if (key === 'pasteForeground') this.foreground = number; else this.background = number;
      }
      this.updateArkUI();
      return true;
    }
    return super.setProp(key, value);
  }

  paste(result: PasteButtonOnClickResult): void {
    if (this.destroyed || this.busy || this.session < 0 || this.result === null) return;
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      this.result?.({ ok: false, code: 'clipboard_unavailable' }); return;
    }
    this.busy = true;
    const generation = ++this.generation;
    this.pending = generation;
    // End the visible request once; a late SDK completion is ignored, not reported as an OS cancellation.
    this.timer = setTimeout(() => this.finish(generation, { ok: false, code: 'clipboard_unavailable' }), 35000);
    this.updateArkUI();
    try {
      // Invoke immediately inside the successful real click, without waiting on a shared/module round trip.
      LocalSendFiles.readClipboard((): boolean => this.pending === generation && !this.destroyed)
        .then((value: NativeResult) => this.finish(generation, value))
        .catch((_error: Error) => this.finish(generation, { ok: false, code: 'clipboard_unavailable' }));
    } catch (_) { this.finish(generation, { ok: false, code: 'clipboard_unavailable' }); }
  }

  private finish(generation: number, value: NativeResult): void {
    if (this.destroyed || this.pending !== generation || this.generation !== generation) return;
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1; this.pending = 0; this.busy = false;
    this.updateArkUI();
    this.result?.(value);
  }

  private cancelPending(): void {
    this.generation++; this.pending = 0; this.busy = false;
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
  }

  onDestroy(): void {
    this.destroyed = true; this.cancelPending(); this.result = null;
    super.onDestroy();
  }

  createArkUIView(): ComponentContent<KuiklyRenderBaseView> {
    return new ComponentContent<KuiklyRenderBaseView>(this.getUIContext() as UIContext,
      wrapBuilder<[KuiklyRenderBaseView]>(createLocalSendPasteView), this);
  }
}

@Builder
function createLocalSendPasteView(view: KuiklyRenderBaseView) {
  Row() {
    // Keep the actual authorization control visible in the shared shortcut's icon slot.
    PasteButton({ icon: PasteIconStyle.LINES, buttonType: ButtonType.Normal })
      .iconSize((view as LocalSendPasteView).iconSize)
      .iconColor((view as LocalSendPasteView).foreground)
      .backgroundColor((view as LocalSendPasteView).background)
      .borderRadius((view as LocalSendPasteView).cornerRadius)
      .padding(0)
      .width('100%').height('100%')
      .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => (view as LocalSendPasteView).paste(result))
  }.width('100%').height('100%')
}
