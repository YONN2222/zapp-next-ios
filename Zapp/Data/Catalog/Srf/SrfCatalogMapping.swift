import Foundation
import OSLog

nonisolated let srfLogger = Logger(subsystem: "com.yonn2222.Zapp", category: "SrfSource")

/// Turns videos and shows of SRF into items.
nonisolated enum SrfCatalogMapping {
    /// SRF also writes them without brackets, like "Tagesschau in Gebärdensprache".
    private static let variantMarkers = [
        "Audiodeskription", "Gebärdensprache", "mit gesprochenen Untertiteln", "Originalversion"
    ]

    /// Returns nil for trailers, clips, variants and videos without id or title.
    static func item(from media: SrfMedia) -> CatalogItem? {
        guard media.type == "EPISODE" else { return nil }
        guard let id = media.id, let title = media.title else {
            srfLogger.error("Left out a video without id or title: \(media.urn ?? "?", privacy: .public)")
            return nil
        }
        if isVariant(title) || isVariant(media.show?.title ?? "") {
            return nil
        }
        return CatalogItem(
            id: id,
            source: .srf,
            kind: .video,
            title: title,
            subtitle: media.show?.title,
            description: media.lead ?? media.description,
            channel: "SRF",
            landscapeImageUrl: imageUrl(media.imageUrl),
            durationSeconds: media.duration.map { $0 / 1000 }
        )
    }

    /// A series that is only there with single episodes becomes one card. Magazines name every edition differently, those stay.
    static func itemsWithSeries(from list: [SrfMedia]) -> [CatalogItem] {
        list.compactMap { media in
            guard let video = item(from: media) else { return nil }
            guard let show = media.show, let name = show.title, showName(name) == showName(video.title),
                  list.count(where: { $0.show?.id == show.id }) > 1, var series = item(from: show) else { return video }
            series.landscapeImageUrl = series.landscapeImageUrl ?? video.landscapeImageUrl
            return series
        }
    }

    /// Returns nil for radio shows, variants and shows without id or title.
    static func item(from show: SrfShow) -> CatalogItem? {
        guard show.transmission != "RADIO" else { return nil }
        guard let id = show.id, let title = show.title else {
            srfLogger.error("Left out a show without id or title: \(show.id ?? "?", privacy: .public)")
            return nil
        }
        if isVariant(title) {
            return nil
        }
        let poster = show.posterImageIsFallbackUrl == true ? nil : show.posterImageUrl
        return CatalogItem(
            id: id,
            source: .srf,
            kind: .series,
            title: title,
            description: show.lead,
            channel: "SRF",
            landscapeImageUrl: imageUrl(show.imageUrl),
            portraitImageUrl: imageUrl(poster)
        )
    }

    /// The shows of one topic, those with the most episodes first.
    static func items(from list: SrfShowList, topicId: String) -> [CatalogItem] {
        list.data.elements
            .filter { $0.topicIds.contains(topicId) }
            .sorted { ($0.show.numberOfEpisodes ?? 0) > ($1.show.numberOfEpisodes ?? 0) }
            .compactMap { item(from: $0.show) }
    }

    /// SRF has no episode numbers.
    static func episodePage(from composition: SrfEpisodeComposition) -> EpisodePage {
        let episodes = composition.episodeList.elements
            .flatMap { $0.mediaList.elements }
            .compactMap { media -> Episode? in
                guard var item = item(from: media) else { return nil }
                item.availableUntil = Date(iso: media.validTo)
                return Episode(item: item, publishedAt: Date(iso: media.date), isBlocked: media.blockReason == "GEOBLOCK")
            }
        return EpisodePage(episodes: episodes, nextPage: composition.next)
    }

    /// The original images are huge, the image server of SRG scales them.
    private static func imageUrl(_ original: String?) -> URL? {
        guard let original else { return nil }
        return URL(string: "https://il.srgssr.ch/images/")?
            .setting(["imageUrl": original, "format": "jpg", "width": "480"])
    }

    private static func isVariant(_ title: String) -> Bool {
        isVariantTitle(title) || variantMarkers.contains { title.localizedCaseInsensitiveContains($0) }
    }
}
