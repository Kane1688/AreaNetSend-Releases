import Foundation
import UniformTypeIdentifiers

enum ShareImportError: Int, Error {
    case containerUnavailable = 1
    case unsupportedContent
    case unavailableContent
    case timedOut
    case manifestTooLarge
}

enum ImportedShare: Sendable {
    case file([String: String])
    case text(String)
}

final class LocalSendItemProviderImport: @unchecked Sendable {
    typealias Completion = @MainActor @Sendable (Result<ImportedShare, Error>) -> Void

    let identifier = UUID().uuidString
    let directory: URL
    private let fileQueue = DispatchQueue(label: "LocalSendShare.staging")
    private var discarded = false
    @MainActor private var cancelled = false
    @MainActor private var loading: Progress?

    init(stagingRoot: URL) throws {
        directory = stagingRoot.appendingPathComponent(identifier, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    @MainActor func discard() {
        cancelled = true
        fileQueue.async {
            self.discarded = true
            try? FileManager.default.removeItem(at: self.directory)
        }
        loading?.cancel()
        loading = nil
    }

    @MainActor func load(_ provider: NSItemProvider, index: Int, preferredFileType: String? = nil, completion: @escaping Completion) {
        loading = nil
        if let type = preferredFileType {
            loadFile(provider, type: type, index: index, completion: completion)
            return
        }
        let hasFileURL = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        if let media = provider.registeredTypeIdentifiers.first(where: { identifier in
            guard let type = UTType(identifier) else { return false }
            return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .audio)
        }) {
            // Photos can advertise a file URL that the extension cannot read. Use its exported media first.
            loadFile(provider, type: media, index: index) { result in
                guard !self.cancelled else { return }
                if case .failure = result, hasFileURL {
                    self.loadFileURL(provider, index: index, completion: completion)
                } else {
                    completion(result)
                }
            }
        } else if hasFileURL {
            loadFileURL(provider, index: index, completion: completion)
        } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, error in
                let value = (item as? URL)?.absoluteString ?? item as? String ?? (item as? Data).flatMap { String(data: $0, encoding: .utf8) }
                self.completeText(value, error: error, completion: completion)
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            // A paste provider can advertise only a concrete encoding. Request its string
            // representation so Foundation performs the conversion for that encoding.
            if provider.canLoadObject(ofClass: NSString.self) {
                loading = provider.loadObject(ofClass: NSString.self) { item, error in
                    self.completeText(item as? String, error: error, completion: completion)
                }
            } else {
                let type = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .plainText) == true }
                    ?? UTType.plainText.identifier
                loading = provider.loadDataRepresentation(forTypeIdentifier: type) { data, error in
                    let encoding: String.Encoding = UTType(type)?.conforms(to: .utf16PlainText) == true ? .utf16 : .utf8
                    self.completeText(data.flatMap { String(data: $0, encoding: encoding) }, error: error, completion: completion)
                }
            }
        } else if let type = provider.registeredTypeIdentifiers.first {
            loadFile(provider, type: type, index: index, completion: completion)
        } else {
            completion(.failure(ShareImportError.unsupportedContent))
        }
    }

    @MainActor private func loadFileURL(_ provider: NSItemProvider, index: Int, completion: @escaping Completion) {
        loading = nil
        let name = provider.suggestedName
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
            let url = item as? URL ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
            self.completeFile(url, error: error, name: name, type: nil, index: index, completion: completion)
        }
    }

    @MainActor private func loadFile(_ provider: NSItemProvider, type: String, index: Int, completion: @escaping Completion) {
        let name = provider.suggestedName
        loading = provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
            self.completeFile(url, error: error, name: name, type: type, index: index, completion: completion)
        }
    }

    private func completeFile(_ source: URL?, error: Error?, name: String?, type: String?, index: Int,
                              completion: @escaping Completion) {
        let result = Result {
            if let error { throw error }
            guard let source, source.isFileURL else { throw ShareImportError.unavailableContent }
            // An NSItemProvider's exported file is only guaranteed to exist during its callback.
            return try fileQueue.sync { try copy(source, suggestedName: name, type: type, index: index) }
        }
        DispatchQueue.main.async { completion(result.map(ImportedShare.file)) }
    }

    private func completeText(_ value: String?, error: Error?, completion: @escaping Completion) {
        let result = Result {
            if let error { throw error }
            guard let value else { throw ShareImportError.unavailableContent }
            return ImportedShare.text(value)
        }
        DispatchQueue.main.async { completion(result) }
    }

    private func copy(_ source: URL, suggestedName: String?, type: String?, index: Int) throws -> [String: String] {
        guard !discarded else { throw CocoaError(.userCancelled) }
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        var name = URL(fileURLWithPath: suggestedName ?? source.lastPathComponent).lastPathComponent
        if name.isEmpty || name == "." || name == ".." { name = UUID().uuidString }
        if URL(fileURLWithPath: name).pathExtension.isEmpty {
            let fileExtension = type.flatMap { UTType($0)?.preferredFilenameExtension }
                ?? (source.pathExtension.isEmpty ? nil : source.pathExtension)
            if let fileExtension { name += "." + fileExtension }
        }
        let leaf = String(format: "%04d", index) + "-" + UUID().uuidString
        let target = directory.appendingPathComponent(leaf)
        do {
            try FileManager.default.copyItem(at: source, to: target)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        return ["name": name, "relativePath": identifier + "/" + leaf, "order": String(format: "%08d", index)]
    }
}
