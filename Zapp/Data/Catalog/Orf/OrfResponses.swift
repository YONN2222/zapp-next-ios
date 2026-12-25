/// The parts of the ORF page data that the app reads. The names are those of the data.
nonisolated struct OrfLane: Decodable, Sendable {
    let id: String
    let title: String?
    let type: String?

    private nonisolated enum CodingKeys: String, CodingKey {
        case id, title, type
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        // Lanes of editors have a number, the built-in ones like "highlights" a name
        if let number = try? container.decode(Int.self, forKey: .id) {
            id = String(number)
        } else {
            id = try container.decode(String.self, forKey: .id)
        }
    }
}

nonisolated struct OrfList: Decodable, Sendable {
    let headline: String?
    let items: LenientList<OrfEntry>?
}

/// A video or a series (called profile by ORF). Each of them only fills a part of the fields.
nonisolated struct OrfEntry: Decodable, Sendable {
    let id: Int
    let title: String
    let description: String?
    let image: OrfImages?

    // Videos
    let video_type: String?
    let profile_title: String?
    let duration_seconds: Int?
    let date: String?
    let killdate: String?
    let right: String?
    let is_drm_protected: Bool?
    let is_oegs: Bool?
    let has_active_youth_protection: Bool?
    let youth_protection_type: String?
    let share_body: String?
    let sources: OrfSources?

    // Series
    let online_episode_count: Int?
    let newest_episode_id: Int?
    let oegs: Bool?
}

nonisolated struct OrfImages: Decodable, Sendable {
    let image16x9_with_logo: OrfImage?
    let image2x3_with_logo: OrfImage?
}

nonisolated struct OrfImage: Decodable, Sendable {
    let player: OrfImageFile?
}

nonisolated struct OrfImageFile: Decodable, Sendable {
    let url: String?
}

nonisolated struct OrfSources: Decodable, Sendable {
    let hls: LenientList<OrfStream>?
}

nonisolated struct OrfStream: Decodable, Sendable {
    let quality_key: String?
    let src: String
    let is_drm_protected: Bool?
}
