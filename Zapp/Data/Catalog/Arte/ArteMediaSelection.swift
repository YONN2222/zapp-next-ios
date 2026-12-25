import Foundation

nonisolated enum ArteError: Error, Equatable {
    case noPlayerData
    case noTitle
    case noStream
}

/// Turns a player config into the playable show.
nonisolated enum ArteMediaSelection {
    /// `now` is the time at which the video is going to be played.
    static func show(_ item: CatalogItem, config: ArtePlayerConfig, now: Date) throws -> MediathekShow {
        guard let attributes = config.data?.attributes else {
            throw ArteError.noPlayerData
        }
        if attributes.restriction?.geoblocking?.restrictedArea == true {
            throw VideoBlockedError.region
        }
        try checkTimeSlot(attributes.restriction?.timeSlot, now: now)

        let versions = versions(attributes.streams?.elements ?? [])
        guard let standard = versions.first else {
            throw ArteError.noStream
        }
        let metadata = attributes.metadata
        guard let title = metadata?.title else {
            throw ArteError.noTitle
        }
        // The answer calls an episode "The Paradise - Staffel 1 (1/8)" and never names its series
        let isEpisode = item.seriesId != nil

        return MediathekShow(
            id: item.id,
            topic: isEpisode ? item.subtitle ?? title : title,
            title: isEpisode ? item.title : metadata?.subtitle ?? title,
            description: metadata?.description,
            channel: "ARTE",
            date: Date(iso: attributes.rights?.begin),
            duration: metadata?.duration?.seconds,
            // The player finds the languages by the program id in this address.
            website: metadata?.link?.url ?? "https://www.arte.tv/de/videos/\(item.id)/",
            version: standard,
            // A single stream contains all languages itself
            versions: versions.count > 1 ? versions : []
        )
    }

    private static func checkTimeSlot(_ timeSlot: ArtePlayerTimeSlot?, now: Date) throws {
        guard let start = Date(iso: timeSlot?.startDate),
              let end = Date(iso: timeSlot?.endDate),
              now < start || now > end else {
            return
        }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = TimeZone(identifier: "Europe/Berlin")
        clock.dateFormat = "HH:mm"
        throw VideoBlockedError.age(availableFrom: clock.string(from: start))
    }

    /// There is either one stream with all languages or one stream per language.
    /// German audio comes first, then German subtitles, then the main version.
    private static func versions(_ streams: [ArtePlayerStream]) -> [VideoVersion] {
        let sorted = streams.sorted {
            (languageRank($0), $0.slot ?? 0) < (languageRank($1), $1.slot ?? 0)
        }
        return sorted.compactMap { stream in
            guard let url = stream.url else { return nil }
            let version = stream.versions?.elements.first
            let label = version?.label ?? version?.audioLanguage.map { VideoLanguage.label($0) } ?? ""
            return VideoVersion(label: label, language: version?.audioLanguage, url_hls: url)
        }
    }

    private static func languageRank(_ stream: ArtePlayerStream) -> Int {
        let versions = stream.versions?.elements ?? []

        if versions.contains(where: { $0.audioLanguage == "de" && $0.audioDescription != true }) {
            return 0
        }
        if versions.contains(where: { $0.subtitleLanguage == "de" }) {
            return 1
        }
        return 2
    }
}
