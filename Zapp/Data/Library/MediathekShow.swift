import Foundation

nonisolated struct MediathekShow: Identifiable, Codable, Hashable, Sendable {
    var id: String
    let topic: String
    let title: String
    let description: String?
    var channel: String
    let timestamp: Int
    let size: Int
    let duration: Int?
    let filmlisteTimestamp: Int
    let url_website: String?
    var url_video: String
    var url_video_low: String?
    var url_video_hd: String?
    /// Only shows from the catalog have an adaptive stream. It is preferred for playback, files for downloads.
    var url_hls: String?
    /// Only shows from the catalog have an image.
    var imageUrl: String?
    /// Address the catalog source loads the details from.
    var detailsUrl: String?
    /// When the broadcaster removes it, if the catalog says so.
    var availableUntil: Date?
    /// If the broadcaster names one.
    var minimumAge: Int?
    /// Library id and season of the series, only for episodes from the catalog.
    var seriesId: String?
    var seasonTitle: String?
    var episodeNumber: Int?
    /// Key of a group in "row-groups.json", if it is known.
    var genre: String?
    /// Other languages and subtitles. Only known while a video is loaded for playback, they are never saved.
    var versions: [VideoVersion] = []
    var subtitles: [VideoSubtitle] = []

    private enum CodingKeys: String, CodingKey {
        case id, topic, title, description, channel, timestamp, size, duration, filmlisteTimestamp
        case url_website, url_video, url_video_low, url_video_hd, url_hls
        case imageUrl, detailsUrl, availableUntil, minimumAge, seriesId, seasonTitle, episodeNumber, genre
    }

    var videoUrl: URL? { URL(string: url_video) }
    var videoUrlLow: URL? { url_video_low.flatMap { URL(string: $0) } }
    var videoUrlHd: URL? { url_video_hd.flatMap { URL(string: $0) } }
    var websiteUrl: URL? { url_website.flatMap { URL(string: $0) } }
    var preferredThumbnailURL: URL? {
        videoUrlLow ?? videoUrl ?? videoUrlHd
    }
    
    enum Quality: String, CaseIterable, Codable, Sendable {
        case low = "Low"
        case medium = "Medium"
        case high = "High"
        
        func url(from show: MediathekShow) -> URL? {
            switch self {
            case .low: return show.videoUrlLow ?? show.videoUrl
            case .medium: return show.videoUrl
            case .high: return show.videoUrlHd ?? show.videoUrl
            }
        }

        var localizedName: String {
            switch self {
            case .low:
                return NSLocalizedString("player_quality_low", comment: "Low quality option")
            case .medium:
                return NSLocalizedString("player_quality_medium", comment: "Medium quality option")
            case .high:
                return NSLocalizedString("player_quality_high", comment: "High quality option")
            }
        }
    }
    
    var supportedQualities: [Quality] {
        Quality.allCases.filter { url(for: $0) != nil }
    }
    
    /// Without a file the stream is stored.
    var storesStream: Bool { supportedQualities.isEmpty && adaptiveUrl != nil }

    /// Empty if it can not be downloaded.
    var downloadQualities: [Quality] {
        storesStream ? Quality.allCases : supportedQualities
    }

    /// Without the part after the question mark, because the access keys in it change while the file stays the same.
    func downloadAddress(for quality: Quality) -> String? {
        let url = storesStream ? adaptiveUrl : url(for: quality)
        return url?.absoluteString.components(separatedBy: "?").first
    }

    func url(for quality: Quality) -> URL? {
        quality.url(from: self)
    }

    var adaptiveUrl: URL? { url_hls.flatMap { URL(string: $0) } }

    /// An adaptive stream can be limited to every quality, files only exist in some.
    var playbackQualities: [Quality] {
        adaptiveUrl == nil ? supportedQualities : Quality.allCases
    }

    func playbackUrl(for quality: Quality) -> URL? {
        adaptiveUrl ?? url(for: quality)
    }
}

nonisolated extension MediathekShow {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        topic = try container.decode(String.self, forKey: .topic)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        channel = try container.decode(String.self, forKey: .channel)
        timestamp = try container.decode(Int.self, forKey: .timestamp)
        // The list of MediathekView has null for videos of ARTE
        size = try container.decodeIfPresent(LenientNumber.self, forKey: .size)?.value ?? 0
        duration = try container.decodeIfPresent(LenientNumber.self, forKey: .duration)?.value
        filmlisteTimestamp = try container.decode(Int.self, forKey: .filmlisteTimestamp)
        url_website = try container.decodeIfPresent(String.self, forKey: .url_website)
        url_video = try container.decode(String.self, forKey: .url_video)
        url_video_low = try container.decodeIfPresent(String.self, forKey: .url_video_low)
        url_video_hd = try container.decodeIfPresent(String.self, forKey: .url_video_hd)
        url_hls = try container.decodeIfPresent(String.self, forKey: .url_hls)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        detailsUrl = try container.decodeIfPresent(String.self, forKey: .detailsUrl)
        availableUntil = try container.decodeIfPresent(Date.self, forKey: .availableUntil)
        minimumAge = try container.decodeIfPresent(Int.self, forKey: .minimumAge)
        seriesId = try container.decodeIfPresent(String.self, forKey: .seriesId)
        seasonTitle = try container.decodeIfPresent(String.self, forKey: .seasonTitle)
        episodeNumber = try container.decodeIfPresent(Int.self, forKey: .episodeNumber)
        genre = try container.decodeIfPresent(String.self, forKey: .genre)
    }
}
