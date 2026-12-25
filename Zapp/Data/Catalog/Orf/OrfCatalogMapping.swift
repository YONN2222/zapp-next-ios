import Foundation

/// Turns the page data of ORF into rows, items and series.
nonisolated enum OrfCatalogMapping {
    private static let maxHomeRows = 2
    static let onlyAustria = CountryLimit(allowed: ["AT"])

    /// Audio description and original version are separate videos with such a title, trailers too.
    private static let variantPrefixes = ["AD |", "OV |", "Trailer"]

    static func homeRows(from data: OrfPageData) throws -> [CatalogRow] {
        let lists = try data.entryLists()

        let rows = try data.lanes().flatMap { lane -> [CatalogRow] in
            // Only the first lanes come with their videos, the headline connects the two
            guard lane.type == "lane", let title = lane.title,
                  let list = lists.first(where: { $0.headline == title }) else {
                return []
            }
            return CatalogRow.short(id: lane.id, title: title, items: (list.items?.elements ?? []).compactMap(videoItem))
        }
        return Array(rows.prefix(maxHomeRows))
    }

    static func categoryRows(from data: OrfPageData, id: String, title: String) throws -> [CatalogRow] {
        let entries = try data.entryLists().flatMap { $0.items?.elements ?? [] }
        return CatalogRow.short(id: id, title: title, items: entries.compactMap(seriesItem))
    }

    /// ORF has no seasons, every season is a series of its own.
    /// Without the episodes that do not play in this country.
    static func series(_ item: CatalogItem, from data: OrfPageData, country: String?) throws -> SeriesDetails {
        guard let profile = try data.entry(with: "online_episode_count") else {
            throw OrfError.noSeries
        }
        // The page only holds the newest 20 videos, more would need the login data
        let entries = try data.entryLists().flatMap { $0.items?.elements ?? [] }

        let episodes = entries.compactMap { entry -> Episode? in
            guard var episode = videoItem(entry), episode.countryLimit?.blocks(country) != true else { return nil }
            episode.availableUntil = Date(iso: entry.killdate)
            return Episode(item: episode, number: number(of: entry), publishedAt: Date(iso: entry.date))
        }

        var series = item
        series.description = profile.description ?? item.description
        let season = Season(title: profile.title, page: EpisodePage(episodes: episodes))
        return SeriesDetails(item: series, seasons: [season])
    }

    /// Returns nil for live streams, clips, variants and copy protected videos.
    private static func videoItem(_ entry: OrfEntry) -> CatalogItem? {
        let isPlayable = entry.video_type == "episode" && entry.is_drm_protected != true
        guard isPlayable, entry.is_oegs != true, !isVariant(entry.title) else { return nil }

        var video = item(entry, id: entry.id, kind: .video)
        video.durationSeconds = entry.duration_seconds
        video.countryLimit = entry.right == "austria" ? onlyAustria : nil
        return video
    }

    private static func seriesItem(_ entry: OrfEntry) -> CatalogItem? {
        guard entry.oegs != true, !isVariant(entry.title) else { return nil }

        // A film is a series with a single video, which is opened directly
        if entry.online_episode_count == 1, let videoId = entry.newest_episode_id {
            return item(entry, id: videoId, kind: .video)
        }
        return item(entry, id: entry.id, kind: .series)
    }

    private static func item(_ entry: OrfEntry, id: Int, kind: CatalogItemKind) -> CatalogItem {
        let portrait = entry.image?.image2x3_with_logo?.player?.url
        // Without an own poster ORF sends a placeholder
        let hasPortrait = portrait?.contains("/default_2x3/") == false

        return CatalogItem(
            id: String(id),
            source: .orf,
            kind: kind,
            title: entry.title,
            description: entry.description,
            channel: "ORF",
            landscapeImageUrl: imageUrl(entry.image?.image16x9_with_logo?.player?.url),
            portraitImageUrl: hasPortrait ? imageUrl(portrait) : nil
        )
    }

    private static func imageUrl(_ address: String?) -> URL? {
        guard let address, address.hasPrefix("https://") else { return nil }
        return URL(string: address)
    }

    static func isVariant(_ title: String) -> Bool {
        isVariantTitle(title) || variantPrefixes.contains { title.hasPrefix($0) }
    }

    /// Titles of episodes contain their number like "(2/4)".
    private static func number(of entry: OrfEntry) -> Int? {
        entry.title.firstMatch(of: #/\((\d+)/\d+\)/#).flatMap { Int($0.1) }
    }
}
