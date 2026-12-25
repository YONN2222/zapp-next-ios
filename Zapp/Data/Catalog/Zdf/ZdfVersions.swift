import Foundation

/// The languages and subtitles of a ZDF video. Every version has its own files.
nonisolated enum ZdfVersions {
    private nonisolated struct Stream {
        let audioClass: String
        let language: String
        let isAdaptive: Bool
        let height: Int
        let url: String
    }

    static func versions(_ ptmd: ZdfPtmd) -> [VideoVersion] {
        let streams = streams(ptmd)
        var labels = Set<String>()
        return streams.compactMap { stream in
            let detail: [String] = switch stream.audioClass {
            case "ad": [String(localized: "player_version_audio_description")]
            case "ks": [String(localized: "player_version_clear_speech")]
            default: []
            }
            let label = VideoLanguage.label(stream.language, details: detail)
            guard labels.insert(label).inserted else { return nil }
            return version(label, streams.filter { $0.audioClass == stream.audioClass && $0.language == stream.language })
        }
    }

    /// The version with the normal sound. German wins if there are several languages.
    static func standard(_ ptmd: ZdfPtmd, details: [String] = []) -> VideoVersion? {
        let main = streams(ptmd).filter { $0.audioClass == "main" }
        guard let language = (main.first { $0.language == "deu" } ?? main.first)?.language else { return nil }
        return version(VideoLanguage.label(language, details: details), main.filter { $0.language == language })
    }

    /// The video with an interpreter is a separate one.
    static func signLanguage(_ ptmd: ZdfPtmd) -> [VideoVersion] {
        [standard(ptmd, details: [String(localized: "player_version_sign_language")])].compactMap { $0 }
    }

    static func subtitles(_ ptmd: ZdfPtmd) -> [VideoSubtitle] {
        (ptmd.captions?.elements ?? []).compactMap { caption in
            guard caption.format == "webvtt", let address = caption.uri, address.hasPrefix("https://"),
                  let url = URL(string: address) else { return nil }
            let details = caption.class == "hoh" ? [String(localized: "player_version_closed_captions")] : []
            return VideoSubtitle(label: VideoLanguage.label(caption.language ?? "deu", details: details), url: url)
        }
    }

    private static func version(_ label: String, _ streams: [Stream]) -> VideoVersion {
        VideoVersion(
            label: label,
            language: streams.first?.language,
            files: streams.filter { !$0.isAdaptive }.sorted { $0.height < $1.height }.map { ($0.height, $0.url) },
            normal: 540,
            high: 720...1080,
            url_hls: streams.first(where: \.isAdaptive)?.url
        )
    }

    /// The adaptive streams and the video files.
    private static func streams(_ ptmd: ZdfPtmd) -> [Stream] {
        var streams: [Stream] = []

        for format in (ptmd.priorityList?.elements ?? []).flatMap({ $0.formitaeten?.elements ?? [] }) {
            let facets = format.facets ?? []
            let isAdaptive = format.mimeType == "application/x-mpegURL"
            let isFile = format.mimeType == "video/mp4" && facets.contains("progressive")
                && !facets.contains("restriction_useragent")
            guard isAdaptive || isFile else { continue }

            for quality in format.qualities?.elements ?? [] where !isAdaptive || quality.quality == "auto" {
                for track in quality.audio?.tracks?.elements ?? [] {
                    guard let url = track.uri, url.hasPrefix("https://") else { continue }
                    streams.append(Stream(
                        audioClass: track.audioClass ?? "main",
                        language: track.language ?? "deu",
                        isAdaptive: isAdaptive,
                        height: quality.highestVerticalResolution ?? height(ofQuality: quality.quality),
                        url: url
                    ))
                }
            }
        }
        return streams
    }

    /// For answers without a resolution, like those of KiKA.
    private static func height(ofQuality quality: String?) -> Int {
        switch quality {
        case "low": 270
        case "med", "medium": 360
        case "high", "veryhigh": 540
        case "hd": 720
        case "fhd": 1080
        case "uhd": 2160
        default: 0
        }
    }
}
