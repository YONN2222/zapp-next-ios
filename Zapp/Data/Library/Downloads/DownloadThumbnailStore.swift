import CryptoKit
import Foundation
import OSLog

/// Keeps one preview image per download next to the video, so it is available offline.
enum DownloadThumbnailStore {
    static let directory = URL.documentsDirectory.appending(path: "Thumbnails")

    /// Stores the image of the show, or a frame of the video if it has none, and returns the path.
    static func saveThumbnail(of show: MediathekShow, videoURL: URL?) async -> String? {
        do {
            let picture = try await picture(of: show, videoURL: videoURL)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try directory.excludeFromBackup()
            let file = directory.appending(path: "\(fileName(for: show.id))_thumb.jpg")
            try picture.write(to: file, options: .atomic)
            return file.path
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "DownloadThumbnailStore")
            logger.error("No thumbnail for \(show.id): \(String(describing: error))")
            return nil
        }
    }

    private static func picture(of show: MediathekShow, videoURL: URL?) async throws -> Data {
        if let image = show.imageUrl.flatMap({ URL(string: $0) }) { return try await HTTPClient.pictures.get(image) }
        guard let videoURL else { throw URLError(.fileDoesNotExist) }
        return try await VideoFrame.jpegData(of: videoURL)
    }

    /// Ids of catalog items can contain characters that are not allowed in file names.
    static func fileName(for apiId: String) -> String {
        SHA256.hash(data: Data(apiId.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
