/// The answers of SRF, reduced to what the app uses. Everything that can be missing is optional.
nonisolated struct SrfMediaList: Decodable, Sendable {
    let mediaList: LenientList<SrfMedia>
}

/// A video in a list, or the chapter of a media composition.
nonisolated struct SrfMedia: Decodable, Sendable {
    let id: String?
    let urn: String?
    let type: String?
    let title: String?
    let lead: String?
    let description: String?
    let imageUrl: String?
    let date: String?
    /// Milliseconds.
    let duration: Int?
    let validTo: String?
    let blockReason: String?
    let show: SrfShow?
    let resourceList: LenientList<SrfResource>?
}

nonisolated struct SrfShow: Decodable, Sendable {
    let id: String?
    let title: String?
    let lead: String?
    let imageUrl: String?
    let posterImageUrl: String?
    let posterImageIsFallbackUrl: Bool?
    let transmission: String?
    let numberOfEpisodes: Int?
}

/// A show of the list of all shows, the only answer that names the topics by their id.
nonisolated struct SrfListedShow: Decodable, Sendable {
    let show: SrfShow
    let topicIds: [String]

    private enum CodingKeys: String, CodingKey {
        case topicList
    }

    init(from decoder: any Decoder) throws {
        show = try SrfShow(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topicIds = try container.decodeIfPresent([String].self, forKey: .topicList) ?? []
    }
}

nonisolated struct SrfShowList: Decodable, Sendable {
    let data: LenientList<SrfListedShow>
}

nonisolated struct SrfSearchResult: Decodable, Sendable {
    let searchResultShowList: LenientList<SrfShow>
}

nonisolated struct SrfEpisodeComposition: Decodable, Sendable {
    let show: SrfShow?
    let episodeList: LenientList<SrfEpisode>
    /// Address of the following, older episodes.
    let next: String?
}

nonisolated struct SrfEpisode: Decodable, Sendable {
    let mediaList: LenientList<SrfMedia>
}

nonisolated struct SrfMediaComposition: Decodable, Sendable {
    let chapterUrn: String?
    let show: SrfShow?
    let chapterList: LenientList<SrfMedia>
}

nonisolated struct SrfResource: Decodable, Sendable {
    let url: String?
    let mimeType: String?
    let quality: String?
    let tokenType: String?
    let drmList: LenientList<SrfDrm>?
    let audioTrackList: LenientList<SrfAudioTrack>?
}

/// Only its presence matters: the app can not play protected streams.
nonisolated struct SrfDrm: Decodable, Sendable {}

nonisolated struct SrfAudioTrack: Decodable, Sendable {
    let isAudioDescription: Bool?
}
