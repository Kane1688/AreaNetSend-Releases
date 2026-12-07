import fileUri from '@ohos.file.fileuri';

export interface DirectoryGrantSources { selected: string[]; downloads: string[]; migrated: boolean; }

/** DOWNLOAD URIs are system-issued permanent grants, not persistPermission policies. */
export function directoryGrantSources(selected: string[], downloads: string[], legacySystemPath: string): DirectoryGrantSources {
  const automatic: string[] = downloads.slice();
  let migrated = false;
  // The previous version stored its verified DOWNLOAD URI in the generic list and kept
  // the exact OS-returned path as a system-default marker. Migrate only this exact pair.
  if (legacySystemPath.length > 0) {
    const candidates: string[] = [];
    for (const uri of selected) {
      try {
        if (typeof uri !== 'string' || !uri.startsWith('file://') || /[?#]/.test(uri)) continue;
        const decoded = decodeURIComponent(uri);
        if (/[\u0000-\u001f\u007f\\]/.test(decoded) || decoded.split('/').some((part: string) => part === '.' || part === '..')) continue;
        const source = new fileUri.FileUri(uri);
        if (source.authority.length > 0 && source.path.replace(/\/+$/, '') === legacySystemPath.replace(/\/+$/, '') &&
          !candidates.includes(uri)) candidates.push(uri);
      } catch (_) {}
    }
    // A path-only legacy marker cannot decide between different providers or URI spellings.
    if (candidates.length === 1 && !automatic.includes(candidates[0])) {
      automatic.push(candidates[0]); migrated = true;
    }
  }
  return { selected: selected.filter((uri: string) => !automatic.includes(uri)), downloads: automatic, migrated: migrated };
}
