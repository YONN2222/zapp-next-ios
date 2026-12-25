/// The answer of a ptmd request, which lists the streams of one video.
nonisolated struct ZdfPtmd: Decodable, Sendable {
    let attributes: ZdfPtmdAttributes?
    let priorityList: LenientList<ZdfPriority>?
    let captions: LenientList<ZdfCaption>?

    var isLimitedToCountries: Bool {
        (attributes?.geoLocation?.value ?? "none") != "none"
    }
}

nonisolated struct ZdfCaption: Decodable, Sendable {
    let format: String?
    let language: String?
    /// "hoh" for hard of hearing.
    let `class`: String?
    let uri: String?
}

nonisolated struct ZdfPtmdAttributes: Decodable, Sendable {
    let duration: ZdfNumber?
    let geoLocation: ZdfText?
}

nonisolated struct ZdfText: Decodable, Sendable {
    let value: String?
}

nonisolated struct ZdfNumber: Decodable, Sendable {
    let value: Int?
}

nonisolated struct ZdfPriority: Decodable, Sendable {
    let formitaeten: LenientList<ZdfFormat>?
}

nonisolated struct ZdfFormat: Decodable, Sendable {
    let mimeType: String?
    let facets: [String]?
    let qualities: LenientList<ZdfQuality>?
}

nonisolated struct ZdfQuality: Decodable, Sendable {
    let quality: String?
    let highestVerticalResolution: Int?
    let audio: ZdfAudio?
}

nonisolated struct ZdfAudio: Decodable, Sendable {
    let tracks: LenientList<ZdfTrack>?
}

nonisolated struct ZdfTrack: Decodable, Sendable {
    let audioClass: String?
    let language: String?
    let uri: String?

    nonisolated enum CodingKeys: String, CodingKey {
        case audioClass = "class"
        case language, uri
    }
}
