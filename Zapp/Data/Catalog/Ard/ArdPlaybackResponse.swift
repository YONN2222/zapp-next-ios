import Foundation

// The part of a video answer that the player widget fills with streams.

nonisolated struct ArdMediaCollection: Decodable, Sendable {
    let embedded: ArdPlayback?
}

nonisolated struct ArdPlayback: Decodable, Sendable {
    let meta: ArdMeta?
    let streams: LenientList<ArdStream>?
    let subtitles: LenientList<ArdSubtitle>?
    let isGeoBlocked: Bool?
}

nonisolated struct ArdMeta: Decodable, Sendable {
    let durationSeconds: Int?
    let seriesTitle: String?
    let maturityContentRating: ArdAgeRating?
}

nonisolated struct ArdAgeRating: Decodable, Sendable {
    let age: Int?
    let isBlocked: Bool?
}

nonisolated struct ArdStream: Decodable, Sendable {
    let kind: String?
    let media: LenientList<ArdMedia>?
}

nonisolated struct ArdMedia: Decodable, Sendable {
    let url: String?
    let mimeType: String?
    let maxHResolutionPx: Int?
    let audios: LenientList<ArdAudio>?
}

nonisolated struct ArdAudio: Decodable, Sendable {
    let kind: String?
    /// Three letters like "deu", or "ov" for the original version.
    let languageCode: String?
}

nonisolated struct ArdSubtitle: Decodable, Sendable {
    let kind: String?
    let languageCode: String?
    let sources: LenientList<ArdSubtitleSource>?
}

nonisolated struct ArdSubtitleSource: Decodable, Sendable {
    let kind: String?
    let url: String?
}
