import Foundation

/// Turns the page of a video into the playable show.
nonisolated enum OrfVideoMapping {
    /// Adaptive streams first, then the single qualities from high to low.
    private static let qualities = ["QXA", "QXB", "Q8C", "Q6A", "Q4A"]
    /// Addresses of placeholder clips.
    private static let placeholders = ["/Jugendschutz", "/no_drm_support", "/schwarzung"]

    static func video(from data: OrfPageData) throws -> OrfEntry {
        guard let video = try data.entry(with: "sources") else {
            throw OrfError.noVideo
        }
        return video
    }

    static func show(_ video: OrfEntry) throws -> MediathekShow {
        if video.has_active_youth_protection == true {
            throw VideoBlockedError.age(availableFrom: startTime(video.youth_protection_type))
        }
        guard video.is_drm_protected != true, let stream = preferredStreamUrl(video) else {
            throw OrfError.noStream
        }

        return MediathekShow(
            id: String(video.id),
            topic: video.profile_title ?? video.title,
            title: video.title,
            description: video.description,
            channel: "ORF",
            date: Date(iso: video.date),
            duration: video.duration_seconds,
            website: video.share_body,
            version: VideoVersion(label: "", url_hls: stream)
        )
    }

    /// The type looks like "limited-20-06": playable from 20 to 6 o'clock.
    private static func startTime(_ type: String?) -> String {
        guard let hour = type?.firstMatch(of: #/limited-(\d\d)-/#)?.1 else { return "22:00" }
        return "\(hour):00"
    }

    private static func preferredStreamUrl(_ video: OrfEntry) -> String? {
        let streams = (video.sources?.hls?.elements ?? []).filter { stream in
            stream.is_drm_protected != true
                && stream.src.hasPrefix("https://")
                && !placeholders.contains { stream.src.contains($0) }
        }
        return qualities.lazy
            .compactMap { quality in streams.first { $0.quality_key == quality }?.src }
            .first
    }
}
