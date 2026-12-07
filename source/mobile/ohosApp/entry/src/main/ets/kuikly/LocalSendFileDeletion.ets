import fs from '@ohos.file.fs';
import { BusinessError } from '@kit.BasicServicesKit';

class NativeFileDeletionError extends Error {
  code: number;
  constructor(error: BusinessError) { super(error.message); this.code = error.code; }
}

function absoluteFilePath(path: string): boolean {
  return path.startsWith('/') && !path.endsWith('/') && !path.includes('//') && !path.includes('\0') && !path.includes('\\') &&
    !path.split('/').some((part: string) => part === '.' || part === '..');
}

/** Unlink one regular file below an activated OS directory; never remove directories or links. */
export function deleteReceivedPath(path: string, roots: string[]): void {
  if (!absoluteFilePath(path)) throw new Error('invalid_received_file_path');
  const allowed = roots.map((root: string) => root.replace(/\/+$/, ''))
    .filter((root: string) => absoluteFilePath(root) && path.startsWith(`${root}/`))
    .sort((first: string, second: string) => second.length - first.length);
  if (!allowed.length) throw new Error('received_file_outside_allowed_directory');
  const root = allowed[0];
  const parts = path.substring(root.length + 1).split('/');
  let directory: fs.File | null = null;
  const mode = fs.OpenMode.READ_ONLY | fs.OpenMode.DIR | fs.OpenMode.NOFOLLOW;
  try {
    directory = fs.openSync(root, mode);
    for (const part of parts.slice(0, parts.length - 1)) {
      const child = fs.openSync(`/proc/self/fd/${directory.fd}/${part}`, mode);
      const previous = directory; directory = child; fs.closeSync(previous);
    }
    // A live descriptor keeps a renamed parent anchored; every child open rejects links.
    const target = `/proc/self/fd/${directory.fd}/${parts[parts.length - 1]}`;
    const stat = fs.lstatSync(target);
    if (stat.isSymbolicLink()) throw new Error('received_file_symlink');
    if (!stat.isFile()) throw new Error('received_file_not_regular');
    fs.unlinkSync(target);
  } catch (error) {
    const failure = new NativeFileDeletionError(error as BusinessError);
    if (failure.code !== 13900002) throw failure;
  } finally {
    if (directory !== null) fs.closeSync(directory);
  }
}
