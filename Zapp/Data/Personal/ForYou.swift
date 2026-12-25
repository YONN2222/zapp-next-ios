import Foundation

/// The row "Für dich". Pure and without chance: the same data always gives the same order, on Android too.
nonisolated enum ForYou {
    private static let maximumItems = 20
    private static let minimumShows = 5
    private static let maximumSameGenre = 3
    private static let maximumPerRow = 4

    private struct Candidate {
        let item: CatalogItem
        let rowId: String
        let genre: String?
        /// Thousandths, so that rounding errors never decide about the order.
        let score: Int
    }

    /// `rows` are the joined rows that are loaded anyway, in the order of the page.
    static func choose(from rows: [CatalogRow], shows: [UserShow], now: Date) -> [CatalogItem] {
        let shows = shows.filter { $0.kind != .live }
        let interesting = shows.filter { ($0.watchedShare ?? 1) >= 0.1 }
        guard Set(interesting.map(\.showId)).count >= minimumShows else { return [] }

        let points = genrePoints(shows, now: now)
        var remaining = candidates(rows, shows: shows, points: points, now: now)
        var chosen: [Candidate] = []
        while chosen.count < maximumItems {
            let allowed = remaining.indices.filter { isAllowed(remaining[$0], after: chosen) }
            // Every fifth place shows something new
            let isPlaceForOthers = chosen.count % 5 == 4
            let other = allowed.filter { index in
                guard let genre = remaining[index].genre else { return false }
                return (0..<1).contains(points[genre] ?? 0)
            }.first
            // max(by:) would take the last of equal scores
            let best = allowed.min { (-remaining[$0].score, $0) < (-remaining[$1].score, $1) }
            guard let next = isPlaceForOthers ? other ?? best : best else { break }
            chosen.append(remaining.remove(at: next))
        }
        return chosen.map(\.item)
    }

    private static func genrePoints(_ shows: [UserShow], now: Date) -> [String: Double] {
        var points: [String: Double] = [:]
        for show in shows {
            if let group = show.group { points[group, default: 0] += show.points(now: now) }
        }
        return points
    }

    private static func candidates(
        _ rows: [CatalogRow], shows: [UserShow], points: [String: Double], now: Date
    ) -> [Candidate] {
        let liked = shows.filter { $0.watchedShare != nil && $0.points(now: now) > 0 }
        let likedSources = liked.compactMap { CatalogItem.parse(libraryId: $0.showId)?.source }
        var known = ShowKeys(shows)
        var candidates: [Candidate] = []

        for row in rows where !row.isStage {
            for item in row.items where item.kind != .live && known.insert(item) {
                let genre = RowGroups.isGenre(row.id) ? row.id : RowGroups.genre(of: item, in: rows)
                var score = genre.flatMap { points[$0] } ?? 0
                if score < 0 { continue }
                // A broadcaster the user often watches adds up to a quarter
                let share = Double(likedSources.count { $0 == item.source }) / Double(max(1, likedSources.count))
                score += score * 0.25 * share
                candidates.append(Candidate(item: item, rowId: row.id, genre: genre, score: Int((score * 1000 + 0.5).rounded(.down))))
            }
        }
        return candidates
    }

    private static func isAllowed(_ candidate: Candidate, after chosen: [Candidate]) -> Bool {
        let last = chosen.suffix(maximumSameGenre)
        let isTooMuchOfOneGenre = last.count == maximumSameGenre && last.allSatisfy { $0.genre == candidate.genre }
        // No other row may become empty because its shows are here
        return !isTooMuchOfOneGenre && chosen.count { $0.rowId == candidate.rowId } < maximumPerRow
    }
}
