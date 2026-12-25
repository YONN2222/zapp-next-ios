import Foundation
import Testing
@testable import Zapp

/// The fixtures hold a web page as text.
private func page(_ name: String) throws -> Data {
    let fixture = try JSONDecoder().decode([String: String].self, from: Fixture.data(name))
    return Data(try #require(fixture["html"]).utf8)
}

/// Answers every request from `answers` by its exact address, everything else is not found.
private func source(_ answers: [String: Data], country: String? = "AT") -> OrfSource {
    OrfSource(client: HTTPClient { request in
        guard let answer = answers[request.url?.absoluteString ?? ""] else {
            throw URLError(.fileDoesNotExist)
        }
        return answer
    }, country: { country })
}

private let streamUrl = "https://stream.test/charite_QXA.mp4/playlist.m3u8"
private let playlist = Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=375000,RESOLUTION=512x288\nlow.m3u8".utf8)
private let placeholder = Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1800000\nchunk.m3u8".utf8)

private let video = CatalogItem(id: "14352908", source: .orf, kind: .video, title: "Video")

struct OrfSourceTests {
    @Test func lengthOfAFoundVideoCanBeNumberOrText() throws {
        func video(_ id: Int, _ duration: String) -> String {
            """
            {"title": "Film \(id)", "topic": "Film", "duration": \(duration), "url_video": "https://orf.test/a.mp4",
             "url_website": "https://on.orf.at/video/\(id)/film"}
            """
        }
        let videos = [video(1, "5400"), video(2, "\"5400\""), video(3, "\"\""), video(4, "null")].joined(separator: ",")

        let items = try OrfSearch.items(from: Data("{\"result\": {\"results\": [\(videos)]}}".utf8))

        #expect(items.map(\.id) == ["1", "2", "3", "4"])
        #expect(items.map(\.durationSeconds) == [5400, 5400, nil, nil])
    }

    @Test func homeShowsTwoLanesWithPlayableVideosInTheOrderOfTheWebsite() async throws {
        let orf = source(["https://on.orf.at/": try page("orf-home")])

        let rows = try await orf.loadPage(.home)

        #expect(rows.map(\.title) == ["Film-Empfehlungen", "Unsere besten Serien"])
        #expect(rows.map(\.id) == ["13869361", "13870123"])
        #expect(rows.first?.items.map(\.id) == ["14352761"])
        let item = try #require(rows.first?.items.first)
        #expect(item.kind == .video)
        #expect(item.durationSeconds == 5400)
        #expect(item.landscapeImageUrl?.absoluteString == "https://images.test/wide.jpg")
        #expect(item.portraitImageUrl == nil)
    }

    @Test func categoryShowsSeriesAndOpensFilmsDirectly() async throws {
        let orf = source(["https://on.orf.at/kategorie/2703833": try page("orf-category")])

        let items = try await orf.loadPage(.films).flatMap(\.items)

        #expect(items.map(\.id) == ["13898856", "14349525"])
        #expect(items.map(\.kind) == [.series, .video])
        #expect(items.first?.portraitImageUrl?.absoluteString == "https://images.test/poster.jpg")
    }

    @Test func episodesAreSortedByNumberWithoutTrailersAndAudioDescription() async throws {
        let orf = source(["https://on.orf.at/sendereihe/13888265": try page("orf-series")])
        let item = CatalogItem(id: "13888265", source: .orf, kind: .series, title: "Charité 1831")

        let details = try await orf.loadSeries(item)

        #expect(details.item.description == "Serie rund um das Krankenhaus")
        #expect(details.seasons.map(\.title) == ["Charité 1831"])
        let episodes = details.seasons.first?.episodes ?? []
        #expect(episodes.map(\.number) == [1, 2])
        #expect(episodes.map(\.item.id) == ["14352908", "14352909"])
        #expect(episodes.first?.item.availableUntil == Date(timeIntervalSince1970: 1_800_558_907))
    }

    @Test func videoPlaysTheAdaptiveStream() async throws {
        let orf = source([
            "https://on.orf.at/video/14352908": try page("orf-video"),
            streamUrl: playlist
        ])

        let show = try await orf.loadVideo(video)

        #expect(show.topic == "Charité 1831")
        #expect(show.title == "Charité 1831 (1/4): Wiedersehen")
        #expect(show.duration == 2669)
        #expect(show.timestamp == 1_797_966_907)
        #expect(show.url_hls == streamUrl)
        #expect(show.url_video.isEmpty)
    }

    @Test func placeholderClipMeansTheRegionIsBlocked() async throws {
        let orf = source([
            "https://on.orf.at/video/14352908": try page("orf-video"),
            streamUrl: placeholder
        ])

        await #expect(throws: VideoBlockedError.region) {
            try await orf.loadVideo(video)
        }
    }

    @Test func youthProtectionNamesTheStartTime() async throws {
        let orf = source(["https://on.orf.at/video/14352908": try page("orf-video-youth")])

        await #expect(throws: VideoBlockedError.age(availableFrom: "20:00")) {
            try await orf.loadVideo(video)
        }
    }

    @Test func searchFindsVideosThatPlayHere() async throws {
        func video(_ id: Int, _ title: String, folder: String = "cms-worldwide", page: String = "https://on.orf.at/video/") -> String {
            """
            {"title": "\(title)", "topic": "Tatort", "description": "", "duration": 5319,
             "url_website": "\(page)\(id)/tatort", "url_video": "https://apasfiis.sf.apa.at/ipad/\(folder)/a.mp4"}
            """
        }
        let videos = [
            video(1, "Vergeltung"), video(2, "Stille Nacht", folder: "cms-austria"), video(3, "AD | Vergeltung"),
            video(4, "Vergeltung (ÖGS)"), video(5, "Ohne Seite", page: "https://tv.orf.at/")
        ]
        let answer = Data("{\"result\": {\"results\": [\(videos.joined(separator: ","))]}}".utf8)
        let address = "https://mediathekviewweb.de/api/query"

        let inGermany = try await source([address: answer], country: "DE").search("tatort")
        #expect(inGermany.map(\.id) == ["1"])
        #expect(inGermany.first?.subtitle == "Tatort")
        #expect(inGermany.first?.durationSeconds == 5319)
        #expect(try await source([address: answer]).search("tatort").map(\.id) == ["1", "2"])
        // Nobody knows where we are, playing finds it out
        #expect(try await source([address: answer], country: nil).search("tatort").count == 2)
    }

    @Test func pageWithoutDataThrows() async {
        let orf = source(["https://on.orf.at/": Data("<html></html>".utf8)])

        await #expect(throws: OrfError.noPageData) {
            try await orf.loadPage(.home)
        }
    }
}
