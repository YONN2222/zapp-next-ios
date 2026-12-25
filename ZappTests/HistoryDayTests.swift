import Foundation
import Testing
@testable import Zapp

struct HistoryDayTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let morning = Date(timeIntervalSince1970: 1_766_570_400)

    private func entry(_ id: String, hours: Double) -> HistoryEntry {
        HistoryEntry(show: TestShow.make(id: id), start: morning + hours * 3600)
    }

    /// "a" and "b" can be two episodes of the same series, both stay.
    @Test func everyVideoIsThereOnceADayWithItsLastTime() {
        let entries = [entry("a", hours: 0), entry("b", hours: 1), entry("a", hours: 2), entry("a", hours: -24)]

        let days = HistoryDay.days(of: entries, calendar: calendar)

        #expect(days.map { $0.entries.map(\.id) } == [[entries[2].id, entries[1].id], [entries[3].id]])
    }

    @Test func removingTakesAllTimesOfThatDayOnly() {
        let entries = [entry("a", hours: 0), entry("b", hours: 1), entry("a", hours: 2), entry("a", hours: -24)]

        #expect(HistoryDay.ids(removing: entries[2], from: entries, calendar: calendar) == [entries[0].id, entries[2].id])
    }
}
