import Foundation

/// The numbers of the page "Statistik".
nonisolated struct WatchStatistics: Equatable, Sendable {
    private static let listLength = 5

    let secondsThisWeek: Int
    let secondsThisMonth: Int
    let secondsThisYear: Int
    /// Every video only counts once.
    let finishedCount: Int
    let topSeries: [WatchTotal]
    let topChannels: [WatchTotal]

    init(entries: [HistoryEntry], now: Date = Date(), timeZone: TimeZone = .current) {
        let calendar = Calendar.forHistory(timeZone)
        func seconds(in unit: Calendar.Component) -> Int {
            entries.filter { calendar.isDate($0.start, equalTo: now, toGranularity: unit) }.playedSeconds
        }
        secondsThisWeek = seconds(in: .weekOfYear)
        secondsThisMonth = seconds(in: .month)
        secondsThisYear = seconds(in: .year)
        finishedCount = Set(entries.filter(\.isFinished).map(\.showId)).count
        topSeries = Array(entries.series.prefix(Self.listLength))
        topChannels = Array(entries.channels.prefix(Self.listLength))
    }
}

nonisolated extension Calendar {
    /// Weeks start on Monday, whatever the region of the device says.
    static func forHistory(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        return calendar
    }
}
