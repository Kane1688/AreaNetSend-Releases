import Foundation

/// Rebases explicitly supplied app-owned paths after iOS relocates a data
/// container, and only from roots previously recorded by this host itself. It
/// never reads product snapshots, searches old containers or moves files.
struct LocalSendSandboxPaths {
    static let galleryStagingDirectory = "received-media-staging"

    private let home: URL
    private let parent: URL
    private let knownRoots: [URL]
    private let protectedDirectories: [URL]

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
         knownRoots: [URL], protectedDirectories: [URL] = []) {
        self.home = home.standardizedFileURL
        parent = home.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        self.knownRoots = knownRoots.map { $0.standardizedFileURL }
        self.protectedDirectories = protectedDirectories.map { $0.standardizedFileURL }
    }

    func resolve(_ value: String) -> String {
        guard value.hasPrefix("/"), !value.contains("\0"),
              UUID(uuidString: home.lastPathComponent) != nil else { return value }
        let components = value.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !components.contains("."), !components.contains("..") else { return value }
        // Resolve only the container's parent, so /var and /private/var aliases
        // match without traversing or inspecting a previous app's documents.
        for index in components.indices where UUID(uuidString: components[index]) != nil {
            let candidateParent = URL(fileURLWithPath: "/" + components[..<index].joined(separator: "/"), isDirectory: true)
                .standardizedFileURL.resolvingSymlinksInPath()
            guard candidateParent.path == parent.path else { continue }
            let suffix = Array(components.dropFirst(index + 1))
            let anchor: [String]
            if suffix.first == "Documents" || suffix.first == "tmp" { anchor = [suffix[0]] }
            else if suffix.starts(with: ["Library", "Caches"]) { anchor = ["Library", "Caches"] }
            else if suffix.starts(with: ["Library", "Application Support", Self.galleryStagingDirectory]) {
                anchor = ["Library", "Application Support", Self.galleryStagingDirectory]
            }
            else { return value }
            if UUID(uuidString: components[index]) == UUID(uuidString: home.lastPathComponent) { return value }
            // An arbitrary sibling UUID may belong to another app or an expired
            // external bookmark. Shape and a matching filename prove no ownership.
            guard knownRoots.contains(where: {
                UUID(uuidString: $0.lastPathComponent) == UUID(uuidString: components[index])
                    && $0.deletingLastPathComponent().resolvingSymlinksInPath().path == parent.path
            }) else { return value }
            let source = URL(fileURLWithPath: value).standardizedFileURL
            for directory in protectedDirectories {
                if isWithin(source, directory) { return value }
                if let physicalSource = physicalURL(source), let physicalDirectory = physicalURL(directory) {
                    if isWithin(physicalSource, physicalDirectory) { return value }
                }
            }
            let target = home.appendingPathComponent(suffix.joined(separator: "/")).standardizedFileURL
            let allowed = home.appendingPathComponent(anchor.joined(separator: "/"), isDirectory: true)
            // A nested symlink must not make rebasing escape the intended local tree.
            guard let physicalHome = physicalURL(home), let physicalAllowed = physicalURL(allowed),
                  let physicalTarget = physicalURL(target), isWithin(physicalAllowed, physicalHome),
                  isWithin(physicalTarget, physicalAllowed) else { return value }
            return target.path
        }
        return value
    }

    private func isWithin(_ candidate: URL, _ root: URL) -> Bool {
        root.path == "/" || candidate.path == root.path || candidate.path.hasPrefix(root.path + "/")
    }

    private func physicalURL(_ url: URL, linksRemaining: Int = 40) -> URL? {
        guard linksRemaining > 0 else { return nil }
        var existing = url.standardizedFileURL
        var tail = [String]()
        let manager = FileManager.default
        // Foundation may leave the entire path unresolved when its final item is
        // missing. Resolve the deepest existing ancestor, then append that tail.
        while !manager.fileExists(atPath: existing.path),
              (try? manager.destinationOfSymbolicLink(atPath: existing.path)) == nil,
              existing.path != "/" {
            tail.append(existing.lastPathComponent)
            existing.deleteLastPathComponent()
        }
        let resolved: URL
        if let destination = try? manager.destinationOfSymbolicLink(atPath: existing.path) {
            let target = destination.hasPrefix("/") ? URL(fileURLWithPath: destination)
                : existing.deletingLastPathComponent().appendingPathComponent(destination)
            guard let physical = physicalURL(target, linksRemaining: linksRemaining - 1) else { return nil }
            resolved = physical
        } else { resolved = existing.resolvingSymlinksInPath() }
        return tail.reversed().reduce(resolved) { $0.appendingPathComponent($1) }.standardizedFileURL
    }
}
