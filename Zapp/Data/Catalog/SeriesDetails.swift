import Foundation

nonisolated struct SeriesDetails: Hashable, Sendable {
    var item: CatalogItem
    /// Lowest season first. Most of them are empty until their first page is loaded.
    var seasons: [Season]

    /// Season a new viewer starts with: the lowest one, but the latest one if the seasons are years.
    var firstSeasonIndex: Int? {
        let latestYear = seasons.indices.last { seasons[$0].isYear }
        return latestYear ?? seasons.indices.first
    }

    /// Extras and other seasons without a number come after it.
    var lastNumberedSeasonIndex: Int? {
        seasons.indices.last { seasons[$0].number != nil }
    }

    /// Nil if the source only has one list of episodes.
    var seasonCount: Int? {
        let count = seasons.count(where: \.isNamedAsSeason)
        return count > 0 ? count : nil
    }
}

nonisolated struct Episode: Hashable, Sendable {
    var item: CatalogItem
    var number: Int?
    var publishedAt: Date?
    /// Can not be played in this country, as far as the list of the broadcaster tells.
    var isBlocked = false

    /// "3. Der Anfang", for places that show the series too. Titles like "Folge 3" already say it.
    var numberedTitle: String {
        let title = item.titleBesideSeries
        guard let number, !title.hasSuffix(" \(number)") else { return title }
        return "\(number). \(title)"
    }
}

nonisolated extension [Episode] {
    /// If all are blocked the first one, whose page then says so.
    var firstPlayable: Episode? { first { !$0.isBlocked } ?? first }

    mutating func markBlocked(in country: String?) {
        for index in indices where self[index].item.countryLimit?.blocks(country) == true { self[index].isBlocked = true }
    }
}

/// Some episodes of a season. `nextPage` is only understood by the source that made it.
nonisolated struct EpisodePage: Hashable, Sendable {
    var episodes: [Episode]
    var nextPage: String?
}
