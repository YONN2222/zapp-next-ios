import Foundation

/// "Dein Zapp-Jahr". A value that is nil or empty has too little data, its page is left out.
nonisolated struct YearInReview: Identifiable, Equatable, Sendable {
    nonisolated struct Month: Equatable, Sendable {
        /// 1 to 12
        let number: Int
        let seconds: Int
    }

    nonisolated struct Evening: Equatable, Sendable {
        let start: Date
        var seconds: Int
    }

    private static let minimumSeconds = 3 * 3600
    private static let minimumOfOnePage = 3600
    private static let minimumShows = 3
    private static let maximumShows = 5
    /// A longer break ends the evening.
    private static let longestBreak: TimeInterval = 30 * 60

    let year: Int
    let seconds: Int
    let topSeries: WatchTotal?
    let topShows: [WatchTotal]
    let topChannel: WatchTotal?
    /// The title is a key of "row-groups.json".
    let topGenre: WatchTotal?
    let topMonth: Month?
    let longestEvening: Evening?
    let viewer: ViewerType

    var id: Int { year }

    /// The year of the card on home: the running one in December, the last one in January, else nil.
    static func cardYear(now: Date = Date(), timeZone: TimeZone = .current) -> Int? {
        let date = Calendar.forHistory(timeZone).dateComponents([.year, .month], from: now)
        guard let year = date.year, let month = date.month else { return nil }
        if month == 12 { return year }
        return month == 1 ? year - 1 : nil
    }

    /// The years that Statistik offers, newest first. The running one only from December on.
    static func offered(entries: [HistoryEntry], now: Date = Date(), timeZone: TimeZone = .current) -> [YearInReview] {
        let calendar = Calendar.forHistory(timeZone)
        let newest = cardYear(now: now, timeZone: timeZone) ?? calendar.component(.year, from: now) - 1
        return Set(entries.map { calendar.component(.year, from: $0.start) })
            .filter { $0 <= newest }
            .sorted(by: >)
            .compactMap { YearInReview(year: $0, entries: entries, timeZone: timeZone) }
    }

    /// Nil if less than three hours were watched. An entry belongs to the year in which it started.
    init?(year: Int, entries: [HistoryEntry], timeZone: TimeZone = .current) {
        let calendar = Calendar.forHistory(timeZone)
        let entries = entries.filter { calendar.component(.year, from: $0.start) == year }
        guard entries.playedSeconds >= Self.minimumSeconds else { return nil }

        self.year = year
        seconds = entries.playedSeconds
        topSeries = entries.series.first
        let shows = entries.shows
        topShows = shows.count >= Self.minimumShows ? Array(shows.prefix(Self.maximumShows)) : []
        topChannel = entries.channels.first
        topGenre = entries.genres.first.flatMap { $0.seconds >= Self.minimumOfOnePage ? $0 : nil }
        topMonth = Self.topMonth(entries, calendar)
        longestEvening = Self.longestEvening(entries)
        viewer = ViewerType(entries: entries, calendar: calendar)
    }

    /// Nil if everything was watched in one month. Of equal ones the first.
    private static func topMonth(_ entries: [HistoryEntry], _ calendar: Calendar) -> Month? {
        let months = Dictionary(grouping: entries) { calendar.component(.month, from: $0.start) }
            .map { Month(number: $0.key, seconds: $0.value.playedSeconds) }
        guard months.count > 1 else { return nil }
        return months.min { ($1.seconds, $0.number) < ($0.seconds, $1.number) }
    }

    private static func longestEvening(_ entries: [HistoryEntry]) -> Evening? {
        var evenings: [Evening] = []
        var end = Date.distantPast
        for entry in entries.sorted(by: { $0.start < $1.start }) {
            if entry.start.timeIntervalSince(end) > longestBreak {
                evenings.append(Evening(start: entry.start, seconds: 0))
            }
            evenings[evenings.count - 1].seconds += Int(entry.playedSeconds)
            end = max(end, entry.end)
        }
        let longest = evenings.min { ($1.seconds, $0.start) < ($0.seconds, $1.start) }
        return longest.flatMap { $0.seconds >= minimumOfOnePage ? $0 : nil }
    }
}
