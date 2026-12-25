import Foundation

/// Turns ZDF teasers into catalog items. Teasers the app cannot open, like collection pages
/// or links, have no item.
nonisolated enum ZdfTeaserMapping {
    static func items(_ teasers: [ZdfTeaser]) -> [CatalogItem] {
        teasers.compactMap(item)
    }

    static func item(_ teaser: ZdfTeaser) -> CatalogItem? {
        let typeName = teaser.typeName ?? ""

        if typeName == "Video" {
            return videoItem(teaser.fields)
        }
        if typeName == "MovieSmartCollection" {
            return filmItem(teaser)
        }
        if typeName.hasSuffix("SmartCollection") {
            return collectionItem(teaser, kind: .series)
        }
        return nil
    }

    static func videoItem(_ video: ZdfVideo) -> CatalogItem? {
        guard video.contentType != "TRAILER", !isVariantTitle(video.title ?? ""),
              let id = video.canonical,
              let title = video.teaser?.title ?? video.title
        else { return nil }

        let isLive = video.currentMediaType?.contains("LIVE") == true
        let media = mainMedia(video)
        let station = isLive ? media?.tvService ?? video.contentOwner?.title : video.contentOwner?.title
        let seriesTitle = video.smartCollection?.title

        return CatalogItem(
            id: id,
            source: .zdf,
            kind: isLive ? .live : .video,
            title: title,
            subtitle: seriesTitle == title ? nil : seriesTitle,
            description: video.teaser?.description,
            channel: channel(station),
            landscapeImageUrl: landscapeImage(video.teaser),
            durationSeconds: media?.duration,
            availableUntil: Date(iso: video.availability?.vod?.visibleTo),
            countryLimit: countryLimit(media?.geoLocation),
            minimumAge: CatalogItem.minimumAge(from: video.availability?.vod?.fsk)
        )
    }

    /// Other regions like "EBU" are not clear enough to block anything.
    private static func countryLimit(_ region: String?) -> CountryLimit? {
        switch region?.uppercased() {
        case "DE": CountryLimit(allowed: ["DE"])
        case "DACH": CountryLimit(allowed: ["DE", "AT", "CH"])
        default: nil
        }
    }

    static func episodes(_ videos: [ZdfVideo]) -> [Episode] {
        videos.compactMap { video in
            guard let item = videoItem(video) else { return nil }
            return Episode(
                item: item,
                number: video.episodeInfo?.episodeNumber,
                publishedAt: Date(iso: video.editorialDate)
            )
        }
    }

    /// Films and live streams have one main version, others are for example sign language.
    static func mainMedia(_ video: ZdfVideo) -> ZdfMedia? {
        let media = video.currentMedia?.nodes?.elements ?? []
        return media.first { $0.vodMediaType == "DEFAULT" } ?? media.first
    }

    /// Uses the spelling of the classic search.
    static func channel(_ name: String?) -> String? {
        switch name?.lowercased() {
        case "3sat": "3sat"
        case "phoenix": "PHOENIX"
        default: name
        }
    }

    /// A film is shown with the texts of its collection, but plays its video.
    private static func filmItem(_ teaser: ZdfTeaser) -> CatalogItem? {
        guard let video = teaser.video, let played = videoItem(video) else { return nil }
        var film = collectionItem(teaser, kind: .video, id: played.id, durationSeconds: played.durationSeconds)
        film?.availableUntil = played.availableUntil
        film?.countryLimit = played.countryLimit
        film?.minimumAge = played.minimumAge
        return film
    }

    private static func collectionItem(
        _ teaser: ZdfTeaser,
        kind: CatalogItemKind,
        id: String? = nil,
        durationSeconds: Int? = nil
    ) -> CatalogItem? {
        let fields = teaser.fields
        guard let id = id ?? fields.canonical, let title = fields.teaser?.title ?? fields.title else { return nil }

        return CatalogItem(
            id: id,
            source: .zdf,
            kind: kind,
            title: title,
            description: fields.teaser?.description,
            channel: channel(fields.contentOwner?.title),
            landscapeImageUrl: landscapeImage(fields.teaser),
            durationSeconds: durationSeconds,
            // ZDF also counts 1 for shows that only have a list of episodes
            seasonCount: teaser.countSeasons.flatMap { $0 > 1 ? $0 : nil }
        )
    }

    /// ZDF has no real posters, so there is never a portrait image.
    private static func landscapeImage(_ text: ZdfTeaserText?) -> URL? {
        let layouts = text?.imageWithoutLogo?.layouts
        let address = layouts?.dim1920X1080 ?? layouts?.dim1280X720 ?? layouts?.dim768X432 ?? layouts?.dim384X216
        return address.flatMap { URL(string: $0) }
    }
}
