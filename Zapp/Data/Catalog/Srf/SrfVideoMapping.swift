import Foundation

nonisolated enum SrfError: Error, Equatable {
    case noChapter
    case noStream
    case unavailable(reason: String)
}

/// Turns a media composition into the playable show.
nonisolated enum SrfVideoMapping {
    static func show(from composition: SrfMediaComposition, item: CatalogItem) throws -> MediathekShow {
        let chapters = composition.chapterList.elements
        guard let chapter = chapters.first(where: { $0.urn == composition.chapterUrn }) else {
            throw SrfError.noChapter
        }
        try checkBlock(chapter.blockReason)

        let resources = playableResources(chapter)
        let hls = resources.filter { $0.mimeType == "application/x-mpegURL" }
        let mp4 = resources.filter { $0.mimeType == "video/mp4" }
        let hlsUrl = (hls.first { $0.quality == "HD" } ?? hls.first)?.url
        let highUrl = mp4.first { $0.quality == "HD" }?.url
        let normalUrl = mp4.first { $0.quality != "HD" }?.url ?? highUrl

        if hlsUrl == nil && normalUrl == nil {
            throw SrfError.noStream
        }

        let title = chapter.title ?? item.title

        return MediathekShow(
            id: item.libraryId,
            topic: composition.show?.title ?? title,
            title: title,
            description: chapter.description ?? chapter.lead,
            channel: "SRF",
            date: Date(iso: chapter.date),
            duration: chapter.duration.map { $0 / 1000 },
            website: "https://www.srf.ch/play/tv/redirect/detail/\(item.id)",
            version: VideoVersion(
                label: "",
                url_video: normalUrl ?? "",
                url_video_hd: highUrl == normalUrl ? nil : highUrl,
                url_hls: hlsUrl
            )
        )
    }

    private static func checkBlock(_ reason: String?) throws {
        guard let reason else { return }
        if reason == "GEOBLOCK" { throw VideoBlockedError.region }
        // For example "AGERATING16"
        if reason.hasPrefix("AGERATING") { throw VideoBlockedError.age(rating: Int(reason.filter(\.isNumber))) }
        throw SrfError.unavailable(reason: reason)
    }

    /// Without protected streams, streams that need a token and audio description only.
    private static func playableResources(_ chapter: SrfMedia) -> [SrfResource] {
        (chapter.resourceList?.elements ?? []).filter { resource in
            let tracks = resource.audioTrackList?.elements ?? []
            let onlyAudioDescription = !tracks.isEmpty && tracks.allSatisfy { $0.isAudioDescription == true }
            return resource.url?.hasPrefix("https://") == true
                && (resource.drmList?.elements ?? []).isEmpty
                && (resource.tokenType ?? "NONE") == "NONE"
                && !onlyAudioDescription
        }
    }
}
