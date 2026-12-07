import Foundation
import Darwin

/// The caller supplies an explicitly confirmed received path and currently active directory grants.
/// Descriptor-relative unlink cannot recurse or follow a replacement symlink below a granted root.
enum LocalSendFileDeletion {
    static func remove(_ path: String, roots: [URL]) throws -> Bool {
        _ = try target(path, roots: roots)
        var coordinationError: NSError?
        var result: Result<Bool, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: URL(fileURLWithPath: path),
                                                        options: .forDeleting, error: &coordinationError) { url in
            result = Result { try unlinkFile(url.path, roots: roots) }
        }
        if let error = coordinationError {
            if error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT) ||
                error.domain == NSCocoaErrorDomain && [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code) {
                return false
            }
            throw error
        }
        guard let result = result else { throw failure("received_file_coordination_failed") }
        return try result.get()
    }

    private static func target(_ path: String, roots: [URL]) throws -> (URL, [String]) {
        guard path.hasPrefix("/"), !path.hasSuffix("/"), !path.contains("\0"), !path.contains("//"),
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            throw failure("invalid_received_file_path")
        }
        var matches = [(URL, String)]()
        for root in roots where root.isFileURL {
            let original = root.standardizedFileURL
            // /var and /private/var are OS aliases, not product-controlled descendant links.
            for prefix in Set([original.path, original.resolvingSymlinksInPath().path]) where
                prefix != "/" && path.hasPrefix(prefix + "/") {
                matches.append((original, prefix))
            }
        }
        guard let match = matches.max(by: { $0.1.count < $1.1.count }) else {
            throw failure("received_file_outside_allowed_directory")
        }
        return (match.0, path.dropFirst(match.1.count + 1).split(separator: "/").map(String.init))
    }

    private static func unlinkFile(_ path: String, roots: [URL]) throws -> Bool {
        let (root, components) = try target(path, roots: roots)
        guard let leaf = components.last else { throw failure("invalid_received_file_path") }
        var directory = Darwin.open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        if directory < 0 { if errno == ENOENT { return false }; throw posixFailure() }
        defer { Darwin.close(directory) }
        for component in components.dropLast() {
            let child = Darwin.openat(directory, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            if child < 0 { if errno == ENOENT { return false }; throw posixFailure() }
            Darwin.close(directory); directory = child
        }
        var metadata = stat()
        if fstatat(directory, leaf, &metadata, AT_SYMLINK_NOFOLLOW) != 0 {
            if errno == ENOENT { return false }; throw posixFailure()
        }
        guard (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG) else {
            throw failure("received_file_not_regular")
        }
        if Darwin.unlinkat(directory, leaf, 0) != 0 {
            if errno == ENOENT { return false }; throw posixFailure()
        }
        return true
    }

    private static func posixFailure() -> NSError { NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    private static func failure(_ code: String) -> NSError {
        NSError(domain: "LocalSendFileDeletion", code: 1, userInfo: [NSLocalizedDescriptionKey: code])
    }
}
