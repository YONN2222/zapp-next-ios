/// The parts of the phoenix answers that the app reads. The names are those of the answers.
nonisolated struct PhoenixPage: Decodable, Sendable {
    let meta: PhoenixMeta?
    let content: PhoenixContent?

    var teasers: [PhoenixTeaser] {
        content?.items?.elements ?? []
    }
}

nonisolated struct PhoenixMeta: Decodable, Sendable {
    let description: String?
}

nonisolated struct PhoenixContent: Decodable, Sendable {
    let items: LenientList<PhoenixTeaser>?
    let next_url: String?
}

/// A link to a show or to an article, which may have a video.
nonisolated struct PhoenixTeaser: Decodable, Sendable {
    let link: String
    let titel: String
    let subtitel: String?
    let vorspann: String?
    /// Written like "2025-08-21 11:15:00".
    let online: String?
    let bild_ml: String?
    let inhalt_video: Bool?
    let typ: String?
}

nonisolated struct PhoenixArticle: Decodable, Sendable {
    let absaetze: LenientList<PhoenixParagraph>

    /// Live streams are no videos of the article.
    func videoId() throws -> Int {
        let video = absaetze.elements.first { $0.videoId != nil && $0.subtype != "live" }
        guard let id = video?.videoId else {
            throw PhoenixError.noVideo
        }
        return id
    }
}

nonisolated struct PhoenixParagraph: Decodable, Sendable {
    let subtype: String?
    let videoId: Int?

    private nonisolated enum CodingKeys: String, CodingKey {
        case typ, subtype, content
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        subtype = try container.decodeIfPresent(String.self, forKey: .subtype)
        // Other paragraphs have texts and lists as content
        let isVideo = try container.decodeIfPresent(String.self, forKey: .typ) == "video-smubl"
        videoId = isVideo ? try container.decode(Int.self, forKey: .content) : nil
    }
}

nonisolated struct PhoenixVideoDetails: Decodable, Sendable {
    let title: String
    let leadParagraph: String?
    let editorialDate: String?
    let sharingUrl: String?
    let brand: PhoenixBrand?
    let mainVideoContent: PhoenixVideoContent?

    private nonisolated enum CodingKeys: String, CodingKey {
        case title, leadParagraph, editorialDate, mainVideoContent
        case sharingUrl = "http://zdf.de/rels/sharing-url"
        case brand = "http://zdf.de/rels/brand"
    }
}

nonisolated struct PhoenixBrand: Decodable, Sendable {
    let title: String?
}

nonisolated struct PhoenixVideoContent: Decodable, Sendable {
    let target: PhoenixVideoTarget?

    private nonisolated enum CodingKeys: String, CodingKey {
        case target = "http://zdf.de/rels/target"
    }
}

nonisolated struct PhoenixVideoTarget: Decodable, Sendable {
    let ptmdTemplate: String?

    private nonisolated enum CodingKeys: String, CodingKey {
        case ptmdTemplate = "http://zdf.de/rels/streams/ptmd-template"
    }
}

/// The limits in the list of streams, which the ZDF source does not need.
nonisolated struct PhoenixRestrictions: Decodable, Sendable {
    let attributes: Attributes?

    nonisolated struct Attributes: Decodable, Sendable {
        let fsk: Attribute?
    }

    nonisolated struct Attribute: Decodable, Sendable {
        let value: String?
    }
}
