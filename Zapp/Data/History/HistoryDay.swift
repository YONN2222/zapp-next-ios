import Foundation

/// What the page of the history shows of one day: every episode or film once, the last time first.
/// The statistics go on counting every time.
struct HistoryDay: Identifiable {
    let id: Date
    let entries: [HistoryEntry]

    static func days(of entries: [HistoryEntry], calendar: Calendar = .current) -> [HistoryDay] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: $0.start) }
            .map { day, entries in
                var known = Set<String>()
                let latest = entries.sorted { $0.start > $1.start }.filter { known.insert($0.showId).inserted }
                return HistoryDay(id: day, entries: latest)
            }
            .sorted { $0.id > $1.id }
    }

    /// Also those that are not shown, otherwise the one before would appear instead of the removed one.
    static func ids(removing entry: HistoryEntry, from entries: [HistoryEntry], calendar: Calendar = .current) -> Set<UUID> {
        Set(entries.filter { $0.showId == entry.showId && calendar.isDate($0.start, inSameDayAs: entry.start) }.map(\.id))
    }
}
