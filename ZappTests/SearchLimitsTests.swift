import Foundation
import Testing
@testable import Zapp

@MainActor
struct SearchLimitsTests {
    private func item(_ id: String, _ source: Broadcaster = .ard, minutes: Int? = nil) -> CatalogItem {
        CatalogItem(id: id, source: source, kind: .video, title: id, durationSeconds: minutes.map { $0 * 60 })
    }

    @Test func filterKeepsEntriesWithoutALengthAndSortingPutsThemLast() {
        let items = [item("series"), item("long", minutes: 90), item("short", minutes: 5), item("zdf", .zdf, minutes: 40), item("middle", minutes: 30)]
        let limits = SearchLimits(sources: ["ard"], minMinutes: 10)

        #expect(items.matching(.all, limits, order: .shortest).map(\.id) == ["middle", "long", "series"])
        #expect(items.matching(.all, limits, order: .longest).map(\.id) == ["long", "middle", "series"])
        #expect(items.matching(.all, SearchLimits(maxMinutes: 30), order: .relevance).map(\.id) == ["series", "short", "middle"])
    }

    @Test func removedPartOfTheStandardFilterComesBackWithTheNextSearch() {
        let model = SearchModel(catalog: CatalogRepository(sources: []))
        let standard = SearchLimits(sources: ["zdf"], minMinutes: 10)
        model.limits.follow(standard)
        model.query = "tatort"
        model.limits.current = model.limits.current.parts[0].without

        // The page appears again, the standard did not change
        model.limits.follow(standard)
        #expect(model.limits.current == SearchLimits(minMinutes: 10))

        model.query = ""
        #expect(model.limits.current == standard)
    }

    @Test func classicOrderBecomesTheFieldOfTheServer() throws {
        func request(_ order: Zapp.SortOrder) throws -> MediathekQueryRequest {
            try #require(MediathekSearchModel.apiRequest(.init(query: "tatort", limits: SearchLimits(), order: order), offset: 0))
        }

        #expect(try request(.relevance).sortBy == nil)
        #expect(try request(.newest).sortBy == "timestamp")
        #expect(try request(.shortest).sortBy == "duration")
        #expect(try request(.shortest).sortOrder == "asc")
        #expect(try request(.longest).sortOrder == "desc")
    }

    @Test func switchedOffChannelsAreNotAskedAndWithoutAnyNothingIs() throws {
        let filter = ChannelFilter(channelsOff: ["zdf"])
        func request(_ sources: Set<String>) -> MediathekQueryRequest? {
            let limits = SearchLimits(sources: sources)
            return MediathekSearchModel.apiRequest(.init(query: "a", limits: limits, order: .newest, channelFilter: filter), offset: 0)
        }

        let channels = try #require(request([])).queries.filter { $0.fields == ["channel"] }.map(\.query)
        #expect(channels.contains("ARD"))
        #expect(!channels.contains("ZDF"))
        #expect(request(["ZDF"]) == nil)
    }
}
