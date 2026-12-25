@testable import Zapp

enum TestShow {
    static func make(id: String, topic: String = "", address: String = "https://example.org/video.mp4") -> MediathekShow {
        MediathekShow(
            id: id, topic: topic, title: "Film", description: nil, channel: "ARD", timestamp: 0, size: 0,
            duration: nil, filmlisteTimestamp: 0, url_website: nil, url_video: address,
            url_video_low: nil, url_video_hd: nil
        )
    }
}
