import Foundation
import os
import Testing
@testable import Zapp

struct ArdSourceTests {
    private let requested = OSAllocatedUnfairLock(initialState: [URL]())

    /// `answer` returns nil to let a request fail.
    private func makeSource(_ answer: @escaping @Sendable (URL) throws -> Data?) -> ArdSource {
        let log = requested
        return ArdSource(client: HTTPClient { request in
            let url = try #require(request.url)
            log.withLock { $0.append(url) }
            guard let data = try answer(url) else { throw URLError(.badServerResponse) }
            return data
        })
    }

    private func requests(containing part: String) -> [URL] {
        requested.withLock { $0 }.filter { $0.absoluteString.contains(part) }
    }

    private func parameter(_ name: String, of url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    private func item(_ kind: CatalogItemKind) -> CatalogItem {
        CatalogItem(
            id: "abc", source: .ard, kind: kind, title: "Serie",
            detailsUrl: URL(string: "https://api.ardmediathek.de/grouping/abc?embedded=true")
        )
    }

    @Test func aFailingRowDoesNotFailThePage() async throws {
        let source = makeSource { url in
            if url.absoluteString.contains("/pages/") {
                return try Fixture.data("ard-page-not-embedded")
            }
            return try url.absoluteString.contains("3945748791191973508") ? Fixture.data("ard-widget-page") : nil
        }

        let rows = try await source.loadPage(.documentaries)

        #expect(rows.map { $0.title } == ["Spannende Dokus und Reportagen"])
        #expect(rows.first?.items.count == 3)
        let page = try #require(requests(containing: "/pages/ard/editorial/dokus").first)
        #expect(parameter("embedded", of: page) == "false")
        let row = try #require(requests(containing: "3945748791191973508").first)
        #expect(parameter("embedded", of: row) == "true")
        #expect(parameter("pageSize", of: row) == "24")
        #expect(parameter("pageNumber", of: row) == "0")
    }

    @Test func thePageFailsWhenAllRowsFail() async {
        let source = makeSource { url in
            try url.absoluteString.contains("/pages/") ? Fixture.data("ard-page-not-embedded") : nil
        }

        await #expect(throws: URLError.self) {
            try await source.loadPage(.documentaries)
        }
    }

    @Test func onlyAFewRowsWithoutAGroupAreLoadedAndKeepTheirOrder() async throws {
        let widgets = (1...10).map { number in
            """
            {"id": "\(number)", "type": "gridlist", "title": "Reihe \(number)",
             "links": {"self": {"href": "https://api.ardmediathek.de/row/\(number)"}}}
            """
        }
        let page = Data("{\"widgets\": [\(widgets.joined(separator: ","))]}".utf8)
        let row = Data("{\"teasers\": [\(ArdTestData.teaser())]}".utf8)
        let source = makeSource { url in url.path().contains("/row/") ? row : page }

        let rows = try await source.loadPage(.home)

        #expect(rows.map { $0.id } == (1...4).map { String($0) })
        #expect(requests(containing: "/row/").count == 4)
    }

    @Test func aSeasonIsLoadedPageByPage() async throws {
        let series = Data("""
        {"widgets": [{"compilationType": "itemsOfSeason", "title": "Staffel 1",
          "pagination": {"pageNumber": 0, "pageSize": 1, "totalElements": 2},
          "teasers": [\(ArdTestData.teaser(id: "1", title: "Folge 1"))],
          "links": {"self": {"href": "https://api.ardmediathek.de/list?pageNumber=0&pageSize=1&seasonNumber=1"}}}]}
        """.utf8)
        let second = Data("""
        {"pagination": {"pageNumber": 1, "pageSize": 1, "totalElements": 2},
         "teasers": [\(ArdTestData.teaser(id: "2", title: "Folge 2"))]}
        """.utf8)
        let source = makeSource { url in url.path() == "/list" ? second : series }

        let details = try await source.loadSeries(item(.series))
        #expect(requests(containing: "/list").isEmpty)
        #expect(parameter("seasoned", of: try #require(requests(containing: "/grouping/").first)) == "true")
        #expect(details.seasons.first?.episodes.map { $0.number } == [1])

        let page = try await source.loadEpisodes(of: item(.series), page: try #require(details.seasons.first?.nextPage))
        #expect(page.episodes.map { $0.number } == [2])
        #expect(page.nextPage == nil)
        let request = try #require(requests(containing: "/list").first)
        #expect(parameter("pageNumber", of: request) == "1")
        #expect(parameter("seasonNumber", of: request) == "1")
    }

    @Test func seriesWithoutSeasonsUsesTheListOfAllEpisodes() async throws {
        // the recorded list mixes one episode with sign language, audio description and a trailer
        let recorded = try #require(
            try JSONSerialization.jsonObject(with: Fixture.data("ard-grouping-seasoned")) as? [String: Any]
        )
        let widgets = try #require(recorded["widgets"] as? [[String: Any]])
        var list = try #require(widgets.first { $0["compilationType"] as? String == "itemsOfShow" })
        list["pagination"] = nil
        let series = try JSONSerialization.data(withJSONObject: ["widgets": [list], "synopsis": "Inhalt"])

        let details = try await makeSource { _ in series }.loadSeries(item(.series))

        #expect(details.seasons.map { $0.title } == ["Babylon Berlin"])
        #expect(details.seasons.first?.episodes.map { $0.number } == [8])
        #expect(details.item.description == "Inhalt")
    }

    @Test func videoIsAskedWithTheNewStreamList() async throws {
        let source = makeSource { _ in try Fixture.data("ard-item-episode") }

        _ = try await source.loadVideo(item(.video))

        let request = try #require(requests(containing: "/grouping/").first)
        #expect(parameter("mcV6", of: request) == "true")
        #expect(parameter("embedded", of: request) == "true")
    }

    @Test func itemWithoutAddressIsLoadedByItsId() async throws {
        let source = makeSource { _ in try Fixture.data("ard-item-episode") }

        _ = try await source.loadVideo(CatalogItem(id: "abc", source: .ard, kind: .video, title: "Film"))

        #expect(requests(containing: "/pages/ard/item/abc").count == 1)
    }

    @Test func addressOfAnotherServerIsNotRequested() async {
        let source = makeSource { _ in nil }
        let item = CatalogItem(id: "abc", source: .ard, kind: .video, title: "Film", detailsUrl: URL(string: "https://example.org/abc"))

        await #expect(throws: ArdError.missingAddress) {
            try await source.loadVideo(item)
        }
    }

    @Test func searchAsksForSeriesAndVideos() async throws {
        let source = makeSource { url in
            // The search by title may fail, the others are enough
            if url.path().contains("search-system") { return nil }
            return try Fixture.data(url.path().hasSuffix("grouping") ? "ard-search-grouping" : "ard-search-vod")
        }

        let results = try await source.search("a+b")

        #expect(results.map { $0.kind } == [.series, .series, .series, .video, .video])
        #expect(requests(containing: "searchString=a%2Bb").count == 2)
    }
}
