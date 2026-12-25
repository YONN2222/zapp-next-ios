import Foundation
import Testing
@testable import Zapp

/// Answers every request from `answers` by a part of its address, everything else is not found.
private func source(_ answers: [String: Data]) -> SrfSource {
    SrfSource(client: HTTPClient { request in
        let url = request.url?.absoluteString ?? ""
        guard let answer = answers.first(where: { url.contains($0.key) }) else {
            throw URLError(.fileDoesNotExist)
        }
        return answer.value
    })
}

private func video(_ id: String) -> CatalogItem {
    CatalogItem(id: id, source: .srf, kind: .video, title: "Video")
}

struct SrfSourceTests {
    @Test func homeHasTwoRowsWithoutVariantsAndTrailers() async throws {
        let list = try Fixture.data("srf-media-list")
        let srf = source(["/video/trending": list, "/video/latestEpisodes": list])

        let rows = try await srf.loadPage(.home)

        #expect(rows.map(\.id) == ["trending", "latest"])
        #expect(rows.first?.items.map(\.id) == ["love", "einstein"])
        let item = try #require(rows.first?.items.first)
        #expect(item.kind == .video)
        #expect(item.subtitle == "Film")
        #expect(item.durationSeconds == 7754)
        let image = item.landscapeImageUrl?.absoluteString ?? ""
        #expect(image.hasPrefix("https://il.srgssr.ch/images/?imageUrl="))
        #expect(image.hasSuffix("love.png&format=jpg&width=480"))
    }

    @Test func documentariesAreTheShowsOfTheTopicWithTheBiggestFirst() async throws {
        let srf = source(["/shows?": try Fixture.data("srf-shows")])

        let documentaries = try await srf.loadPage(.documentaries)
        let series = try await srf.loadPage(.series)

        #expect(documentaries.first?.items.map(\.id) == ["dok", "small"])
        #expect(documentaries.first?.items.first?.kind == .series)
        #expect(documentaries.first?.items.first?.portraitImageUrl != nil)
        #expect(series.first?.items.map(\.id) == ["blind"])
    }

    @Test func filmsAreTheEpisodesOfTheFilmShow() async throws {
        let srf = source(["urn:srf:show:tv:c5f011e6": try Fixture.data("srf-episodes")])

        let rows = try await srf.loadPage(.films)

        #expect(rows.first?.items.map(\.id) == ["dolly", "stickerei"])
    }

    @Test func episodesAreOneSeasonNewestFirst() async throws {
        let srf = source(["urn:srf:show:tv:dok": try Fixture.data("srf-episodes")])
        let show = CatalogItem(id: "dok", source: .srf, kind: .series, title: "DOK")

        let details = try await srf.loadSeries(show)

        #expect(details.item.description == "Dokumentarfilme und Reportagen.")
        #expect(details.seasons.map(\.title) == ["DOK"])
        #expect(details.seasons.first?.episodes.map(\.item.id) == ["dolly", "stickerei"])
        #expect(details.seasons.first?.episodes.map(\.item.durationSeconds) == [3123, 3069])
        #expect(details.seasons.first?.episodes.map(\.isBlocked) == [true, false])
        #expect(details.seasons.first?.episodes.first?.item.availableUntil != nil)
    }

    @Test func videoPrefersHdAndNeverUsesPlainHttp() async throws {
        let srf = source(["urn:srf:video:d78a9b3e": try Fixture.data("srf-video")])

        let show = try await srf.loadVideo(video("d78a9b3e"))

        #expect(show.topic == "Reporter")
        #expect(show.duration == 2091)
        #expect(show.url_hls == "https://srf-vod-amd.akamaized.net/world/hls/reporter/master.m3u8")
        #expect(show.url_video == "https://download-media.srf.ch/world/video/reporter/q50.mp4")
        #expect(show.url_video_hd == nil)
        #expect(show.url_website == "https://www.srf.ch/play/tv/redirect/detail/d78a9b3e")
    }

    @Test func videoBlockedByRegionThrows() async throws {
        let srf = source(["urn:srf:video:e0b7631a": try Fixture.data("srf-video-blocked")])

        await #expect(throws: VideoBlockedError.region) {
            try await srf.loadVideo(video("e0b7631a"))
        }
    }

    @Test(arguments: zip(["AGERATING12", "AGERATING18"], ["20:00", "23:00"]))
    func videoBlockedByAgeNamesTheTime(reason: String, time: String) async {
        let answer = #"{"chapterUrn":"a","chapterList":[{"urn":"a","blockReason":"\#(reason)"}]}"#
        let srf = source(["urn:srf:video:a": Data(answer.utf8)])

        await #expect(throws: VideoBlockedError.age(availableFrom: time)) {
            try await srf.loadVideo(video("a"))
        }
    }

    @Test func searchFindsShowsWithoutVariants() async throws {
        let srf = source(["searchResultShowList?q=a%2Bb": try Fixture.data("srf-search")])

        let results = try await srf.search("a+b")

        #expect(results.map(\.id) == ["3b016ffc"])
        #expect(results.first?.kind == .series)
    }
}
