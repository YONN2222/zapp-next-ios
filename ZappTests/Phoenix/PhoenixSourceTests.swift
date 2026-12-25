import Foundation
import Testing
@testable import Zapp

/// Answers every request from `answers` by the end of its address, everything else is not found.
private func source(_ answers: [String: Data]) -> PhoenixSource {
    PhoenixSource(client: HTTPClient { request in
        let url = request.url?.absoluteString ?? ""
        guard let answer = answers.first(where: { url.hasSuffix($0.key) }) else {
            throw URLError(.fileDoesNotExist)
        }
        return answer.value
    })
}

private func pages() throws -> [String: Data] {
    [
        "/response/id/121583": try Fixture.data("phoenix-documentaries"),
        "/sendungseite_overview_json": try Fixture.data("phoenix-shows")
    ]
}

private func videoAnswers(ptmd: Data) throws -> [String: Data] {
    [
        "/response/id/3071868": try Fixture.data("phoenix-article"),
        "/beitrags_details.php?id=4494027": try Fixture.data("phoenix-video"),
        "/tmd/2/ngplayer_2_3/vod/ptmd/phoenix/clip": ptmd
    ]
}

private let video = CatalogItem(id: "3071868", source: .phoenix, kind: .video, title: "Video")

struct PhoenixSourceTests {
    @Test func homeShowsDocumentariesAndShows() async throws {
        let phoenix = source(try pages())

        let rows = try await phoenix.loadPage(.home)

        #expect(rows.map(\.id) == ["documentaries", "shows"])
        #expect(rows.first?.items.map(\.id) == ["3071868"])
        let item = try #require(rows.first?.items.first)
        #expect(item.title == "Gaddafi")
        #expect(item.subtitle == "Despoten")
        #expect(item.landscapeImageUrl?.absoluteString == "https://www.phoenix.de/sixcms/a%20b.jpg")
        #expect(rows.last?.items.map(\.id) == ["2076355", "140752"])
        #expect(rows.last?.items.allSatisfy { $0.kind == .series } == true)
    }

    @Test func documentariesOnlyShowDocumentarySeries() async throws {
        let phoenix = source(try pages())

        let rows = try await phoenix.loadPage(.documentaries)

        #expect(rows.last?.items.map(\.id) == ["2076355"])
    }

    @Test(arguments: [CatalogPage.series, .films])
    func otherPagesAreEmpty(page: CatalogPage) async throws {
        #expect(try await source([:]).loadPage(page).isEmpty)
    }

    @Test func seriesIsLoadedPageByPageNewestFirst() async throws {
        let older = #"""
        {"content":{"items":[{"link":"/x-a-1.html","titel":"Show","subtitel":"Old","online":"2024-01-01 10:00:00",
        "inhalt_video":true}],"next_url":""}}
        """#
        let phoenix = source([
            "/response/id/2076355": try Fixture.data("phoenix-show"),
            "/response/id/2076355/skip/25": Data(older.utf8)
        ])
        let item = CatalogItem(id: "2076355", source: .phoenix, kind: .series, title: "Alles, was Recht ist")

        let details = try await phoenix.loadSeries(item)

        #expect(details.item.description == "Juristische Fragen")
        #expect(details.seasons.map(\.title) == ["Alles, was Recht ist"])
        #expect(details.seasons.first?.episodes.map(\.item.title) == ["Die Sexarbeit", "Die Drogen"])

        let page = try await phoenix.loadEpisodes(of: item, page: try #require(details.seasons.first?.nextPage))
        #expect(page.episodes.map(\.item.title) == ["Old"])
        #expect(page.episodes.first?.publishedAt == Date(timeIntervalSince1970: 1_704_099_600))
        #expect(page.nextPage == nil)
    }

    @Test func videoUsesTheStreamAndKeepsFilesOnlyIfDownloadsAreAllowed() async throws {
        let phoenix = source(try videoAnswers(ptmd: try Fixture.data("phoenix-ptmd")))

        let show = try await phoenix.loadVideo(video)

        #expect(show.topic == "Dokumentationen")
        #expect(show.title == "Libyens Herrscher")
        #expect(show.channel == "PHOENIX")
        #expect(show.duration == 2585)
        #expect(show.url_hls == "https://stream.test/master.m3u8")
        #expect(show.url_video == "https://files.test/808.mp4")
    }

    @Test func refusedStreamOfARestrictedVideoMeansTheRegionIsBlocked() async throws {
        let ptmd = String(decoding: try Fixture.data("phoenix-ptmd"), as: UTF8.self)
            .replacingOccurrences(of: #""value": "none""#, with: #""value": "de""#)
        let answers = try videoAnswers(ptmd: Data(ptmd.utf8))
        let phoenix = PhoenixSource(client: HTTPClient { request in
            let url = request.url?.absoluteString ?? ""
            guard let answer = answers.first(where: { url.hasSuffix($0.key) }) else {
                throw HTTPClient.StatusError(statusCode: 403)
            }
            return answer.value
        })

        await #expect(throws: VideoBlockedError.region) {
            try await phoenix.loadVideo(video)
        }
    }

    @Test func ratedVideoIsBlockedDuringTheDay() throws {
        let json = #"{"attributes":{"fsk":{"value":"fsk16"}}}"#
        let restrictions = try JSONDecoder().decode(PhoenixRestrictions.self, from: Data(json.utf8))
        // 2026-12-23, 21:00 and 22:00 in Germany
        let evening = Date(timeIntervalSince1970: 1_798_056_000)
        let night = Date(timeIntervalSince1970: 1_798_059_600)

        #expect(throws: VideoBlockedError.age(availableFrom: "22:00")) {
            try PhoenixVideoMapping.checkAge(restrictions, now: evening)
        }
        #expect(throws: Never.self) {
            try PhoenixVideoMapping.checkAge(restrictions, now: night)
        }
    }

    @Test func searchJoinsTheWordsAndOnlyFindsVideos() async throws {
        let phoenix = source(["/term/m%C3%BCller+despoten/sort/online": try Fixture.data("phoenix-search")])

        let results = try await phoenix.search("müller: despoten?")

        #expect(results.map(\.id) == ["3071868"])
    }
}
