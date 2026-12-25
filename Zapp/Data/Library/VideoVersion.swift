import Foundation

/// One version of a video, e.g. the English one or the one with audio description. Each has its own files.
nonisolated struct VideoVersion: Hashable, Sendable {
    let label: String
    /// Audio language, nil if it is not known.
    var language: String?
    var startsWithSubtitles = false
    var url_video = ""
    var url_video_low: String?
    var url_video_hd: String?
    var url_hls: String?

    /// Not dubbed. Versions with additions such as "(Audiodeskription)" never count.
    var isOriginal: Bool {
        if language != nil { return VideoLanguage.isForeign(language) && !label.hasSuffix(")") }
        return label.contains(#/original|englisch|\bOV\b|\bOmU\b/#.ignoresCase())
    }
}

/// Subtitles in a WebVTT file next to the video.
nonisolated struct VideoSubtitle: Hashable, Sendable {
    let label: String
    let url: URL
}

/// Broadcasters use codes with two or three letters, like "de" and "deu".
nonisolated enum VideoLanguage {
    static func isGerman(_ code: String?) -> Bool {
        isSame(code, "de")
    }

    /// False if the language is not known.
    static func isForeign(_ code: String?) -> Bool {
        guard let code, !["und", "mul", "mis", "zxx"].contains(code) else { return false }
        return !isGerman(code)
    }

    static func isSame(_ first: String?, _ second: String?) -> Bool {
        guard let first, let second else { return false }
        return shortCode(first) == shortCode(second)
    }

    /// For example "Deutsch (Audiodeskription)".
    static func label(_ code: String, details: [String] = []) -> String {
        let name = code == "ov"
            ? String(localized: "player_version_original")
            : Locale.current.localizedString(forLanguageCode: shortCode(code)) ?? code
        return details.isEmpty ? name : "\(name) (\(details.joined(separator: ", ")))"
    }

    private static func shortCode(_ code: String) -> String {
        Locale.Language(identifier: code).languageCode?.identifier(.alpha2) ?? code
    }
}

nonisolated extension MediathekShow {
    /// The same show with the addresses of another version.
    func playing(_ version: VideoVersion) -> MediathekShow {
        var show = self
        show.url_video = version.url_video
        show.url_video_low = version.url_video_low
        show.url_video_hd = version.url_video_hd
        show.url_hls = version.url_hls
        return show
    }

    /// The version this show has the addresses of.
    func currentVersion(of versions: [VideoVersion]) -> VideoVersion? {
        versions.first { version in
            if let url_hls { return version.url_hls == url_hls }
            return [version.url_video, version.url_video_low, version.url_video_hd].contains(url_video)
        }
    }
}
