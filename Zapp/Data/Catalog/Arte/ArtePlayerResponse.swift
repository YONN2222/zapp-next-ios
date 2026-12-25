import Foundation

/// Answer of the player config request.
nonisolated struct ArtePlayerConfig: Decodable, Sendable {
    let data: ArtePlayerData?
}

nonisolated struct ArtePlayerData: Decodable, Sendable {
    let attributes: ArtePlayerAttributes?
}

nonisolated struct ArtePlayerAttributes: Decodable, Sendable {
    let metadata: ArtePlayerMetadata?
    let rights: ArtePlayerRights?
    let restriction: ArtePlayerRestriction?
    let streams: LenientList<ArtePlayerStream>?
}

nonisolated struct ArtePlayerMetadata: Decodable, Sendable {
    let title: String?
    let subtitle: String?
    let description: String?
    let duration: ArtePlayerDuration?
    let link: ArtePlayerLink?
}

nonisolated struct ArtePlayerDuration: Decodable, Sendable {
    let seconds: Int?
}

nonisolated struct ArtePlayerLink: Decodable, Sendable {
    let url: String?
}

nonisolated struct ArtePlayerRights: Decodable, Sendable {
    let begin: String?
}

nonisolated struct ArtePlayerRestriction: Decodable, Sendable {
    let geoblocking: ArtePlayerGeoblocking?
    /// Time in which a video with an age rating can be played.
    let timeSlot: ArtePlayerTimeSlot?
}

nonisolated struct ArtePlayerGeoblocking: Decodable, Sendable {
    let restrictedArea: Bool?
    /// Where the request came from, for example "DE".
    let userCountryCode: String?
}

nonisolated struct ArtePlayerTimeSlot: Decodable, Sendable {
    let startDate: String?
    let endDate: String?
}

nonisolated struct ArtePlayerStream: Decodable, Sendable {
    let url: String?
    /// Order of the streams, the first one is the main version.
    let slot: Int?
    let versions: LenientList<ArtePlayerVersion>?
}

nonisolated struct ArtePlayerVersion: Decodable, Sendable {
    /// For example "VOF-STA" for French with German subtitles, also part of old stream addresses.
    let code: String?
    let label: String?
    let audioLanguage: String?
    let subtitleLanguage: String?
    let audioDescription: Bool?
}
