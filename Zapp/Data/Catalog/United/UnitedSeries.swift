import Foundation

/// One episode with everybody who offers it, the series that was opened first.
nonisolated struct UnitedEpisode: Hashable, Sendable {
    fileprivate(set) var offers: [Episode]

    /// Texts, picture and number for the list.
    var shown: Episode { offers[0] }
    var number: Int? { offers.lazy.compactMap(\.number).first }
    /// The end at the last broadcaster, nil if one of them names none.
    var availableUntil: Date? {
        let ends = offers.compactMap(\.item.availableUntil)
        return ends.count == offers.count ? ends.max() : nil
    }
    var libraryIds: [String] { offers.map(\.item.libraryId) }
    /// At everybody who offers it.
    var isBlocked: Bool { offers.allSatisfy(\.isBlocked) }

    init(offers: [Episode]) {
        self.offers = offers
    }
}

nonisolated struct UnitedSeason: Hashable, Sendable {
    /// A season of one broadcaster that has more episodes to load.
    nonisolated struct Page: Hashable, Sendable {
        let series: CatalogItem
        let seasonIndex: Int
        let address: String
    }

    let title: String
    let number: Int?
    let isRunning: Bool
    fileprivate(set) var episodes: [UnitedEpisode]
    let nextPages: [Page]
}

/// The same series at several broadcasters, shown as one. `offers` starts with the one that was opened.
nonisolated struct UnitedSeries: Hashable, Sendable {
    let offers: [SeriesDetails]
    let seasons: [UnitedSeason]

    init(offers: [SeriesDetails]) {
        self.offers = offers
        let names = Self.seasonNames(offers)

        var seasons: [(name: String, season: UnitedSeason)] = []
        for (offer, offerNames) in zip(offers, names) {
            for (season, name) in zip(offer.seasons, offerNames) where !seasons.contains(where: { $0.name == name }) {
                let parts = Self.parts(ofSeason: name, offers: offers, names: names)
                let united = UnitedSeason(
                    title: season.title,
                    number: season.number,
                    // One broadcaster that knows the numbers is enough
                    isRunning: parts.allSatisfy { $0.offer.seasons[$0.index].isRunning },
                    episodes: [],
                    nextPages: parts.compactMap { offer, index in
                        offer.seasons[index].nextPage.map { UnitedSeason.Page(series: offer.item, seasonIndex: index, address: $0) }
                    }
                )
                seasons.append((name, united))
            }
        }
        for (name, episode) in Self.unite(offers, names: names) {
            guard let index = seasons.firstIndex(where: { $0.name == name }) else { continue }
            seasons[index].season.episodes.append(episode)
        }
        self.seasons = seasons.enumerated()
            .sorted { ($0.element.season.number ?? .max, $0.offset) < ($1.element.season.number ?? .max, $1.offset) }
            .map { Self.sorted($0.element.season) }
    }

    /// Whether two entries with the same title are the same series, as far as their loaded episodes tell.
    static func isSame(_ first: SeriesDetails, _ second: SeriesDetails) -> Bool {
        guard first.item.isSameShow(as: second.item) else { return false }
        let lists = identities([first, second], names: seasonNames([first, second]))
        return lists[0].contains { episode in lists[1].contains { $0.proves(episode) } }
    }

    func episodes(of source: Broadcaster) -> [Episode] {
        seasons.flatMap(\.episodes).flatMap(\.offers).filter { $0.item.source == source }
    }

    func position(ofLibraryId id: String) -> (season: Int, episode: Int)? {
        for (seasonIndex, season) in seasons.enumerated() {
            if let index = season.episodes.firstIndex(where: { $0.libraryIds.contains(id) }) {
                return (seasonIndex, index)
            }
        }
        return nil
    }

    // MARK: - Uniting

    /// Episodes of all broadcasters with the name of the season they belong to.
    private static func unite(_ offers: [SeriesDetails], names: [[String]]) -> [(season: String, episode: UnitedEpisode)] {
        // Most series have one broadcaster, and comparing thousands of titles takes long
        if offers.count == 1 {
            return zip(offers[0].seasons, names[0]).flatMap { season, name in
                season.episodes.map { (name, UnitedEpisode(offers: [$0])) }
            }
        }
        // The first rule that fits decides, for all episodes before the next rule is tried
        let rules: [(EpisodeIdentity, EpisodeIdentity) -> Bool] = [
            { $0.isNumbered(like: $1) && $0.hasTitle(of: $1) },
            { $0.hasTitle(of: $1) && $0.hasLength(of: $1) },
            { $0.isNumbered(like: $1) && !$0.contradicts($1) }
        ]
        var united: [(identity: EpisodeIdentity, episode: UnitedEpisode)] = []

        let identities = identities(offers, names: names)
        for (offer, ownIdentities) in zip(offers, identities) {
            var remaining = Array(zip(offer.seasons.flatMap(\.episodes), ownIdentities))
            // A broadcaster never has an episode twice, so only those from before can match and each only once
            var free = Array(united.indices)
            for rule in rules {
                remaining.removeAll { episode, identity in
                    guard let position = free.firstIndex(where: { rule(united[$0].identity, identity) }) else { return false }
                    united[free.remove(at: position)].episode.offers.append(episode)
                    return true
                }
            }
            united += remaining.map { ($0.1, UnitedEpisode(offers: [$0.0])) }
        }
        return united.map { ($0.identity.season, $0.episode) }
    }

    private static func identities(_ offers: [SeriesDetails], names: [[String]]) -> [[EpisodeIdentity]] {
        zip(offers, names).map { offer, names in
            zip(offer.seasons, names).flatMap { season, name in
                season.episodes.map { EpisodeIdentity($0, season: name, seriesTitle: offer.item.title) }
            }
        }
    }

    /// The names under which the seasons of all broadcasters are compared.
    private static func seasonNames(_ offers: [SeriesDetails]) -> [[String]] {
        let hasSeveralSeasons = offers.contains { $0.seasons.count > 1 }
        return offers.map { offer in
            offer.seasons.map { season in
                if season.isNamedAsSeason || season.isYear, let number = season.number { return String(number) }
                // A list without a season is the first one, unless it could hold the episodes of several
                return hasSeveralSeasons ? comparedTitle(season.title) : "1"
            }
        }
    }

    private static func parts(
        ofSeason name: String, offers: [SeriesDetails], names: [[String]]
    ) -> [(offer: SeriesDetails, index: Int)] {
        zip(offers, names).flatMap { offer, names in
            offer.seasons.indices.filter { names[$0] == name }.map { (offer, $0) }
        }
    }

    /// Puts what only another broadcaster has in the right place.
    private static func sorted(_ season: UnitedSeason) -> UnitedSeason {
        let isDated = season.episodes.allSatisfy { $0.shown.publishedAt != nil }
        if season.isRunning && !isDated { return season }

        var season = season
        season.episodes = season.episodes.enumerated()
            .sorted { first, second in
                if season.isRunning {
                    let firstDate = first.element.shown.publishedAt ?? .distantPast
                    let secondDate = second.element.shown.publishedAt ?? .distantPast
                    return (secondDate, first.offset) < (firstDate, second.offset)
                }
                return (first.element.number ?? .max, first.offset) < (second.element.number ?? .max, second.offset)
            }
            .map(\.element)
        return season
    }
}
