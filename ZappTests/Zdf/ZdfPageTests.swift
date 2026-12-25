import Foundation
import Testing
@testable import Zapp

struct ZdfPageTests {
    @Test func categoryHasOneRowPerTabAndKeepsThemWhenOneFails() async throws {
        let server = ZdfFakeServer { request in
            if request.has("genre-10019") {
                throw HTTPClient.StatusError(statusCode: 500)
            }
            return try ZdfFakeServer.fixture("zdf-category-serien")
        }

        let rows = try await server.source.loadPage(.films)

        #expect(rows.map(\.id) == ["pub-form-99999", "genre-10292"])
        #expect(rows.map(\.title) == ["Neu verfügbar", "Thriller"])
        #expect(rows.first?.items.first?.id == "der-kommissar-und-der-see-102")
        #expect(await server.requests.allSatisfy { $0.has("pub-form-10004") })
    }

    @Test func categoryThrowsWhenEveryRowFails() async {
        let server = ZdfFakeServer { request in
            if request.has("tabId") {
                throw HTTPClient.StatusError(statusCode: 500)
            }
            return try ZdfFakeServer.fixture("zdf-category-serien")
        }

        await #expect(throws: HTTPClient.StatusError(statusCode: 500)) { try await server.source.loadPage(.series) }
    }

    @Test func onlyAFewTabsWithoutAGroupAreLoaded() async throws {
        let tabs = (1...10).map { "{\"id\":\"tab-\($0)\",\"label\":\"Tab \($0)\"}" }.joined(separator: ",")
        let server = ZdfFakeServer { _ in
            ZdfFakeServer.answer("metaCollectionContent", "{\"tabs\":[\(tabs)],\"smartCollections\":[]}")
        }

        let rows = try await server.source.loadPage(.documentaries)

        #expect(rows.map(\.id) == (1...4).map { "tab-\($0)" })
    }

    @Test func seasonsAreLoadedPageByPageByTheirPosition() async throws {
        let server = ZdfFakeServer { request in
            if request.has(#""seasonIndex":1"#) {
                // Without numbers, like a daily show
                return Self.season(episodes: [("late", nil, "2026-02-01"), ("early", nil, "2026-01-01")])
            }
            if request.has(#""after":"page-2""#) {
                return Self.season(episodes: [("one", 1, "2026-01-01")])
            }
            return Self.season(episodes: [("three", 3, "2026-01-03"), ("two", 2, "2026-01-02")], nextPage: "page-2")
        }
        let item = CatalogItem(id: "serie", source: .zdf, kind: .series, title: "Serie")

        let source = server.source
        let details = try await source.loadSeries(item)

        #expect(details.seasons.map(\.title) == ["Staffel 37", "Staffel 39"])
        #expect(details.item.description == "Beschreibung")
        #expect(details.seasons.last?.episodes.map(\.item.id) == ["three", "two"])
        #expect(details.seasons.last?.episodes.first?.item.availableUntil != nil)
        #expect(await server.requests.count == 1)

        let rest = try await source.loadEpisodes(of: item, page: try #require(details.seasons.last?.nextPage))
        #expect(rest.episodes.map(\.number) == [1])
        #expect(rest.nextPage == nil)

        let daily = try await source.loadEpisodes(of: item, page: try #require(details.seasons.first?.nextPage))
        #expect(daily.episodes.map(\.item.id) == ["late", "early"])
        #expect(daily.episodes.allSatisfy { $0.publishedAt != nil })
    }

    @Test func episodesWithoutNumberComeLast() async throws {
        let server = ZdfFakeServer { _ in
            Self.season(episodes: [("extra", nil, "2026-01-01"), ("two", 2, "2026-01-03"), ("one", 1, "2026-01-02")])
        }
        let item = CatalogItem(id: "serie", source: .zdf, kind: .series, title: "Serie")

        let details = try await server.source.loadSeries(item)

        #expect(details.seasons.last?.episodes.map(\.item.id) == ["one", "two", "extra"])
    }

    @Test func recordedSeriesIsRead() async throws {
        let server = ZdfFakeServer { _ in try ZdfFakeServer.fixture("zdf-series") }
        let item = CatalogItem(id: "das-traumschiff-104", source: .zdf, kind: .series, title: "Das Traumschiff")

        let details = try await server.source.loadSeries(item)

        #expect(details.seasons.map(\.title) == ["Staffel 37", "Staffel 38", "Staffel 39"])
        #expect(details.seasons.last?.episodes.map(\.number) == [1, 2, 3])
        #expect(details.seasons.last?.episodes.first?.item.durationSeconds == 5302)
        #expect(details.seasons.last?.episodes.first?.item.subtitle == "Das Traumschiff")
    }

    private static func season(episodes: [(String, Int?, String)], nextPage: String? = nil) -> Data {
        let nodes = episodes.map { id, number, date in
            """
            {"canonical":"\(id)","title":"\(id)","editorialDate":"\(date)T19:15:00.000000+00:00",
             "episodeInfo":{"episodeNumber":\(number.map { String($0) } ?? "null")},
             "availability":{"vod":{"visibleTo":"2027-09-11T21:59:00.000000+00:00"}}}
            """
        }.joined(separator: ",")
        let pageInfo = "{\"hasNextPage\":\(nextPage != nil),\"endCursor\":\"\(nextPage ?? "end")\"}"

        return ZdfFakeServer.answer("smartCollectionByCanonical", """
        {"teaser":{"description":"Beschreibung"},
         "seasonList":{"nodes":[{"number":39,"title":"Staffel 39"},{"number":37}]},
         "seasons":{"nodes":[{"episodes":{"pageInfo":\(pageInfo),"nodes":[\(nodes)]}}]}}
        """)
    }
}
