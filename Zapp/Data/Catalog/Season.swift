import Foundation

/// Episodes in the order they are shown. They are loaded page by page, because some shows have thousands.
nonisolated struct Season: Hashable, Sendable {
    let title: String
    private(set) var episodes: [Episode] = []
    /// Nil if everything is loaded.
    private(set) var nextPage: String?
    /// Daily shows and other open lists start with the newest episode, everything else with the first one.
    private(set) var isRunning = false
    /// Library id of the series, passed on to its episodes.
    private(set) var seriesId: String?
    private var seriesTitle: String?

    /// A season whose first page is not loaded yet.
    init(title: String, firstPage: String) {
        self.title = title
        nextPage = firstPage
    }

    init(title: String, page: EpisodePage) {
        self.title = title
        append(page)
    }

    /// "Staffel 2" wins over other numbers, as in "1922 - Staffel 1".
    var number: Int? {
        let match = title.firstMatch(of: #/Staffel (\d+)/#) ?? title.firstMatch(of: #/(\d+)/#)
        return match.flatMap { Int($0.1) }
    }

    /// "2025" and "Staffel 2025", but not a name with a year like "Berlin 1945".
    var isYear: Bool {
        let match = title.wholeMatch(of: #/(?:Staffel )?(\d{4})/#)
        return match.flatMap { Int($0.1) }.map { $0 > 1900 } ?? false
    }

    /// Many shows are one list that only has the name of the show.
    var isNamedAsSeason: Bool {
        !isYear && title.contains(#/Staffel \d+/#)
    }

    mutating func setSeries(_ series: CatalogItem) {
        seriesId = series.libraryId
        seriesTitle = series.title.isEmpty ? nil : series.title
        labelEpisodes()
    }

    mutating func markBlocked(in country: String?) {
        episodes.markBlocked(in: country)
    }

    mutating func append(_ page: EpisodePage) {
        if episodes.isEmpty {
            let numbers = page.episodes.compactMap(\.number)
            // Long numbered lists also arrive newest first, their first episode would be on the last page
            let continuesBackwards = page.nextPage != nil && (numbers.first ?? 0) > (numbers.last ?? 0)
            isRunning = isYear || numbers.isEmpty || continuesBackwards
        }

        var knownIds = Set(episodes.map(\.item.id))
        episodes += page.episodes.filter { knownIds.insert($0.item.id).inserted }
        nextPage = page.nextPage
        sort()
        labelEpisodes()
    }

    private mutating func labelEpisodes() {
        for index in episodes.indices {
            episodes[index].item.seriesId = seriesId
            // Most sources name it themselves
            episodes[index].item.subtitle = episodes[index].item.subtitle ?? seriesTitle
            episodes[index].item.seasonTitle = title
            episodes[index].item.episodeNumber = episodes[index].number
        }
    }

    private mutating func sort() {
        let isDated = episodes.allSatisfy { $0.publishedAt != nil }
        // The sources deliver newest first, without dates their order stays
        if isRunning && !isDated { return }

        episodes = episodes.enumerated()
            .sorted { first, second in
                if isRunning {
                    let firstDate = first.element.publishedAt ?? .distantPast
                    let secondDate = second.element.publishedAt ?? .distantPast
                    return (secondDate, first.offset) < (firstDate, second.offset)
                }
                return (first.element.number ?? .max, first.offset) < (second.element.number ?? .max, second.offset)
            }
            .map(\.element)
    }
}
