import Foundation

/// Turns a series of the ARD Mediathek into seasons and episodes.
nonisolated enum ArdSeasonMapping {
    private static let variantParameters: Set<String> = [
        "withAudiodescription", "withOriginalversion", "withOriginalWithSubtitle"
    ]

    /// Lists that hold the episodes: one per season in ascending order, without the lists of
    /// variants. Series without seasons only have one list with everything.
    static func seasonWidgets(_ series: ArdPage) -> [ArdWidget] {
        let widgets = (series.widgets?.elements ?? []).filter { !isVariantList($0) }
        let seasons = widgets.filter { $0.compilationType == "itemsOfSeason" }

        if seasons.isEmpty {
            return widgets.filter { $0.compilationType == "itemsOfShow" }
        }
        return seasons.sorted { (seasonNumber($0) ?? 0) < (seasonNumber($1) ?? 0) }
    }

    static func seasonNumber(_ widget: ArdWidget) -> Int? {
        queryItems(widget)?.first { $0.name == "seasonNumber" }?.value.flatMap { Int($0) }
    }

    /// Address of the page after this one, nil for the last page.
    static func nextPage(after pagination: ArdPagination?, of address: URL?) throws -> String? {
        guard let address, let total = pagination?.totalElements, let pageSize = pagination?.pageSize else { return nil }
        let next = (pagination?.pageNumber ?? 0) + 1
        guard next * pageSize < total else { return nil }
        return try ArdRequests.pageURL(next, of: address).absoluteString
    }

    /// Episodes in the order of the list, without variants, trailers and extras.
    static func episodes(_ teasers: [ArdTeaser]) -> [Episode] {
        teasers.filter { $0.coreAssetType == "EPISODE" }.compactMap(episode)
    }

    static func episodeNumber(_ title: String) -> Int? {
        let seasonAndEpisode = #/\(S\d+/E(\d+)\)/#
        let episodeAtStart = #/^Folge (\d+)/#
        let match = title.firstMatch(of: seasonAndEpisode) ?? title.firstMatch(of: episodeAtStart)
        return match.flatMap { Int($0.1) }
    }

    private static func episode(_ teaser: ArdTeaser) -> Episode? {
        guard var item = ArdItemMapping.item(teaser) else { return nil }

        // Parts that only repeat the number, like "Folge 3: " or " (S05/E03)", the app shows it itself
        let numberInTitle = #/^Folge \d+\s*[:·|–-]\s*|\s*\(S\d+/E\d+\)/#
        let ownTitle = item.title.replacing(numberInTitle, with: "")
        if !ownTitle.isEmpty {
            item.title = ownTitle
        }

        let titles = [teaser.longTitle, teaser.mediumTitle, teaser.shortTitle].compactMap { $0 }
        return Episode(
            item: item,
            number: titles.lazy.compactMap(episodeNumber).first,
            publishedAt: Date(iso: teaser.broadcastedOn)
        )
    }

    private static func isVariantList(_ widget: ArdWidget) -> Bool {
        guard let parameters = queryItems(widget) else { return true }
        return parameters.contains { variantParameters.contains($0.name) && $0.value == "true" }
    }

    /// Nil if the list has no usable address.
    private static func queryItems(_ widget: ArdWidget) -> [URLQueryItem]? {
        guard let url = ArdRequests.trustedURL(widget.links?.selfLink?.href) else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    }
}
