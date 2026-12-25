/// The answers of DW, reduced to what the app uses. Everything that can be missing is optional.
nonisolated struct DwList: Decodable, Sendable {
    let items: LenientList<DwTeaser>
}

nonisolated struct DwTeaser: Decodable, Sendable {
    let type: String?
    let name: String?
    let teaserText: String?
    let duration: Int?
    let image: DwImage?
    let reference: DwReference?
}

nonisolated struct DwReference: Decodable, Sendable {
    let id: Int?
}

nonisolated struct DwImage: Decodable, Sendable {
    let sizes: LenientList<DwImageSize>
}

nonisolated struct DwImageSize: Decodable, Sendable {
    let width: Int?
    let url: String?
}

nonisolated struct DwDetail: Decodable, Sendable {
    let name: String?
    let teaser: String?
    let categoryName: String?
    let permaLink: String?
    let displayDate: String?
    let mainContent: DwContent
}

nonisolated struct DwContent: Decodable, Sendable {
    let duration: Int?
    let sources: LenientList<DwMedia>
}

nonisolated struct DwMedia: Decodable, Sendable {
    /// "mp4" or "HLS".
    let format: String?
    let url: String?
    /// For MP4 files the size, for example "avc_1280x720".
    let quality: String?
}
