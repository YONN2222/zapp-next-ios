import Foundation

/// Something the user watched or saved, the only input for personal rows. Never leaves the device.
nonisolated struct UserShow: Sendable {
    /// Library id of the series, or of the video if it belongs to none.
    let showId: String
    let title: String
    let kind: CatalogItemKind
    /// Key of a genre group in `RowGroups`.
    let group: String?
    let date: Date
    /// Watched part from 0 to 1, nil for a saved show.
    let watchedShare: Double?

    var isFinished: Bool { (watchedShare ?? 0) >= 0.95 }

    /// What this says about the taste, halved every 30 days.
    func points(now: Date) -> Double {
        let age = max(0, now.timeIntervalSince(date))
        let points: Double = if let watchedShare {
            if isFinished { 3 } else if watchedShare > 0.5 { 1 } else if watchedShare < 0.1 && age >= 5 * 60 { -1 } else { 0 }
        } else {
            2
        }
        return points * pow(0.5, age / (30 * 86_400))
    }
}

nonisolated extension RowGroups {
    /// These say nothing about what a show is about.
    private static let groupsWithoutGenre: Set<String> = [
        "top_series", "top_films", "top_docs", "christmas", "new", "popular", "classics", "awarded", "region", "last_chance"
    ]

    static func isGenre(_ key: String) -> Bool {
        shared.groups.contains { $0.key == key } && !groupsWithoutGenre.contains(key)
    }

    /// Genre group of a show: the first genre row it is in. `rows` are joined, so their ids are the keys of the groups.
    static func genre(of item: CatalogItem, in rows: [CatalogRow]) -> String? {
        rows.first { row in isGenre(row.id) && row.items.contains { $0.isSameShow(as: item) } }?.id
    }
}

/// Finds a show again, also the same series at another broadcaster.
nonisolated struct ShowKeys: Sendable {
    private var ids: Set<String> = []
    private var series: Set<String> = []

    init(_ shows: [UserShow] = []) {
        for show in shows {
            ids.insert(show.showId)
            if show.kind == .series { series.insert(comparedTitle(show.title)) }
        }
    }

    func contains(_ item: CatalogItem) -> Bool {
        ids.contains(item.libraryId) || item.kind == .series && series.contains(item.comparedTitle)
    }

    func adding(_ items: [CatalogItem]) -> ShowKeys {
        var keys = self
        for item in items { _ = keys.insert(item) }
        return keys
    }

    /// Returns false if the show is already known.
    mutating func insert(_ item: CatalogItem) -> Bool {
        if contains(item) { return false }
        ids.insert(item.libraryId)
        if item.kind == .series { series.insert(item.comparedTitle) }
        return true
    }
}
