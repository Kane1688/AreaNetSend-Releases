import Foundation
import Photos
import UIKit
import UniformTypeIdentifiers
import Darwin

enum LocalSendMedia {
    private static let photoPublishQueue = DispatchQueue(label: "com.localsend.kuikly.photos", qos: .utility)

    static var galleryStagingRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(LocalSendSandboxPaths.galleryStagingDirectory, isDirectory: true)
    }

    private static func galleryType(mime: String, fileExtension: String) -> UTType? {
        let normalized = mime.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let mimeType = normalized.isEmpty ? nil : UTType(mimeType: normalized)
        let extensionType = fileExtension.isEmpty ? nil : UTType(filenameExtension: fileExtension.lowercased())
        return [mimeType, extensionType].compactMap { $0 }.first {
            !$0.isDynamic && $0.preferredFilenameExtension != nil && ($0.conforms(to: .image) || $0.conforms(to: .movie))
        }
    }

    static func createGalleryStage(filename: String, mime: String) throws -> URL? {
        let fileExtension = URL(fileURLWithPath: filename).pathExtension
        guard let type = galleryType(mime: mime, fileExtension: fileExtension), let ext = type.preferredFilenameExtension else { return nil }
        let root = galleryStagingRoot
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
        guard FileManager.default.createFile(atPath: source.path, contents: nil) else { throw NativeFailure("create_file_failed") }
        return source
    }

    static func isGalleryStage(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        let source = URL(fileURLWithPath: path)
        return source.deletingLastPathComponent().standardizedFileURL.path == galleryStagingRoot.standardizedFileURL.path &&
            UUID(uuidString: source.deletingPathExtension().lastPathComponent) != nil
    }

    private static func publicationReceipt(_ path: String) -> URL {
        URL(fileURLWithPath: path).appendingPathExtension("published")
    }

    private static func recordGalleryPublication(from path: String, to publishedPath: String) throws {
        try Data(publishedPath.utf8).write(to: publicationReceipt(path), options: .atomic)
    }

    static func recoverGalleryPublication(path: String) -> String {
        guard isGalleryStage(path), !FileManager.default.fileExists(atPath: path),
              let data = try? Data(contentsOf: publicationReceipt(path)),
              let published = String(data: data, encoding: .utf8),
              (published.hasPrefix("/") || published.hasPrefix("photos://")), !published.contains("\0") else { return path }
        return published
    }

    static func publishFile(from path: String, to target: String, galleryFallback: Bool = false) throws -> String {
        let desired = URL(fileURLWithPath: target)
        let parent = desired.deletingLastPathComponent()
        let files = FileManager.default
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let ext = desired.pathExtension
        let base = desired.deletingPathExtension().lastPathComponent
        var index = 0
        while true {
            let destination = index == 0 ? desired : parent.appendingPathComponent(base + " (\(index))" + (ext.isEmpty ? "" : "." + ext))
            index += 1
            if files.fileExists(atPath: destination.path) { continue }
            if galleryFallback { try recordGalleryPublication(from: path, to: destination.path) }
            do { try files.moveItem(atPath: path, toPath: destination.path); return destination.path }
            catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileWriteFileExistsError { continue }
        }
    }

    @MainActor
    static func moveToGallery(path: String, mime: String, filename: String, isActive: @escaping () -> Bool,
                              completion: @escaping (_ publishedPath: String, _ errorCode: String) -> Void) {
        let url = URL(fileURLWithPath: path)
        guard isGalleryStage(path), (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              FileManager.default.isReadableFile(atPath: path) else { completion("", "gallery_file_unavailable"); return }
        guard let type = galleryType(mime: mime, fileExtension: url.pathExtension) else { completion("", "gallery_unsupported_media"); return }
        GalleryAuthorization.request { status in
            guard isActive() else { completion("", "gallery_cancelled"); return }
            guard status == .authorized || status == .limited else {
                completion("", status == nil ? "gallery_authorization_timeout" : "gallery_permission_denied"); return
            }
            let backgroundTask = GalleryBackgroundTask()
            photoPublishQueue.async {
                let published = performPhotosMove(url: url, type: type, filename: filename, isActive: isActive)
                DispatchQueue.main.async {
                    backgroundTask.end()
                    completion(published ?? "", published == nil ? "gallery_save_failed" : "")
                }
            }
        }
    }

    private static func performPhotosMove(url: URL, type: UTType, filename: String, isActive: @escaping () -> Bool) -> String? {
        var publishedPath: String?
        do {
            try PHPhotoLibrary.shared().performChangesAndWait {
                guard isActive() else { return }
                let request = PHAssetCreationRequest.forAsset()
                guard let identifier = request.placeholderForCreatedAsset?.localIdentifier,
                      let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return }
                let reference = "photos://asset/" + encoded
                // Persist before submitting the move. The original file's presence distinguishes a failed move from a completed one on restart.
                guard (try? recordGalleryPublication(from: url.path, to: reference)) != nil else { return }
                guard isActive() else { return }
                let options = PHAssetResourceCreationOptions()
                if !filename.isEmpty { options.originalFilename = filename }
                options.uniformTypeIdentifier = type.identifier
                options.shouldMoveFile = true
                request.addResource(with: type.conforms(to: .image) ? .photo : .video, fileURL: url, options: options)
                publishedPath = reference
            }
        } catch { return nil }
        return publishedPath
    }

    @MainActor
    private final class GalleryAuthorization {
        private static var requestInProgress = false
        private let deadline = DispatchTime.now() + 100
        private var completion: ((PHAuthorizationStatus?) -> Void)?

        private init(completion: @escaping (PHAuthorizationStatus?) -> Void) { self.completion = completion }

        static func request(completion: @escaping (PHAuthorizationStatus?) -> Void) {
            let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
            guard status == .notDetermined else { completion(status); return }
            guard !requestInProgress else { completion(nil); return }
            requestInProgress = true
            let attempt = GalleryAuthorization(completion: completion)
            DispatchQueue.main.asyncAfter(deadline: attempt.deadline) { [weak attempt] in attempt?.finish(nil) }
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                DispatchQueue.main.async {
                    requestInProgress = false
                    attempt.finish(DispatchTime.now() < attempt.deadline ? status : nil)
                }
            }
        }

        private func finish(_ status: PHAuthorizationStatus?) {
            let handler = completion
            completion = nil
            handler?(status)
        }
    }

    @MainActor
    private final class GalleryBackgroundTask {
        private var token: UIBackgroundTaskIdentifier = .invalid

        init() {
            token = UIApplication.shared.beginBackgroundTask(withName: "Import into Photos") { [weak self] in self?.end() }
        }

        func end() {
            guard token != .invalid else { return }
            let active = token
            token = .invalid
            UIApplication.shared.endBackgroundTask(active)
        }
    }

    static func applyDates(path: String, modified: String, accessed: String) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func parse(_ value: String) -> Date? {
            if let date = formatter.date(from: value) { return date }
            let basic = ISO8601DateFormatter(); return basic.date(from: value)
        }
        guard !modified.isEmpty || !accessed.isEmpty else { return }
        let now = Date()
        func stamp(_ date: Date) -> timeval {
            let value = date.timeIntervalSince1970
            return timeval(tv_sec: Int(value), tv_usec: Int32((value - floor(value)) * 1_000_000))
        }
        var times = [stamp(parse(accessed) ?? now), stamp(parse(modified) ?? now)]
        path.withCString { _ = utimes($0, &times) }
    }
}
