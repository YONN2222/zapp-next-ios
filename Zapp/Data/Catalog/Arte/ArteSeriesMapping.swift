import Foundation

/// Turns a collection of ARTE into seasons and episodes.
nonisolated enum ArteSeriesMapping {
    static func isSeason(_ zone: ArteZone) -> Bool {
        zone.code?.hasPrefix("collection_subcollection_") == true
    }

    /// The zones with the episodes: one per season, or the list of all videos if there are no seasons.
    static func seasonZones(of collection: ArtePage) -> [ArteZone] {
        let zonesWithVideos = collection.zones.elements.filter { zone in
            zone.content?.data?.elements.contains { $0.kind?.code == "SHOW" } == true
        }
        let seasons = zonesWithVideos.filter { isSeason($0) }

        if !seasons.isEmpty {
            return seasons
        }
        return zonesWithVideos.filter { $0.code?.hasPrefix("collection_videos_") == true }
    }

    /// Title and description of the collection itself.
    static func header(of collection: ArtePage) -> ArteTeaser? {
        let zone = collection.zones.elements.first { $0.code?.hasPrefix("collection_content_") == true }
        return zone?.content?.data?.elements.first
    }

    static func episodePage(from content: ArteContent?) -> EpisodePage {
        EpisodePage(
            episodes: (content?.data?.elements ?? []).compactMap { episode(from: $0) },
            nextPage: content?.pagination?.links?.next
        )
    }

    private static func episode(from teaser: ArteTeaser) -> Episode? {
        guard var item = ArteCatalogMapping.item(from: teaser, withPortrait: false), item.kind == .video else {
            return nil
        }
        let number = teaser.episodeInfo?.episode
        // The title of a numbered episode is the name of the series, the subtitle is its own name.
        if number != nil, let ownTitle = item.subtitle { item.title = ownTitle }
        item.subtitle = nil
        return Episode(item: item, number: number)
    }
}
