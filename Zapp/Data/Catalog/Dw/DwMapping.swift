import Foundation
import OSLog

nonisolated let dwLogger = Logger(subsystem: "com.yonn2222.Zapp", category: "DwSource")

nonisolated enum DwError: Error, Equatable {
    case noSeries
    case noStream
}

/// Turns teasers and details of DW into items and playable shows.
nonisolated enum DwMapping {
    /// Returns nil for audios, galleries, trailers and teasers without id or title.
    static func item(from teaser: DwTeaser) -> CatalogItem? {
        guard teaser.type == "VideoTeaser" else { return nil }
        guard let id = teaser.reference?.id, let name = teaser.name else {
            dwLogger.error("Left out a video without id or title: \(teaser.name ?? "?", privacy: .public)")
            return nil
        }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.hasPrefix("Trailer") || title.hasSuffix("Trailer") {
            return nil
        }
        return CatalogItem(
            id: String(id),
            source: .dw,
            kind: .video,
            title: title,
            description: teaser.teaserText,
            channel: "DW",
            landscapeImageUrl: imageUrl(teaser.image),
            durationSeconds: teaser.duration
        )
    }

    static func show(from detail: DwDetail, item: CatalogItem) throws -> MediathekShow {
        let media = detail.mainContent.sources.elements.filter { $0.url?.hasPrefix("https://") == true }
        let hlsUrl = media.first { $0.format == "HLS" }?.url
        let mp4s = media.filter { $0.format == "mp4" }.sorted { width($0) < width($1) }

        if hlsUrl == nil && mp4s.isEmpty {
            throw DwError.noStream
        }

        let title = detail.name ?? item.title

        return MediathekShow(
            id: item.libraryId,
            topic: detail.categoryName ?? title,
            title: title,
            description: detail.teaser,
            channel: "DW",
            date: Date(iso: detail.displayDate),
            duration: detail.mainContent.duration,
            website: detail.permaLink,
            version: VideoVersion(
                label: "", language: nil, files: mp4s.map { (width($0), $0.url ?? "") },
                normal: 960, high: 961...Int.max, url_hls: hlsUrl
            )
        )
    }

    private static func width(_ media: DwMedia) -> Int {
        let size = media.quality?.split(separator: "_").last
        return size?.split(separator: "x").first.flatMap { Int($0) } ?? 0
    }

    /// The widest size. Some images only have one, with width 0.
    private static func imageUrl(_ image: DwImage?) -> URL? {
        let widest = image?.sizes.elements.max { ($0.width ?? 0) < ($1.width ?? 0) }
        guard let address = widest?.url, address.hasPrefix("https://") else { return nil }
        return URL(string: address)
    }
}
