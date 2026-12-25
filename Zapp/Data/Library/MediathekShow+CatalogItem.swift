import Foundation

nonisolated extension MediathekShow {
    /// A video of the catalog. Some facts only exist in the classic search.
    init(
        id: String, topic: String, title: String, description: String?, channel: String, date: Date?, duration: Int?,
        website: String?, version: VideoVersion, versions: [VideoVersion] = [], subtitles: [VideoSubtitle] = []
    ) {
        self.init(
            id: id, topic: topic, title: title, description: description, channel: channel,
            timestamp: date.map { Int($0.timeIntervalSince1970) } ?? 0, size: 0, duration: duration, filmlisteTimestamp: 0,
            url_website: website, url_video: version.url_video, url_video_low: version.url_video_low,
            url_video_hd: version.url_video_hd, url_hls: version.url_hls, versions: versions, subtitles: subtitles
        )
    }

    /// Only for the library. It has no video address, that is loaded when the show is played.
    init(item: CatalogItem) {
        self.init(
            id: item.libraryId, topic: item.subtitle ?? "", title: item.title, description: nil, channel: item.channel ?? "",
            timestamp: 0, size: 0, duration: item.durationSeconds, filmlisteTimestamp: 0, url_website: nil, url_video: ""
        )
        imageUrl = (item.landscapeImageUrl ?? item.portraitImageUrl)?.absoluteString
        detailsUrl = item.detailsUrl?.absoluteString
        minimumAge = item.minimumAge
        seriesId = item.seriesId
        seasonTitle = item.seasonTitle
        episodeNumber = item.episodeNumber
    }

    /// Nil if this show does not come from the catalog but from the classic search.
    var catalogItem: CatalogItem? {
        guard let (source, itemId) = CatalogItem.parse(libraryId: id) else { return nil }

        return CatalogItem(
            id: itemId,
            source: source,
            kind: .video,
            title: title,
            subtitle: topic,
            description: description,
            channel: channel,
            landscapeImageUrl: imageUrl.flatMap { URL(string: $0) },
            durationSeconds: duration,
            detailsUrl: detailsUrl.flatMap { URL(string: $0) },
            availableUntil: availableUntil,
            minimumAge: minimumAge,
            seriesId: seriesId,
            seasonTitle: seasonTitle,
            episodeNumber: episodeNumber
        )
    }
}
