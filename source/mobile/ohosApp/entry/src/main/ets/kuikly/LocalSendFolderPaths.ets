/** Join one child returned by non-recursive OS directory enumeration. */
export function appendFolderEntry(directory: string, name: string): string {
  if (!name || name === '.' || name === '..' || name.includes('/') || name.includes('\\') || name.includes('\u0000')) {
    throw new Error('invalid_directory_entry');
  }
  return `${directory}/${name}`;
}
