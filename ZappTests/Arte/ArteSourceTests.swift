import Foundation
import Testing
@testable import Zapp

/// Answers every request from `answers` by the end of its address, everything else is not found.
private func source(_ answers: [String: Data]) -> ArteSource {
    ArteSource(client: HTTPClient { request in
        let url = request.url?.absoluteString ?? ""
        guard let answer = answers.first(where: { url.hasSuffix($0.key) }) else {
            throw URLError(.fileDoesNotExist)
        }
        return answer.value
    })
}

private func episode(_ number: Int) -> String {
    """
    {"programId":"\(number)","title":"Series","subtitle":"Episode \(number)",
     "kind":{"code":"SHOW","isCollection":false},"episodeInfo":{"episode":\(number)}}
    """
}

private func zone(_ code: String, title: String, teasers: [String], next: String = "null") -> String {
    """
    {"code":"\(code)","title":"\(title)","displayOptions":{"template":"horizontal-landscape"},
     "content":{"data":[\(teasers.joined(separator: ","))],"pagination":{"links":{"next":\(next)}}}}
    """
}

private func page(_ zones: [String]) -> Data {
    Data("{\"zones\":[\(zones.joined(separator: ","))]}".utf8)
}

struct ArteSourceTests {
    private let series = CatalogItem(id: "RC-1", source: .arte, kind: .series, title: "Series")

    @Test func recommendationsComeFromTheirOwnZone() async throws {
        let arte = source([
            "/programs/1-A/": page([
                zone("RC-028500", title: "Frohe Festtage!", teasers: [episode(1)]),
                zone("program_recommendations_1-A", title: "Auch interessant für Sie", teasers: [episode(2), episode(3)]),
                zone("program_categoryMostViewed_1-A", title: "Die meistgesehenen Videos", teasers: [episode(4)])
            ])
        ])

        let film = CatalogItem(id: "1-A", source: .arte, kind: .video, title: "Film")
        #expect(try await arte.loadRecommendations(for: film).map(\.id) == ["2", "3"])
    }

    @Test func homePageShowsTheRowsWithVideos() async throws {
        let arte = source(["/pages/HOME/": try Fixture.data("arte-page-home")])

        let rows = try await arte.loadPage(.home)

        #expect(rows.map(\.id) == ["series"])
        let item = try #require(rows.first?.items.first)
        #expect(item.id == "RC-028049")
        #expect(item.kind == .series)
        let image = "https://api-cdn.arte.tv/img/v2/image/aQ3kTLTPxrjdUwga8smQQU"
        #expect(item.landscapeImageUrl?.absoluteString == "\(image)/768x432?type=TEXT")
        #expect(item.portraitImageUrl?.absoluteString == "\(image)/300x450?type=TEXT")
    }

    @Test(arguments: zip(
        [CatalogPage.home, .series, .films, .documentaries],
        ["HOME", "SER", "CIN", "DOR"]
    ))
    func everyPageHasItsOwnAddress(catalogPage: CatalogPage, code: String) async throws {
        let arte = source(["/pages/\(code)/": page([zone(code, title: "Row", teasers: [episode(1)])])])

        #expect(try await arte.loadPage(catalogPage).map(\.id) == [code])
    }

    @Test func brokenTeaserDoesNotBreakThePage() async throws {
        let broken = #"{"programId":"2","title":"Broken","duration":"long","kind":{"code":"SHOW"}}"#
        let teasers = [broken, "null", #""text""#, episode(1)]
        let arte = source(["/pages/HOME/": page([zone("a", title: "Row", teasers: teasers), "42"])])

        let rows = try await arte.loadPage(.home)

        #expect(rows.map(\.id) == ["a"])
        #expect(rows.first?.items.map(\.id) == ["1"])
    }

    @Test func failingRequestThrows() async {
        await #expect(throws: URLError.self) {
            try await source([:]).loadPage(.home)
        }
    }

    @Test func answerWithoutZonesThrows() async {
        await #expect(throws: DecodingError.self) {
            try await source(["/pages/HOME/": Data("{}".utf8)]).loadPage(.home)
        }
    }

    @Test func aSeasonIsLoadedPageByPage() async throws {
        let seasonZone = zone(
            "collection_subcollection_RC-1_RC-2",
            title: "Season 1",
            teasers: [episode(2)],
            next: "\"https://arte.test/page=2\""
        )
        let secondPage = #"{"data":[\#(episode(1))],"pagination":{"links":{"next":null}}}"#
        let arte = source(["/collections/RC-1/": page([seasonZone]), "page=2": Data(secondPage.utf8)])

        let season = try #require(try await arte.loadSeries(series).seasons.first)
        #expect(season.title == "Season 1")
        #expect(season.episodes.map(\.item.title) == ["Episode 2"])

        let page = try await arte.loadEpisodes(of: series, page: try #require(season.nextPage))
        #expect(page.episodes.map(\.number) == [1])
        #expect(page.nextPage == nil)
    }

    @Test func collectionWithoutSeasonsIsOneSeasonNamedLikeTheCollection() async throws {
        let header = zone(
            "collection_content_RC-1",
            title: "Header",
            teasers: [#"{"title":"Collection","shortDescription":"About","kind":{"code":"TV_SERIES","isCollection":true}}"#]
        )
        let videos = zone("collection_videos_RC-1", title: "All videos", teasers: [episode(1)])
        let arte = source(["/collections/RC-1/": page([header, videos])])

        let details = try await arte.loadSeries(series)

        #expect(details.seasons.map(\.title) == ["Collection"])
        #expect(details.item.description == "About")
    }

    @Test func seasonsReplaceTheListOfAllVideos() async throws {
        let videos = zone("collection_videos_RC-1", title: "All videos", teasers: [episode(1), episode(2)])
        let first = zone("collection_subcollection_RC-1_A", title: "Season 1", teasers: [episode(1)])
        let second = zone("collection_subcollection_RC-1_B", title: "Season 2", teasers: [episode(2)])
        let upcoming = zone("collection_upcoming_RC-1", title: "Soon", teasers: [episode(3)])
        let arte = source(["/collections/RC-1/": page([videos, first, second, upcoming])])

        #expect(try await arte.loadSeries(series).seasons.map(\.title) == ["Season 1", "Season 2"])
    }

    @Test func searchFindsSeriesAndVideos() async throws {
        let arte = source(["/pages/SEARCH/?page=1&query=a%2Bb": try Fixture.data("arte-search")])

        let results = try await arte.search("a+b")

        #expect(results.first?.id == "RC-028077")
        #expect(results.first { $0.id == "040258-000-A" }?.kind == .video)
        #expect(results.first?.portraitImageUrl == nil)
    }

    @Test func videoIsTheStreamOfThePlayerConfig() async throws {
        let arte = source(["/config/de/133185-001-A": try Fixture.data("arte-player-config")])
        let item = CatalogItem(id: "133185-001-A", source: .arte, kind: .video, title: "Video")

        let show = try await arte.loadVideo(item)

        #expect(show.topic == "Konfliktzone – Globale Krisen kurz erklärt")
        #expect(show.title == "Kuba: Eskalation in der Karibik?")
        #expect(show.channel == "ARTE")
        #expect(show.duration == 1740)
        #expect(show.timestamp == 1_797_912_000)
        #expect(show.url_hls?.hasSuffix("/133185-001-A.m3u8") == true)
        #expect(show.url_video.isEmpty)
        #expect(show.url_website?.contains("/133185-001-A/") == true)
    }
}
