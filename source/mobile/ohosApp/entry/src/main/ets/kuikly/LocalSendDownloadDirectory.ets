import common from '@ohos.app.ability.common';
import picker from '@ohos.file.picker';
import fileUri from '@ohos.file.fileuri';
import fs from '@ohos.file.fs';

export interface DownloadDirectory {
  path: string;
  uri: string;
  useSystemDefault: boolean;
}

function withinDirectory(path: string, root: string): boolean {
  return path === root || path.startsWith(`${root}/`);
}

/** Ask the OS for its app-specific public download directory; never guess a public path. */
export async function resolveDownloadDirectory(context: common.UIAbilityContext, selected: string,
  privateFallback: string): Promise<DownloadDirectory> {
  // A previously selected destination remains authoritative, even if its permission now fails.
  // It must not be silently redirected to another directory.
  if (selected.length > 0) return { path: selected, uri: '', useSystemDefault: false };
  try {
    const options = new picker.DocumentSaveOptions();
    options.pickerMode = picker.DocumentPickerMode.DOWNLOAD;
    // DOWNLOAD returns the system-created Download/<bundle>/ directory with a persistent grant.
    // Unlike normal save mode it neither asks for a filename nor pre-creates a placeholder file.
    const result = await new picker.DocumentViewPicker(context).save(options);
    if (result.length !== 1) throw new Error('download_directory_unavailable');
    const uri = result[0];
    if (!uri.startsWith('file://') || /[?#]/.test(uri)) throw new Error('download_directory_unavailable');
    const decodedUri = decodeURIComponent(uri);
    if (/[\u0000-\u001f\u007f\\]/.test(decodedUri) || decodedUri.split('/').some((part: string) =>
      part === '.' || part === '..')) throw new Error('download_directory_unavailable');
    const source = new fileUri.FileUri(uri);
    const path = source.path.replace(/\/+$/, '');
    if (!source.authority || !path.startsWith('/') || /[\u0000-\u001f\u007f\\]/.test(path) ||
      path.split('/').some((part: string) => part === '.' || part === '..')) throw new Error('download_directory_unavailable');
    if ([context.filesDir, context.cacheDir, context.tempDir].some((root: string) =>
      typeof root === 'string' && withinDirectory(path, root.replace(/\/+$/, '')))) throw new Error('download_directory_unavailable');
    if (!fs.statSync(path).isDirectory()) throw new Error('download_directory_unavailable');
    return { path: path, uri: uri, useSystemDefault: true };
  } catch (_) {
    // Capability, cancellation and access failures must leave the application usable.
    // Keep this fallback out of native.downloadDirectory so a later supported launch can retry.
    return { path: privateFallback, uri: '', useSystemDefault: false };
  }
}
