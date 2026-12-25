import Foundation
import Testing
@testable import Zapp

/// The numbers themselves are checked in `HistoryNumbersTests`.
@MainActor
struct YearPageTests {
    private let zone = TimeZone(identifier: "Europe/Berlin")!

    private func date(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    private func entry(_ id: String, _ start: String, hours: Double) throws -> HistoryEntry {
        var entry = HistoryEntry(show: TestShow.make(id: id), start: try date(start))
        entry.playedSeconds = hours * 3600
        return entry
    }

    @Test func cardIsThereInDecemberAndJanuaryOfTheDevice() throws {
        func year(_ now: String) throws -> Int? { YearInReview.cardYear(now: try date(now), timeZone: zone) }

        #expect(try year("2026-11-30T22:59:00Z") == nil)
        #expect(try year("2026-11-30T23:00:00Z") == 2026)
        #expect(try year("2027-01-31T12:00:00Z") == 2026)
        #expect(try year("2027-02-01T12:00:00Z") == nil)
    }

    @Test func statisticsOfferTheRunningYearOnlyFromDecember() throws {
        let entries = [
            try entry("a", "2025-05-01T12:00:00Z", hours: 4),
            try entry("b", "2026-05-01T12:00:00Z", hours: 4),
            try entry("c", "2024-05-01T12:00:00Z", hours: 1)
        ]
        func years(_ now: String) throws -> [Int] {
            YearInReview.offered(entries: entries, now: try date(now), timeZone: zone).map(\.year)
        }

        #expect(try years("2026-11-01T12:00:00Z") == [2025])
        #expect(try years("2026-12-01T12:00:00Z") == [2026, 2025])
    }

    @Test func sharedPictureHasTheSizeOfAStory() throws {
        let review = try #require(YearInReview(year: 2026, entries: [try entry("a", "2026-05-01T12:00:00Z", hours: 4)], timeZone: zone))
        let picture = try #require(YearSummary.picture(of: review, showsTitles: true, cover: nil)?.cgImage)

        #expect(picture.width == 1080)
        #expect(picture.height == 1920)
    }

    @Test func watchedTimeLeavesOutWhatIsZero() {
        #expect([0, 59 * 60, 7200, 7260].map(\.watchedTime).map { $0.filter(\.isNumber) } == ["0", "59", "2", "21"])
    }

    @Test func pagesWithoutDataAreLeftOut() throws {
        let entries = [try entry("a", "2026-05-01T12:00:00Z", hours: 4)]
        let review = try #require(YearInReview(year: 2026, entries: entries, timeZone: zone))

        // One video without a series or genre, in one month
        #expect(YearPage.pages(of: review) == [.hours, .channel, .evening, .viewer, .summary])
        #expect(YearPage.summaryLines(of: review, showsTitles: false).count == 4)
    }
}
