import Want from '@ohos.app.ability.Want';
import { systemShare } from '@kit.ShareKit';
import uniformTypeDescriptor from '@ohos.data.uniformTypeDescriptor';
import { LocalSendFiles, NativeFile } from './LocalSendFiles';
import { NativeEvent, NativeResult } from './LocalSendWire';

/** OS share intents stay unread until the shared module is ready to accept imports. */
export class LocalSendShareInbox {
  private static listener: NativeEvent | null = null;
  private static pending: NativeResult[] = [];
  private static pendingWants: Want[] = [];
  static attach(listener: NativeEvent): void {
    LocalSendShareInbox.listener = listener;
    for (const event of LocalSendShareInbox.pending) listener(event);
    LocalSendShareInbox.pending = [];
    const wants = LocalSendShareInbox.pendingWants;
    LocalSendShareInbox.pendingWants = [];
    for (const want of wants) LocalSendShareInbox.startImport(want);
  }
  static detach(): void { LocalSendShareInbox.listener = null; }
  private static emit(event: NativeResult): void {
    if (LocalSendShareInbox.listener !== null) LocalSendShareInbox.listener(event);
    else LocalSendShareInbox.pending.push(event);
  }
  static receive(want: Want): void {
    if (want.action !== 'ohos.want.action.sendData') return;
    if (LocalSendShareInbox.listener === null) {
      LocalSendShareInbox.pendingWants.push(want);
      return;
    }
    LocalSendShareInbox.startImport(want);
  }
  private static startImport(want: Want): void {
    LocalSendShareInbox.importWant(want).then((event: NativeResult) => LocalSendShareInbox.emit(event)).catch((error: Error) => {
      LocalSendShareInbox.emit({ type: 'shareError', ok: false, code: 'share_import_failed', message: error.message || String(error) });
    });
  }
  private static async importWant(want: Want): Promise<NativeResult> {
    let records: systemShare.SharedRecord[] = [];
    try { records = (await systemShare.getSharedData(want)).getRecords(); } catch (_) {}
    const files: NativeFile[] = []; const texts: string[] = [];
    for (const record of records) {
      if (record.content) texts.push(record.content);
      if (record.uri) {
        let name = record.title || decodeURIComponent(record.uri.substring(record.uri.lastIndexOf('/') + 1)).split('?')[0];
        if (name.lastIndexOf('.') < 0) {
          try { name += uniformTypeDescriptor.getTypeDescriptor(record.utd).filenameExtensions[0] || ''; } catch (_) {}
        }
        files.push(await LocalSendFiles.importSharedFile(record.uri, name));
      }
    }
    if (!records.length) {
      const parameters = want.parameters;
      const text = parameters?.['ohos.extra.param.key.TEXT'] as string | undefined;
      if (text) texts.push(text);
      const uris = parameters?.['ability.params.stream'] as string[] | undefined;
      const extra = parameters?.['ohos.extra.param.key.STREAM'] as string[] | undefined;
      const sources = uris || extra || (want.uri ? [want.uri] : []);
      for (const uri of sources) files.push(await LocalSendFiles.importSharedFile(uri));
    }
    if (!files.length && !texts.length) throw new Error('share_content_unavailable');
    return { type: 'filesShared', ok: true, files: files, text: texts.join('\n') };
  }
}
