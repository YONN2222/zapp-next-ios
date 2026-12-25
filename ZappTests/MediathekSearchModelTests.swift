import Foundation
import Testing
@testable import Zapp

@MainActor
final class MediathekSearchModelTests {
    private var requests: [MediathekQueryRequest] = []
    private var error: (any Error)?
    private var total = 70

    private lazy var model = MediathekSearchModel { [unowned self] request in
        requests.append(request)
        if let error { throw error }
        let ids = request.offset..<min(total, request.offset + request.size)
        return MediathekAnswer.MediathekResult(
            results: ids.map { TestShow.make(id: "\($0)", address: "https://silent.test/\($0).mp4") },
            queryInfo: .init(resultCount: ids.count, totalResults: total, filmlisteTimestamp: 0)
        )
    }

    /// One such video made the whole answer unreadable, and the page said that there is no internet.
    @Test func videosWithoutASizeAreRead() throws {
        let json = #"""
        {"channel":"ARTE.DE","topic":"Kino","title":"Weihnachten der Tiere","description":"","timestamp":1798100000,"duration":5400,"size":null,
        "url_website":"","url_video":"https://example.org/a.mp4","url_video_low":"","url_video_hd":"","filmlisteTimestamp":1798114200,"id":"a"}
        """#
        #expect(try JSONDecoder().decode(MediathekShow.self, from: Data(json.utf8)).size == 0)
    }

    @Test func loadsAllPagesAndThenStops() async {
        model.query = " tatort "
        await model.search()
        #expect(model.totalCount == 70)

        while model.nextOffset != nil { await model.loadMore() }

        #expect(model.shows.map(\.id) == (0..<70).map(String.init))
        #expect(requests.map(\.offset) == [0, 30, 60])
    }

    @Test func withoutATextItIsTheListOfEverythingNewestFirst() async {
        await model.search()

        #expect(model.shows.count == 30)
        #expect(requests.last?.queries.allSatisfy { $0.fields == ["channel"] } == true)
        #expect(requests.last?.sortBy == "timestamp" && requests.last?.sortOrder == "desc")
    }

    @Test func filterIsPartOfTheRequestAndStartsANewSearch() async {
        model.query = "tatort"
        await model.search()
        model.limits.current = SearchLimits(sources: ["ZDF"], minMinutes: 10, maxMinutes: 60)
        await model.search()

        #expect(requests.last?.duration_min == 600)
        #expect(requests.last?.duration_max == 3600)
        #expect(requests.last?.queries.contains { $0.fields == ["channel"] && $0.query == "ZDF" } == true)
        #expect(model.shows.count == 30)
    }

    @Test func failedPageCanBeRepeatedAndKeepsTheShows() async {
        model.query = "tatort"
        await model.search()
        error = URLError(.timedOut)
        await model.loadMore()
        #expect(model.hasMoreFailed)
        #expect(model.shows.count == 30)

        error = nil
        await model.loadMore()
        #expect(model.shows.count == 60)
    }

    @Test func comingBackDoesNotAskAgain() async {
        model.query = "tatort"
        await model.search()
        await model.search()

        #expect(requests.count == 1)
    }
}
