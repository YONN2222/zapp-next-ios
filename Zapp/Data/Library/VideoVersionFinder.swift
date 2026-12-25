import Foundation
import OSLog

/// Finds the other languages of shows from the classic search, which only knows one version of a video.
nonisolated struct VideoVersionFinder: Sendable {
    nonisolated struct Result: Sendable {
        var versions: [VideoVersion] = []
        var subtitles: [VideoSubtitle] = []
        /// A stream with all languages that should replace the opened version.
        var fullStream: VideoVersion?
    }

    /// Nil if nothing is known. The opened version keeps playing then.
    func find(for show: MediathekShow) async -> Result? {
        guard let website = show.websiteUrl, let host = website.host()?.replacing("www.", with: "") else { return nil }
        do {
            switch host {
            case "ardmediathek.de":
                let item = CatalogItem(id: website.lastPathComponent, source: .ard, kind: .video, title: show.title)
                let found = try await ArdSource().loadVideo(item)
                return Result(versions: found.versions, subtitles: found.subtitles)
            case "arte.tv":
                return try await arte(show, website)
            default:
                return try await mediathek(show)
            }
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "VideoVersionFinder")
            logger.error("No other versions of \(show.id): \(String(describing: error))")
            return nil
        }
    }

    private func arte(_ show: MediathekShow, _ website: URL) async throws -> Result? {
        // For example https://www.arte.tv/de/videos/120086-055-A/stadt-land-kunst/
        guard website.pathComponents.count > 3 else { return nil }
        let config = try await ArteAPI(client: .live).playerConfig(website.pathComponents[3])
        guard let stream = config.data?.attributes?.streams?.elements.first, let address = stream.url else { return nil }

        let opened = stream.versions?.elements.first { version in
            version.code.map { show.url_video.contains("/\($0)/") } ?? false
        }
        let subtitleLanguage = opened?.subtitleLanguage ?? "und"
        return Result(fullStream: VideoVersion(
            label: show.title,
            language: opened?.audioLanguage ?? "de",
            startsWithSubtitles: subtitleLanguage != "und",
            url_hls: address
        ))
    }

    /// Other broadcasters have one show per version, for example "Magic Mike" and "Magic Mike (Englisch)".
    private func mediathek(_ show: MediathekShow) async throws -> Result? {
        guard let channel = MediathekChannel.allCases.first(where: { $0.title == MediathekChannel.title(of: show.channel) }) else { return nil }
        let title = String(show.title.replacing(Self.titleSuffix, with: ""))
        let request = MediathekQueryRequest.search(query: title, channels: [channel], size: 100)
        let shows = try await MediathekAPI.shared.search(request: request).result.results
        return Result(versions: Self.versions(of: show, in: shows))
    }

    private static var titleSuffix: Regex<Substring> { #/(?: –)? \([^()]*\)$/# }

    static func versions(of show: MediathekShow, in shows: [MediathekShow]) -> [VideoVersion] {
        // Some channels use the same website for each version, others at least have the same length
        let related = shows.filter { other in
            MediathekChannel.title(of: other.channel) == MediathekChannel.title(of: show.channel)
                && (other.url_website == show.url_website || (show.duration != nil && other.duration == show.duration))
        }
        let standardTitle = related.map(\.title).filter { show.title.hasPrefix($0) }.min { $0.count < $1.count }
        guard let standardTitle else { return [] }

        var titles = Set<String>()
        return related
            .filter { other in
                other.title.hasPrefix(standardTitle)
                    && other.title.dropFirst(standardTitle.count).replacing(titleSuffix, with: "").isEmpty
                    && titles.insert(other.title).inserted
            }
            .sorted { $0.title.count < $1.title.count }
            .map { other in
                let suffix = other.title.dropFirst(standardTitle.count).trimmingCharacters(in: CharacterSet(charactersIn: " –()"))
                let label = switch suffix {
                case "": String(localized: "player_version_standard")
                case "AD": String(localized: "player_version_audio_description")
                default: suffix
                }
                return VideoVersion(
                    label: label,
                    url_video: other.url_video,
                    url_video_low: other.url_video_low,
                    url_video_hd: other.url_video_hd
                )
            }
    }
}
