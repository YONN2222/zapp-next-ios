import Foundation

/// Turns a video and the list of its streams into the playable show.
nonisolated enum ZdfVideoMapping {
    /// Check this before loading the streams, they are not available while the video is blocked.
    static func checkAge(_ video: ZdfVideo) throws {
        guard video.availability?.fskBlocked == true else { return }

        throw VideoBlockedError.age(rating: CatalogItem.minimumAge(from: video.availability?.vod?.fsk))
    }

    static func show(_ video: ZdfVideo, streams ptmd: ZdfPtmd, signLanguage: ZdfPtmd? = nil) throws -> MediathekShow {
        guard let id = video.canonical, let title = video.teaser?.title ?? video.title else {
            throw ZdfError("ZDF video has no title.")
        }

        guard let standard = ZdfVersions.standard(ptmd) else {
            throw ZdfError("ZDF video has no playable stream.")
        }

        let media = ZdfTeaserMapping.mainMedia(video)
        let milliseconds = ptmd.attributes?.duration?.value

        var show = MediathekShow(
            id: id,
            topic: video.smartCollection?.title ?? title,
            title: title,
            description: video.teaser?.description,
            channel: ZdfTeaserMapping.channel(media?.tvService ?? video.contentOwner?.title) ?? "ZDF",
            date: Date(iso: video.editorialDate),
            duration: media?.duration ?? milliseconds.map { $0 / 1000 },
            website: video.sharingUrl,
            version: standard,
            versions: ZdfVersions.versions(ptmd) + (signLanguage.map(ZdfVersions.signLanguage) ?? []),
            subtitles: ZdfVersions.subtitles(ptmd)
        )
        show.minimumAge = CatalogItem.minimumAge(from: video.availability?.vod?.fsk)
        return show
    }
}
