import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import fileShare from '@ohos.fileshare';
import uniformTypeDescriptor from '@ohos.data.uniformTypeDescriptor';
import { matchingGrant, privateDirectory, validPath } from './LocalSendOpenDirectory';
import { nativeErrorCode } from './LocalSendDiagnostics';

/** The public bridge reports stable codes, never raw errors containing file paths. */
export function fileOpenErrorCode(error: Error): string {
  const known = ['file_unsupported_type', 'file_not_found', 'file_permission_denied'];
  if (known.includes(error.message)) return error.message;
  const code = nativeErrorCode(error);
  if (code === 13900002) return 'file_not_found';
  if (code === 201 || code === 13900001 || code === 13900012 || code === 16000005) return 'file_permission_denied';
  if (code === 16000001) return 'file_no_matching_app';
  return 'file_open_failed';
}

/** Reuse the provider and its grant; getUriFromPath is only defined for app-sandbox files. */
export async function receivedFileUri(context: common.UIAbilityContext, path: string,
  grants: string[], downloads: string[], active: () => boolean): Promise<string> {
  if (!active()) throw new Error('cancelled');
  if (!path || (path.includes('://') && !path.startsWith('file://')) ||
    (path.startsWith('file://') && /[?#]/.test(path))) throw new Error('file_open_failed');
  const isUri = path.startsWith('file://');
  const localPath = isUri ? new fileUri.FileUri(path).path : path;
  if (!validPath(localPath) || localPath.endsWith('/')) throw new Error('file_open_failed');
  const inSandbox = privateDirectory(context, localPath);
  let uri: string;
  if (inSandbox) {
    uri = fileUri.getUriFromPath(localPath);
    if (isUri && new fileUri.FileUri(path).authority !== new fileUri.FileUri(uri).authority) {
      throw new Error('file_permission_denied');
    }
  } else {
    const grant = matchingGrant(localPath, grants.concat(downloads));
    if (grant !== null) {
      if (isUri && new fileUri.FileUri(path).authority !== new fileUri.FileUri(grant.uri).authority) {
        throw new Error('file_permission_denied');
      }
      if (!downloads.includes(grant.uri)) {
        try { await fileShare.activatePermission([{ uri: grant.uri,
          operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE }]); }
        catch (_) { throw new Error('file_permission_denied'); }
        if (!active()) throw new Error('cancelled');
      }
      if (isUri) uri = path;
      else {
        const relative = localPath.substring(grant.path.length + 1);
        uri = `${grant.uri.replace(/\/+$/, '')}/${relative.split('/').map((part: string) => encodeURIComponent(part)).join('/')}`;
      }
    } else if (isUri) uri = path;
    else throw new Error('file_permission_denied');
  }
  if (!fs.statSync(localPath).isFile()) throw new Error('file_not_found');
  return uri;
}

export async function openReceivedFile(context: common.UIAbilityContext, path: string,
  grants: string[], downloads: string[] = [], active: () => boolean = (): boolean => true): Promise<void> {
  const uri = await receivedFileUri(context, path, grants, downloads, active);
  const localPath = path.startsWith('file://') ? new fileUri.FileUri(path).path : path;
  const name = localPath.substring(localPath.lastIndexOf('/') + 1);
  const dot = name.lastIndexOf('.');
  const extension = dot > 0 && dot < name.length - 1 ? name.substring(dot).toLowerCase() : '';
  let type = '';
  let directOpen = false;
  try {
    if (extension) {
      type = uniformTypeDescriptor.getUniformDataTypeByFilenameExtension(extension);
      if (type && type !== 'general.file') {
        const descriptor = uniformTypeDescriptor.getTypeDescriptor(type);
        const mimes = descriptor?.mimeTypes || [];
        directOpen = extension === '.txt' || mimes.some((value: string) => {
          const mime = value.toLowerCase();
          return mime.startsWith('image/') || mime.startsWith('video/');
        });
      } else type = '';
    }
  } catch (_) { type = ''; }
  if (!active()) throw new Error('cancelled');
  const parameters: Record<string, Object> = { 'ability.params.stream': [uri], 'ohos.ability.params.showDefaultPicker': !directOpen };
  if (type) {
    await context.startAbility({ action: 'ohos.want.action.viewData', uri: uri, type: type,
      flags: 0x40000001, parameters: parameters });
  } else {
    // Let the system try the URI suffix; the picker is required even for unknown types.
    await context.startAbility({ action: 'ohos.want.action.viewData', uri: uri,
      flags: 0x40000001, parameters: parameters });
  }
}
