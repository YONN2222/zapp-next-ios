import Foundation

/// The languages and subtitles of an ARD video. Every version has its own files.
nonisolated enum ArdVersions {
    private nonisolated struct Kind: Hashable {
        let stream: String
        let audio: String
        let language: String
    }

    static func versions(_ playback: ArdPlayback?) -> [VideoVersion] {
        files(playback)
            .map { kind, media in version(kind, media) }
            .sorted { $0.label < $1.label }
    }

    /// The version with the normal sound. German wins if there are several languages.
    static func standard(_ playback: ArdPlayback?) -> VideoVersion? {
        let standard = files(playback)
            .filter { $0.key.stream == "main" && $0.key.audio == "standard" }
            .sorted { $0.key.language < $1.key.language }
        let german = standard.first { $0.key.language == "deu" }
        return (german ?? standard.first).map { version($0.key, $0.value) }
    }

    static func subtitles(_ playback: ArdPlayback?) -> [VideoSubtitle] {
        (playback?.subtitles?.elements ?? []).compactMap { subtitle in
            let file = subtitle.sources?.elements.first { $0.kind == "webvtt" }
            guard let address = file?.url, address.hasPrefix("https://"), let url = URL(string: address) else { return nil }
            let details = subtitle.kind == "closed-captions" ? [String(localized: "player_version_closed_captions")] : []
            return VideoSubtitle(label: VideoLanguage.label(subtitle.languageCode ?? "deu", details: details), url: url)
        }
    }

    /// Encrypted files only, narrowest first.
    private static func files(_ playback: ArdPlayback?) -> [Kind: [ArdMedia]] {
        var files: [Kind: [ArdMedia]] = [:]
        for stream in playback?.streams?.elements ?? [] {
            for media in stream.media?.elements ?? [] where isPlayable(media) {
                let audio = media.audios?.elements.first
                let kind = Kind(
                    stream: stream.kind ?? "main",
                    audio: audio?.kind ?? "standard",
                    language: audio?.languageCode ?? "deu"
                )
                files[kind, default: []].append(media)
            }
        }
        return files.mapValues { $0.sorted { width($0) < width($1) } }
    }

    private static func version(_ kind: Kind, _ media: [ArdMedia]) -> VideoVersion {
        VideoVersion(
            label: VideoLanguage.label(kind.language, details: details(kind)),
            language: kind.language,
            files: media.filter { $0.mimeType == "video/mp4" }.map { (width($0), $0.url ?? "") },
            normal: 960,
            high: 961...Int.max,
            url_hls: media.last { $0.mimeType == "application/vnd.apple.mpegurl" }?.url
        )
    }

    private static func details(_ kind: Kind) -> [String] {
        var details: [String] = []
        if kind.stream == "sign-language" { details.append(String(localized: "player_version_sign_language")) }
        if kind.audio == "audio-description" { details.append(String(localized: "player_version_audio_description")) }
        if kind.audio == "speech-optimized" { details.append(String(localized: "player_version_clear_speech")) }
        return details
    }

    private static func isPlayable(_ media: ArdMedia) -> Bool {
        media.url?.hasPrefix("https://") == true
            && ["video/mp4", "application/vnd.apple.mpegurl"].contains(media.mimeType)
    }

    private static func width(_ media: ArdMedia) -> Int {
        media.maxHResolutionPx ?? 0
    }
}
