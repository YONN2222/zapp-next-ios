import Foundation
import Testing
@testable import Zapp

@MainActor
struct SearchModelTests {
    private func item(_ kind: CatalogItemKind, minutes: Int? = nil) -> CatalogItem {
        CatalogItem(id: "1", source: .ard, kind: kind, title: "Titel", durationSeconds: minutes.map { $0 * 60 })
    }

    @Test func everyResultIsInExactlyOneFilterBesidesAll() {
        let items = [item(.series), item(.video, minutes: 90), item(.video, minutes: 30), item(.video)]

        let filters = items.map { item in SearchFilter.allCases.filter { $0 != .all && $0.contains(item) } }

        #expect(filters == [[.series], [.films], [.videos], [.videos]])
    }

    @Test func searchShowsResultsAndClearsThemForAnEmptyQuery() async {
        let source = FakeCatalogSource(.ard)
        source.results = [item(.series)]
        let model = SearchModel(catalog: CatalogRepository(sources: [source]))

        model.query = " tatort "
        await model.search()
        #expect(model.results.count == 1)
        #expect(source.queries == ["tatort"])

        model.query = ""
        await model.search()
        #expect(model.results.isEmpty)
        #expect(!model.isLoading)
    }

    @Test func comingBackKeepsTheResultsAndDoesNotAskAgain() async {
        let source = FakeCatalogSource(.ard)
        source.results = [item(.series)]
        let model = SearchModel(catalog: CatalogRepository(sources: [source]))
        model.query = "tatort"
        await model.search()

        source.error = URLError(.notConnectedToInternet)
        await model.search()

        #expect(model.results.count == 1)
        #expect(source.queries.count == 1)
    }

    @Test func anotherChannelFilterAsksAgain() async {
        let source = FakeCatalogSource(.ard)
        source.results = [item(.series)]
        let model = SearchModel(catalog: CatalogRepository(sources: [source]))
        model.query = "tatort"
        await model.search()

        source.results = []
        model.channelFilter.channelsOff = ["br"]
        await model.search()

        #expect(model.results.isEmpty)
        #expect(source.queries.count == 2)
    }

    @Test func overtakenSearchDoesNotReplaceTheNewerResults() async throws {
        let source = FakeCatalogSource(.ard)
        source.results = [item(.series)]
        let model = SearchModel(catalog: CatalogRepository(sources: [source]))
        model.query = "alt"
        // Not cancelled, like a retry button
        let old = Task { await model.search() }
        try await Task.sleep(for: .milliseconds(100))

        model.query = ""
        await model.search()
        await old.value

        #expect(model.results.isEmpty)
        #expect(model.searchedQuery.isEmpty)
    }

    @Test func failedSearchIsNotShownAsEmpty() async {
        let model = SearchModel(catalog: CatalogRepository(sources: [FakeCatalogSource(.ard, error: URLError(.timedOut))]))

        model.query = "tatort"
        await model.search()

        #expect(model.hasFailed)
    }
}
