import Foundation

/// One playing of a show. Also part of the backup file, so Android uses the same names.
nonisolated struct HistoryEntry: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    /// Library id, for example "ard:Y3JpZDovL". Shows of the classic search have no source in front.
    let showId: String
    let title: String
    let channel: String
    /// Nil if the show belongs to no series.
    var seriesId: String?
    var seriesTitle: String?
    /// Key of a group in "row-groups.json", if it is known.
    var genre: String?
    var imageUrl: String?
    var detailsUrl: String?
    /// Only for shows of the classic search, all others are asked for a new address.
    var videoUrl: String?
    let start: Date
    var end: Date
    /// Time the show was really running, without pauses and jumps.
    var playedSeconds: Double
    /// Length of the whole show in seconds.
    var length: Double
    /// How far the viewer got, from 0 to 1.
    var share: Double

    /// Same limit as for the progress in the library.
    var isFinished: Bool { share >= 0.95 }
}

nonisolated extension HistoryEntry {
    init(show: MediathekShow, start: Date) {
        let isFromCatalog = CatalogItem.parse(libraryId: show.id) != nil
        // The classic search has no series, but the topic of an episode is the name of its series
        let belongsToSeries = show.topic != show.title && (show.seriesId != nil || !isFromCatalog)
        id = UUID()
        showId = show.id
        title = show.title
        channel = show.channel
        seriesId = show.seriesId
        seriesTitle = belongsToSeries && !show.topic.isEmpty ? show.topic : nil
        genre = show.genre
        imageUrl = show.imageUrl
        detailsUrl = show.detailsUrl
        videoUrl = isFromCatalog ? nil : show.url_video
        self.start = start
        end = start
        playedSeconds = 0
        length = 0
        share = 0
    }

    /// To open or play it again.
    var show: MediathekShow {
        var show = MediathekShow(
            id: showId, topic: seriesTitle ?? "", title: title, description: nil, channel: channel, timestamp: 0, size: 0,
            duration: Int(length), filmlisteTimestamp: 0, url_website: nil, url_video: videoUrl ?? ""
        )
        show.imageUrl = imageUrl
        show.detailsUrl = detailsUrl
        show.seriesId = seriesId
        show.genre = genre
        return show
    }
}
