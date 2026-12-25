import Foundation

/// Turns the teasers of phoenix into rows, items and series.
nonisolated enum PhoenixCatalogMapping {
    private static let variantMarks = ["Gebärdensprache", "Audiodeskription", "Originalfassung", "Trailer"]

    /// Returns nil for links to shows and for articles without a video.
    static func videoItem(_ teaser: PhoenixTeaser) -> CatalogItem? {
        guard teaser.inhalt_video == true, let id = teaser.link.firstMatch(of: #/-a-(\d+)\.html/#)?.1 else {
            return nil
        }
        // The title is usually the name of the show, the subtitle that of the video
        let subtitle = filled(teaser.subtitel)
        let title = subtitle ?? teaser.titel
        if isVariant(title) || isVariant(teaser.titel) {
            return nil
        }
        return CatalogItem(
            id: String(id),
            source: .phoenix,
            kind: .video,
            title: title,
            subtitle: subtitle == nil ? nil : teaser.titel,
            description: filled(teaser.vorspann),
            channel: "PHOENIX",
            landscapeImageUrl: imageUrl(teaser.bild_ml)
        )
    }

    static func showId(_ teaser: PhoenixTeaser) -> String? {
        teaser.link.firstMatch(of: #/-s-(\d+)\.html/#).map { String($0.1) }
    }

    static func showItem(_ teaser: PhoenixTeaser) -> CatalogItem? {
        guard let id = showId(teaser), !isVariant(teaser.titel) else { return nil }

        return CatalogItem(
            id: id,
            source: .phoenix,
            kind: .series,
            title: teaser.titel.trimmingCharacters(in: .whitespaces),
            channel: "PHOENIX",
            landscapeImageUrl: imageUrl(teaser.bild_ml)
        )
    }

    /// The lists of phoenix have no season or episode numbers.
    static func episodePage(from page: PhoenixPage) -> EpisodePage {
        let episodes = page.teasers.compactMap { teaser in
            videoItem(teaser).map { Episode(item: $0, publishedAt: date(teaser.online)) }
        }
        return EpisodePage(episodes: episodes, nextPage: filled(page.content?.next_url))
    }

    /// Written like "2025-08-21 11:15:00", in German time.
    private static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let style = Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: "Europe/Berlin") ?? .gmt)
            .year().month().day()
            .dateTimeSeparator(.space)
            .time(includingFractionalSeconds: false)
        return try? Date(text, strategy: style)
    }

    static func filled(_ text: String?) -> String? {
        text?.isEmpty == false ? text : nil
    }

    private static func isVariant(_ title: String) -> Bool {
        isVariantTitle(title) || variantMarks.contains { title.localizedCaseInsensitiveContains($0) }
    }

    /// Image addresses are paths on the website.
    private static func imageUrl(_ path: String?) -> URL? {
        guard let path = filled(path),
              let url = URL(string: path, relativeTo: URL(string: PhoenixAPI.baseUrl))?.absoluteURL,
              url.scheme == "https" else {
            return nil
        }
        return url
    }
}
