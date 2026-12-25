import ImageIO
import UIKit

/// Where a picture comes from: an image file, or a frame of a video for shows that have no image.
nonisolated enum PictureSource: Hashable, Sendable {
    case image(URL)
    case videoFrame(URL)

    var url: URL {
        switch self {
        case .image(let url), .videoFrame(let url): url
        }
    }
}

/// Loads pictures in the size they are shown in and keeps them in memory and on disk.
/// Everyone who wants the same picture at the same time waits for one request.
actor PictureLoader {
    static let shared = PictureLoader(
        client: .pictures,
        files: PictureFiles(directory: .cachesDirectory.appending(path: "Pictures"), maximumBytes: 250 * 1024 * 1024)
    )

    private struct Request {
        let task: Task<Data, any Error>
        var waiting = 0
    }

    let queue: PictureQueue
    private let files: PictureFiles
    // NSCache may be used from every thread
    private nonisolated(unsafe) let memory = NSCache<NSString, UIImage>()
    private var requests: [PictureSource: Request] = [:]

    init(client: HTTPClient, files: PictureFiles, pause: TimeInterval = 15, paces: [String: PictureQueue.Pace] = PictureQueue.paces) {
        queue = PictureQueue(client: client, pause: pause, paces: paces)
        self.files = files
        memory.totalCostLimit = 120 * 1024 * 1024
        NotificationCenter.default.addObserver(
            memory, selector: #selector(NSCache<AnyObject, AnyObject>.removeAllObjects),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil
        )
    }

    /// Widths in steps, so that almost equal sizes share one picture.
    nonisolated static func pixelWidth(_ points: CGFloat, scale: CGFloat) -> Int {
        Int((points * scale / 100).rounded(.up)) * 100
    }

    nonisolated func inMemory(_ source: PictureSource, pixelWidth: Int) -> UIImage? {
        memory.object(forKey: key(source, pixelWidth))
    }

    /// `isAhead` is for pictures that are not on the screen yet, all others go first.
    func picture(_ source: PictureSource, pixelWidth: Int, isAhead: Bool = false) async throws -> UIImage {
        if let known = inMemory(source, pixelWidth: pixelWidth) { return known }
        let data = try await data(of: source, isAhead: isAhead)
        // Someone else who waited for the same data can have been faster
        if let known = inMemory(source, pixelWidth: pixelWidth) { return known }
        let picture = try await Self.decode(data, pixelWidth: pixelWidth)
        remember(picture, for: source, pixelWidth)
        return picture
    }

    /// The picture without asking a server, or a smaller size of it. Nil if there is none on the device.
    func stored(_ source: PictureSource, pixelWidth: Int) async -> (picture: UIImage, isComplete: Bool)? {
        guard case .image(let url) = source, !url.isFileURL else { return nil }
        for address in [url] + PictureSizes.smaller(than: url) {
            guard let data = await files.data(for: address.absoluteString),
                  let picture = try? await Self.decode(data, pixelWidth: pixelWidth) else { continue }
            if address == url { remember(picture, for: source, pixelWidth) }
            return (picture, address == url)
        }
        return nil
    }

    private func remember(_ picture: UIImage, for source: PictureSource, _ pixelWidth: Int) {
        let bytes = picture.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        memory.setObject(picture, forKey: key(source, pixelWidth), cost: bytes)
    }

    func bytesOnDisk() async -> Int {
        await files.totalBytes()
    }

    func removeAll() async throws {
        removeFromMemory()
        try await files.removeAll()
    }

    nonisolated func removeFromMemory() {
        memory.removeAllObjects()
    }

    private nonisolated func key(_ source: PictureSource, _ pixelWidth: Int) -> NSString {
        "\(pixelWidth) \(source.url.absoluteString)" as NSString
    }

    private func data(of source: PictureSource, isAhead: Bool) async throws -> Data {
        while true {
            do {
                return try await answer(for: source, isAhead: isAhead)
            } catch is CancellationError where !Task.isCancelled {
                // The request has ended for somebody who had left at the same moment
            }
        }
    }

    private func answer(for source: PictureSource, isAhead: Bool) async throws -> Data {
        try Task.checkCancellation()
        if requests[source] != nil { await queue.want(source.url, isAhead: isAhead) }
        var request = requests[source] ?? Request(task: Task { try await load(source, isAhead: isAhead) })
        request.waiting += 1
        requests[source] = request

        let task = request.task
        defer {
            if requests[source]?.task == task { requests[source] = nil }
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            Task { await self.stopWaiting(for: source, task) }
        }
    }

    /// Ends the request when nobody wants the picture any more.
    private func stopWaiting(for source: PictureSource, _ task: Task<Data, any Error>) async {
        guard requests[source]?.task == task else { return }
        requests[source]?.waiting -= 1
        guard requests[source]?.waiting == 0 else { return }
        guard case .image(let url) = source else {
            requests[source] = nil
            return task.cancel()
        }
        // If it is already on its way, whoever wants it next gets the same answer
        if await queue.drop(url), requests[source]?.task == task { requests[source] = nil }
    }

    private func load(_ source: PictureSource, isAhead: Bool) async throws -> Data {
        if case .image(let url) = source, url.isFileURL { return try await Self.read(url) }
        let name = source.url.absoluteString
        if let data = await files.data(for: name) { return data }

        let data = switch source {
        case .image(let url): try await queue.load(url, isAhead: isAhead)
        case .videoFrame(let url): try await VideoFrame.jpegData(of: url)
        }
        // Hotel networks answer with a page instead of the picture, that must not stay
        guard CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType) != nil else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // A full disk only means that the picture is loaded again next time
        try? await files.save(data, for: name)
        return data
    }

    @concurrent
    private nonisolated static func read(_ file: URL) async throws -> Data {
        try Data(contentsOf: file)
    }

    @concurrent
    private nonisolated static func decode(_ data: Data, pixelWidth: Int) async throws -> UIImage {
        let undecoded = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, undecoded),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, undecoded) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Image I/O limits the longer side
        let longerSide = max(width, height) * min(1, Double(pixelWidth) / width)
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(longerSide.rounded(.up))
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return UIImage(cgImage: image)
    }
}
