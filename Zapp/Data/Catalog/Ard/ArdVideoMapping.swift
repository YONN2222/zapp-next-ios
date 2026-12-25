import Foundation

/// Turns a single video of the ARD Mediathek into a playable show.
nonisolated enum ArdVideoMapping {
    /// Throws `VideoBlockedError` if the video is only available at night or not in this country.
    static func show(from page: ArdPage, item: CatalogItem) throws -> MediathekShow {
        let widgets = page.widgets?.elements ?? []
        guard let player = widgets.first(where: { $0.type?.hasPrefix("player_") == true }) else {
            throw ArdError.noPlayer
        }
        let playback = player.mediaCollection?.embedded

        try checkAge(page, player)

        guard let standard = ArdVersions.standard(playback) else {
            // "geo blocked" alone only means that the video is restricted to some countries
            if playback?.isGeoBlocked == true || player.geoblocked == true {
                throw VideoBlockedError.region
            }
            throw ArdError.noStream
        }

        let title = player.title.map(ArdItemMapping.mainTitle) ?? item.title
        let seriesTitle = player.show?.title ?? playback?.meta?.seriesTitle
        let publisher = player.publicationService?.name ?? page.publicationService?.name

        var show = MediathekShow(
            id: item.libraryId,
            topic: seriesTitle.map(ArdItemMapping.mainTitle) ?? title,
            title: title,
            description: player.synopsis,
            channel: publisher.map(ArdItemMapping.channel) ?? item.channel ?? "ARD",
            date: Date(iso: player.broadcastedOn),
            duration: playback?.meta?.durationSeconds,
            website: "https://www.ardmediathek.de/video/\(item.id)",
            version: standard,
            versions: ArdVersions.versions(playback),
            subtitles: ArdVersions.subtitles(playback)
        )
        show.minimumAge = minimumAge(page, player)
        return show
    }

    private static func checkAge(_ page: ArdPage, _ player: ArdWidget) throws {
        let rating = player.mediaCollection?.embedded?.meta?.maturityContentRating
        guard player.blockedByFsk == true || rating?.isBlocked == true else { return }
        throw VideoBlockedError.age(rating: minimumAge(page, player))
    }

    /// The rating also comes as text like "FSK16".
    private static func minimumAge(_ page: ArdPage, _ player: ArdWidget) -> Int? {
        player.mediaCollection?.embedded?.meta?.maturityContentRating?.age
            ?? CatalogItem.minimumAge(from: player.maturityContentRating ?? page.fskRating)
    }
}
