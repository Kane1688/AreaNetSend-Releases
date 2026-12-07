import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import fileShare from '@ohos.fileshare';
import { nativeErrorCode, directoryFailure } from './LocalSendDiagnostics';

export interface DirectoryGrant { uri: string; path: string; }

function withinDirectory(path: string, root: string): boolean {
  return root.length > 0 && (path === root || path.startsWith(`${root}/`));
}

export function validPath(path: string): boolean {
  return path.startsWith('/') && !/[\u0000-\u001f\u007f\\]/.test(path) &&
    !path.split('/').some((part: string) => part === '.' || part === '..');
}

export function privateDirectory(context: common.UIAbilityContext, path: string): boolean {
  return [context.filesDir, context.cacheDir, context.tempDir].some((root: string) =>
    typeof root === 'string' && withinDirectory(path, root.replace(/\/+$/, '')));
}

export function matchingGrant(path: string, grants: string[]): DirectoryGrant | null {
  let match: DirectoryGrant | null = null;
  for (const uri of grants) {
    if (typeof uri !== 'string' || !uri.startsWith('file://') || /[?#]/.test(uri)) continue;
    try {
      const root = new fileUri.FileUri(uri).path.replace(/\/+$/, '');
      if (validPath(root) && withinDirectory(path, root) && (match === null || root.length > match.path.length)) {
        match = { uri: uri, path: root };
      }
    } catch (_) { /* An obsolete grant must not redirect a different file. */ }
  }
  return match;
}

/** Fixed bridge codes only; OS messages may include private paths. */
export function directoryOpenErrorCode(error: Error): string {
  const known = ['directory_private', 'directory_not_found', 'directory_permission_denied'];
  if (known.includes(error.message)) return error.message;
  const code = nativeErrorCode(error);
  if (code === 13900002) return 'directory_not_found';
  if (code === 201 || code === 13900001 || code === 13900012) return 'directory_permission_denied';
  return 'directory_open_failed';
}

/** OS directory navigation only. Does not select a destination, copy, or move files. */
export async function openContainingDirectory(context: common.UIAbilityContext, path: string, grants: string[], downloads: string[] = []): Promise<void> {
  if (!path || (path.includes('://') && !path.startsWith('file://')) ||
    (path.startsWith('file://') && /[?#]/.test(path))) throw new Error('directory_open_failed');
  const isUri = path.startsWith('file://');
  const localPath = isUri ? new fileUri.FileUri(path).path : path;
  if (!validPath(localPath) || localPath.endsWith('/')) throw new Error('directory_open_failed');
  if (privateDirectory(context, localPath)) throw new Error('directory_private');

  const grant = matchingGrant(localPath, grants.concat(downloads));
  if (grant !== null) {
    if (isUri && new fileUri.FileUri(path).authority !== new fileUri.FileUri(grant.uri).authority) {
      throw new Error('directory_permission_denied');
    }
    // Restore only a matching, previously selected directory; no new authorization is requested.
    if (!downloads.includes(grant.uri)) {
      try {
        await fileShare.activatePermission([{ uri: grant.uri,
          operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE }]);
      } catch (error) { directoryFailure('activate', error as Error); throw error as Error; }
    }
  } else if (!isUri) {
    // getUriFromPath is for sandbox paths. Retain the provider from the original public directory grant.
    throw new Error('directory_permission_denied');
  }
  let uri = path;
  if (!isUri && grant !== null) {
    const relative = localPath.substring(grant.path.length + 1);
    uri = `${grant.uri.replace(/\/+$/, '')}/${relative.split('/').map((part: string) => encodeURIComponent(part)).join('/')}`;
  }
  const source = new fileUri.FileUri(uri);
  let directoryUri: string;
  try { directoryUri = source.getFullDirectoryUri(); }
  catch (error) { directoryFailure('resolve', error as Error); throw error as Error; }
  if (!directoryUri.startsWith('file://')) throw new Error('directory_open_failed');
  const directory = new fileUri.FileUri(directoryUri);
  if (directory.authority !== source.authority) throw new Error('directory_permission_denied');
  const directoryPath = directory.path.replace(/\/+$/, '');
  if (!validPath(directoryPath)) throw new Error('directory_open_failed');
  if (privateDirectory(context, directoryPath)) throw new Error('directory_private');
  if (grant !== null && !withinDirectory(directoryPath, grant.path)) throw new Error('directory_permission_denied');
  try { if (!fs.statSync(directoryPath).isDirectory()) throw new Error('directory_not_found'); }
  catch (error) { directoryFailure('stat', error as Error); throw error as Error; }

  // Huawei FAQ: doccenter-dev-faq/faqs-ability-116. Generic viewData/inode-directory has no guaranteed handler.
  try { await context.openLink('filemanager://openDirectory', { appLinkingOnly: false, parameters: { fileUri: directoryUri } }); }
  catch (error) { directoryFailure('launch', error as Error); throw error as Error; }
}
