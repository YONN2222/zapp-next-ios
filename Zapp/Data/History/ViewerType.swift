import Foundation

/// What kind of viewer somebody was in a year. The first rule that fits decides, in the order of the cases.
nonisolated enum ViewerType: String, CaseIterable, Sendable {
    case nightOwl = "night_owl"
    case crime
    case docs
    case comedy
    case films
    case marathon
    case explorer

    private static let crimeGenres: Set<String> = ["crime", "true_crime"]
    private static let docGenres: Set<String> = ["history", "science", "nature", "travel", "society", "culture", "people"]
    private static let filmLength: Double = 60 * 60

    init(entries: [HistoryEntry], calendar: Calendar) {
        let total = entries.playedSeconds
        /// Whether these entries are at least this part of the year.
        func isPart(_ percent: Int, _ matches: (HistoryEntry) -> Bool) -> Bool {
            entries.filter(matches).playedSeconds * 100 >= total * percent
        }

        if isPart(33, { calendar.isNight($0.start) }) {
            self = .nightOwl
        } else if isPart(40, { Self.crimeGenres.contains($0.genre ?? "") }) {
            self = .crime
        } else if isPart(40, { Self.docGenres.contains($0.genre ?? "") }) {
            self = .docs
        } else if isPart(40, { $0.genre == "comedy" }) {
            self = .comedy
        } else if isPart(50, { $0.seriesKey == nil && $0.length >= Self.filmLength }) {
            self = .films
        } else if (entries.series.first?.seconds ?? 0) * 100 >= total * 40 {
            self = .marathon
        } else {
            self = .explorer
        }
    }
}

private nonisolated extension Calendar {
    /// From 22 to 5 o'clock.
    func isNight(_ date: Date) -> Bool {
        let hour = component(.hour, from: date)
        return hour >= 22 || hour < 5
    }
}
