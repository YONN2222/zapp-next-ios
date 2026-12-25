import Foundation
import Testing
@testable import Zapp

@MainActor
struct ExpiryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    @Test(arguments: [
        ("2026-12-24T22:59:00Z", 0), ("2026-12-25T04:30:00Z", 1), ("2026-12-27T22:59:00Z", 3),
        ("2026-12-31T22:59:00Z", 7), ("2027-01-01T04:00:00Z", nil), ("2026-12-24T11:00:00Z", nil)
    ])
    func countsDaysOfTheCalendar(end: String, days: Int?) {
        #expect(Expiry.daysLeft(until: date(end), now: date("2026-12-24T12:00:00Z"), calendar: calendar) == days)
    }

    @Test func unknownEndHasNoText() {
        #expect(Expiry.text(until: nil) == nil)
    }

    @Test func rowHasSavedAndStartedVideosOnceAndTheMostUrgentFirst() {
        let now = date("2026-12-24T12:00:00Z")
        func item(_ id: String, days: Double?) -> CatalogItem {
            CatalogItem(id: id, source: .ard, kind: .video, title: id, availableUntil: days.map { now.addingTimeInterval($0 * 86_400) })
        }
        func started(_ id: String, days: Double, share: Double) -> PersistedMediathekShow {
            var show = TestShow.make(id: "ard:" + id)
            show.availableUntil = now.addingTimeInterval(days * 86_400)
            var persisted = PersistedMediathekShow(id: 1, apiId: show.id, show: show, createdAt: now, updatedAt: now)
            persisted.playbackPosition = share * 100
            persisted.videoDuration = 100
            return persisted
        }

        let row = Expiry.expiringSoon(
            saved: [item("later", days: 30), item("saved", days: 2), item("started", days: 4), item("seen", days: 1), item("open", days: nil)],
            started: [started("started", days: 4, share: 0.3), started("seen", days: 1, share: 1), started("urgent", days: 1, share: 0.2)],
            now: now
        )

        #expect(row.map(\.id) == ["urgent", "saved", "started"])
    }
}
