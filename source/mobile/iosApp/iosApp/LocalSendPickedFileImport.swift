import Foundation

/// File providers and Foundation can spell the same container as /var or /private/var.
/// The enumerator's depth counts components below the selected directory in either case.
func enumerateImportedFolder(_ directory: URL, isActive: () -> Bool = { true },
                             visit: (URL, String) throws -> Void) throws {
    guard let entries = FileManager.default.enumerator(at: directory,
        includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { throw CocoaError(.fileReadUnknown) }
    for case let child as URL in entries {
        guard isActive() else { throw CocoaError(.userCancelled) }
        let values = try child.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
        let relative = child.pathComponents.suffix(entries.level).joined(separator: "/")
        try visit(child, relative)
    }
}

/// An item provider's temporary URL must be copied before its callback returns.
/// Keep all copies in one request-owned directory until every provider finishes.
final class LocalSendPickedMediaBatch {
    private let directory: URL
    private let lock = NSLock()
    private var items: [Result<[String: Any], Error>?]

    init(root: URL, count: Int) throws {
        directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        items = Array(repeating: nil, count: count)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func receive(at index: Int, source: URL?, error: Error?, record: (URL) throws -> [String: Any]) {
        let result = Result<[String: Any], Error> {
            if let error { throw error }
            guard let source else { throw CocoaError(.fileReadUnknown) }
            let item = directory.appendingPathComponent(String(index), isDirectory: true)
            try FileManager.default.createDirectory(at: item, withIntermediateDirectories: false)
            let target = item.appendingPathComponent(source.lastPathComponent)
            try FileManager.default.copyItem(at: source, to: target)
            return try record(target)
        }
        lock.lock(); items[index] = result; lock.unlock()
    }

    func finish(isActive: Bool) throws -> [[String: Any]] {
        // The dispatch group has joined every provider before the caller finishes the batch.
        do {
            guard isActive else { throw CocoaError(.userCancelled) }
            return try items.map { item in
                guard let item else { throw CocoaError(.fileReadUnknown) }
                return try item.get()
            }
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
}

/// Holds the picker grant from its delegate callback until a coordinated,
/// background copy has produced app-owned files. No transfer policy lives here.
final class LocalSendPickedFileImport {
    private let kind: String
    private let sources: [(url: URL, scoped: Bool)]
    private let lock = NSLock()
    private var released = false

    init(urls: [URL], kind: String) {
        self.kind = kind
        // Acquire before returning from the picker callback, not after dispatching.
        sources = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
    }

    deinit { releaseAccess() }

    func importFiles(into root: URL, isActive: () -> Bool,
                     record: (URL) throws -> [String: Any]) throws -> [[String: Any]] {
        defer { releaseAccess() }
        var created = [URL]()
        var files = [[String: Any]]()
        do {
            for source in sources {
                guard isActive() else { throw CocoaError(.userCancelled) }
                guard source.url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
                let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
                created.append(directory)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let target = kind == "folder" ? directory.appendingPathComponent("contents", isDirectory: true)
                    : directory.appendingPathComponent(source.url.lastPathComponent)
                try coordinatedCopy(source.url, to: target, scoped: source.scoped)
                guard isActive() else { throw CocoaError(.userCancelled) }
                if kind == "folder" {
                    try enumerateImportedFolder(target, isActive: isActive) { child, relative in
                        var item = try record(child)
                        item["name"] = source.url.lastPathComponent + "/" + relative
                        item["sourceFolder"] = source.url.path
                        item["sourceFolderName"] = source.url.lastPathComponent
                        files.append(item)
                    }
                } else {
                    let values = try target.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard values.isRegularFile == true, values.isSymbolicLink != true else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    files.append(try record(target))
                }
            }
            guard isActive() else { throw CocoaError(.userCancelled) }
            return files
        } catch {
            // Roll back only this request's fresh UUID directories, never prior imports.
            for directory in created { try? FileManager.default.removeItem(at: directory) }
            throw error
        }
    }

    private func coordinatedCopy(_ source: URL, to target: URL, scoped: Bool) throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
            do { try FileManager.default.copyItem(at: readable, to: target) }
            catch { copyError = error }
        }
        if let error = coordinationError ?? copyError as NSError? {
            // Metadata only: do not log paths, names or document contents.
            NSLog("NetAreaSend picker copy failed kind=%@ scoped=%d sourceExists=%d targetExists=%d domain=%@ code=%ld",
                  kind, scoped ? 1 : 0, FileManager.default.fileExists(atPath: source.path) ? 1 : 0,
                  FileManager.default.fileExists(atPath: target.path) ? 1 : 0, error.domain, error.code)
            throw error
        }
    }

    private func releaseAccess() {
        lock.lock()
        guard !released else { lock.unlock(); return }
        released = true
        lock.unlock()
        for source in sources where source.scoped { source.url.stopAccessingSecurityScopedResource() }
    }
}
