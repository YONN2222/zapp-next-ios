import Foundation

nonisolated enum PhoenixError: Error, Equatable {
    case noVideo
}

/// Turns a phoenix video into the playable show. phoenix uses the stream lists of ZDF.
nonisolated enum PhoenixVideoMapping {
    static func show(videoId: Int, details: PhoenixVideoDetails, streams: ZdfPtmd) throws -> MediathekShow {
        let video = ZdfVideo(
            canonical: String(videoId),
            title: details.title,
            teaser: ZdfTeaserText(title: details.title, description: details.leadParagraph, imageWithoutLogo: nil),
            contentOwner: ZdfTitle(title: "Phoenix"),
            editorialDate: details.editorialDate,
            contentType: nil,
            currentMediaType: nil,
            episodeInfo: nil,
            smartCollection: details.brand.map { ZdfTitle(title: $0.title) },
            availability: nil,
            currentMedia: nil,
            sharingUrl: details.sharingUrl
        )
        return try ZdfVideoMapping.show(video, streams: streams)
    }

    /// The answer only names the age rating, so the usual German broadcasting times apply until 6 o'clock.
    static func checkAge(_ restrictions: PhoenixRestrictions, now: Date) throws {
        let startHour: Int
        switch restrictions.attributes?.fsk?.value {
        case "fsk12": startHour = 20
        case "fsk16": startHour = 22
        case "fsk18": startHour = 23
        default: return
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        let hour = calendar.component(.hour, from: now)
        if hour >= 6 && hour < startHour {
            throw VideoBlockedError.age(availableFrom: "\(startHour):00")
        }
    }
}
