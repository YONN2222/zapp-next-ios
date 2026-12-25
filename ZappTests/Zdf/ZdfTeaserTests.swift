import Foundation
import Testing
@testable import Zapp

struct ZdfTeaserTests {
    @Test func homeHasTheClusterRowsWithUsableItems() async throws {
        let server = ZdfFakeServer { _ in try ZdfFakeServer.fixture("zdf-home") }

        let rows = try await server.source.loadPage(.home)

        // The first row only has a collection page and dynamic teasers, the second is a recommendation list
        #expect(rows.map(\.title) == ["Top-Serien zum Streamen"])
        let items = try #require(rows.first?.items)
        #expect(items.map(\.id) == [
            "der-herr-der-ringe-die-ringe-der-macht-100",
            "the-forsytes-familie-verpflichtet-100",
            "film-club-100",
        ])
        #expect(items.allSatisfy { $0.kind == .series && $0.source == .zdf && $0.portraitImageUrl == nil })
        #expect(items.first?.landscapeImageUrl?.absoluteString.contains("~1280x720") == true)
        #expect(await server.requests.first?.has(#""canonical":"fake-startseite""#) == true)
    }

    @Test func teasersAreMappedByTheirType() async throws {
        let results = [
            #"{"__typename":"LiveTv","canonical":"livetv","title":"Live TV"}"#,
            #"{"__typename":"ZappingChannel"}"#,
            #"{"__typename":"DynamicTeaser"}"#,
            #"{"__typename":"ExternalLink"}"#,
            #"{"__typename":"MetaCollection","canonical":"meta","title":"Sammlung"}"#,
            """
            {"__typename":"Video","canonical":"live","title":"3sat Live","currentMediaType":"LIVE",
             "contentOwner":{"title":"ZDF"},"currentMedia":{"nodes":[{"tvService":"3sat"}]}}
            """,
            #"{"__typename":"Video","canonical":"trailer","title":"Vorschau","contentType":"TRAILER"}"#,
            #"{"__typename":"Video","canonical":"dgs","title":"Folge (mit Gebärdensprache)"}"#,
            #"{"__typename":"Video","canonical":"ad","title":"Folge (Audiodeskription)"}"#,
            #"{"__typename":"Video","canonical":"broken","title":42}"#,
            """
            {"__typename":"MovieSmartCollection","canonical":"film-movie","title":"Sammlung",
             "teaser":{"title":"Der Film","description":"Text"},"contentOwner":{"title":"ZDF"},
             "video":{"canonical":"film","title":"Video","currentMedia":{"nodes":[
              {"vodMediaType":"DGS","duration":1},{"vodMediaType":"DEFAULT","duration":5400}]}}}
            """,
            #"{"__typename":"EndlessSeriesSmartCollection","canonical":"serie","title":"Serie"}"#,
            #"{"__typename":"SeasonSeriesSmartCollection","canonical":"ard","title":"A","contentOwner":{"title":"ARD"}}"#,
            #"{"__typename":"SeasonSeriesSmartCollection","canonical":"arte","title":"B","contentOwner":{"title":"ARTE"}}"#,
        ]
        let json = results.map { "{\"item\":\($0)}" }.joined(separator: ",")
        let server = ZdfFakeServer { _ in ZdfFakeServer.answer("searchDocuments", "{\"results\":[\(json)]}") }

        let items = try await server.source.search("a")

        #expect(items.map(\.id) == ["live", "film", "serie"])
        #expect(items.map(\.kind) == [.live, .video, .series])
        #expect(items.first?.channel == "3sat")
        #expect(items[1].title == "Der Film")
        #expect(items[1].durationSeconds == 5400)
    }
}
