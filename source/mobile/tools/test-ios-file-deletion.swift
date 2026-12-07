import Foundation

/// Foundation/POSIX policy smoke test on a Mac; this is not an iOS device acceptance test.
@main enum FileDeletionSmoke {
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("localsend-deletion-" + UUID().uuidString)
        let received = base.appendingPathComponent("received", isDirectory: true)
        let outside = base.appendingPathComponent("outside", isDirectory: true)
        try fm.createDirectory(at: received, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }
        func require(_ value: Bool) throws { if !value { throw CocoaError(.fileReadCorruptFile) } }
        func denied(_ path: String) throws {
            do { _ = try LocalSendFileDeletion.remove(path, roots: [received]) }
            catch { return }
            throw CocoaError(.fileWriteNoPermission)
        }

        let file = received.appendingPathComponent("测试文件.txt")
        try Data("owned received fixture".utf8).write(to: file)
        try require(try LocalSendFileDeletion.remove(file.path, roots: [received]))
        try require(!fm.fileExists(atPath: file.path))
        try require(!(try LocalSendFileDeletion.remove(file.path, roots: [received])))
        try require(!(try LocalSendFileDeletion.remove(received.appendingPathComponent("missing/file").path, roots: [received])))

        let outsideFile = outside.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: outsideFile)
        try denied(outsideFile.path); try denied(received.path)
        try denied(received.path + "/../outside/keep.txt")
        try denied(received.path + "/./missing")
        try denied(received.path + "/bad\0name")
        let directory = received.appendingPathComponent("directory", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("keep child".utf8).write(to: directory.appendingPathComponent("child"))
        try denied(directory.path)
        try require(fm.fileExists(atPath: directory.appendingPathComponent("child").path))

        let link = received.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outsideFile)
        try denied(link.path)
        let parentLink = received.appendingPathComponent("parent-link")
        try fm.createSymbolicLink(at: parentLink, withDestinationURL: outside)
        try denied(parentLink.appendingPathComponent("keep.txt").path)
        try require(try String(contentsOf: outsideFile, encoding: .utf8) == "keep")
        print("PASS: exact deletion, missing file, scope, traversal, directory, leaf and parent symlink checks")
    }
}
