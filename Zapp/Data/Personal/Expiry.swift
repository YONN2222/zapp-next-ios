import Foundation

/// Videos that the broadcaster removes soon.
nonisolated enum Expiry {
    private static let shownDays = 7

    /// 0 on the last day. Nil if there is more time, no known end or it is already over.
    static func daysLeft(until end: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let end, end > now else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: end)).day
        return days.flatMap { $0 <= shownDays ? $0 : nil }
    }

    /// "Noch 3 Tage"
    static func text(until end: Date?, now: Date = Date()) -> String? {
        daysLeft(until: end, now: now).map { $0 == 0 ? String(localized: "last_day") : String(localized: "\($0) days_left") }
    }

    /// For the row on home: started and saved videos, the most urgent first. Finished ones are not missed.
    @MainActor
    static func expiringSoon(saved: [CatalogItem], started: [PersistedMediathekShow], now: Date = Date()) -> [CatalogItem] {
        var ids = Set(started.filter(\.isFinished).map(\.apiId))
        return (started.compactMap(\.show.catalogItem) + saved)
            .filter { daysLeft(until: $0.availableUntil, now: now) != nil && ids.insert($0.libraryId).inserted }
            .sorted { ($0.availableUntil ?? .distantFuture) < ($1.availableUntil ?? .distantFuture) }
    }
}
