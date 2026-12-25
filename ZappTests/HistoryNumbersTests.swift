import Foundation
import Testing
@testable import Zapp

/// The examples are the same as on Android.
@MainActor
struct HistoryNumbersTests {
    private struct Examples: Decodable {
        let cases: [Case]
        let viewers: [Viewer]
    }

    private struct Case: Decodable {
        let name: String
        let timeZone: String
        let now: Date
        let year: Int
        let entries: [HistoryEntry]
        let statistics: Statistics
        let review: Review?
    }

    private struct Viewer: Decodable {
        let viewer: String
        let timeZone: String
        let entries: [HistoryEntry]
    }

    private struct Total: Decodable, Equatable {
        let title: String
        let seconds: Int

        init(_ total: WatchTotal) {
            title = total.title
            seconds = total.seconds
        }
    }

    private struct Statistics: Decodable {
        let secondsThisWeek, secondsThisMonth, secondsThisYear, finishedCount: Int
        let topSeries, topChannels: [Total]
    }

    private struct Review: Decodable {
        struct Month: Decodable { let number, seconds: Int }
        struct Evening: Decodable { let start: Date; let seconds: Int }

        let seconds: Int
        let topSeries: Total?
        let topShows: [Total]?
        let topChannel, topGenre: Total?
        let topMonth: Month?
        let longestEvening: Evening?
        let viewer: String
    }

    private let examples: Examples

    init() throws {
        examples = try JSONDecoder.withDates.decode(Examples.self, from: Fixture.data("history"))
    }

    @Test func statisticsAreTheSameAsOnAndroid() throws {
        for example in examples.cases {
            let zone = try #require(TimeZone(identifier: example.timeZone))
            let result = WatchStatistics(entries: example.entries, now: example.now, timeZone: zone)
            let expected = example.statistics

            #expect(result.secondsThisWeek == expected.secondsThisWeek, "\(example.name)")
            #expect(result.secondsThisMonth == expected.secondsThisMonth, "\(example.name)")
            #expect(result.secondsThisYear == expected.secondsThisYear, "\(example.name)")
            #expect(result.finishedCount == expected.finishedCount, "\(example.name)")
            #expect(result.topSeries.map(Total.init) == expected.topSeries, "\(example.name)")
            #expect(result.topChannels.map(Total.init) == expected.topChannels, "\(example.name)")
        }
    }

    @Test func reviewsAreTheSameAsOnAndroid() throws {
        for example in examples.cases {
            let zone = try #require(TimeZone(identifier: example.timeZone))
            // The order of the entries must not matter
            let result = YearInReview(year: example.year, entries: example.entries.reversed(), timeZone: zone)
            guard let expected = example.review else {
                #expect(result == nil, "\(example.name)")
                continue
            }
            let review = try #require(result, "\(example.name)")

            #expect(review.seconds == expected.seconds, "\(example.name)")
            #expect(review.topSeries.map(Total.init) == expected.topSeries, "\(example.name)")
            #expect(review.topShows.map(Total.init) == expected.topShows ?? [], "\(example.name)")
            #expect(review.topChannel.map(Total.init) == expected.topChannel, "\(example.name)")
            #expect(review.topGenre.map(Total.init) == expected.topGenre, "\(example.name)")
            #expect(review.topMonth?.number == expected.topMonth?.number, "\(example.name)")
            #expect(review.topMonth?.seconds == expected.topMonth?.seconds, "\(example.name)")
            #expect(review.longestEvening?.start == expected.longestEvening?.start, "\(example.name)")
            #expect(review.longestEvening?.seconds == expected.longestEvening?.seconds, "\(example.name)")
            #expect(review.viewer.rawValue == expected.viewer, "\(example.name)")
        }
    }

    @Test func viewersAreTheSameAsOnAndroid() throws {
        #expect(examples.viewers.map(\.viewer) == ViewerType.allCases.map(\.rawValue))
        for example in examples.viewers {
            let zone = try #require(TimeZone(identifier: example.timeZone))
            let review = YearInReview(year: 2026, entries: example.entries, timeZone: zone)
            #expect(review?.viewer.rawValue == example.viewer)
        }
    }

    @Test func coverComesFromAnyEpisodeThatHasOne() throws {
        let year = try #require(examples.cases.first)
        #expect(year.entries.series.first?.imageUrl == "https://example.org/tatort.jpg")
    }
}
