import fs from '@ohos.file.fs';
import { BusinessError } from '@kit.BasicServicesKit';

/** ArkTS permits throwing Error classes, while BusinessError is an interface. */
class NativeDirectoryError extends Error {
  code: number;
  constructor(error: BusinessError) {
    super(error.message);
    this.code = error.code;
  }
}

/** Harmony mkdirSync(recursive) can still reject an already existing directory. */
export function ensureDirectory(path: string): void {
  try {
    fs.mkdirSync(path, true);
  } catch (error) {
    const nativeError = new NativeDirectoryError(error as BusinessError);
    if (nativeError.code !== 13900015) throw nativeError;
    // Re-check after EEXIST: a file at this path is an error, and a concurrent
    // removal or permission failure must not be mistaken for a usable directory.
    let directory = false;
    try {
      directory = fs.statSync(path).isDirectory();
    } catch (statError) {
      throw new NativeDirectoryError(statError as BusinessError);
    }
    if (!directory) throw nativeError;
  }
}
