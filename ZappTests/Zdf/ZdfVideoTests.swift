import Foundation
import Testing
@testable import Zapp

struct ZdfVideoTests {
    private let item = CatalogItem(id: "bangkok-112", source: .zdf, kind: .video, title: "Bangkok")

    /// Answers the video query and then the stream request.
    private func fakeServer(
        video: [String: String] = [:],
        streams: String = "zdf-ptmd-vod",
        changes: [String: String] = [:]
    ) -> ZdfFakeServer {
        ZdfFakeServer { request in
            request.query == "Video"
                ? try ZdfFakeServer.fixture("zdf-video", replacing: video)
                : try ZdfFakeServer.fixture(streams, replacing: changes)
        }
    }

    @Test func videoPlaysTheAdaptiveStream() async throws {
        let server = fakeServer()

        let show = try await server.source.loadVideo(item)

        #expect(show.url_hls?.hasSuffix("master.m3u8?audiotrack=0:deu:TV%20Ton,1:deu:Audiodeskription") == true)
        #expect(show.url_hls?.contains("_a1a2_6628k_p61") == true)
        #expect(show.playbackUrl(for: .high)?.absoluteString == show.url_hls)
        #expect(show.duration == 5302)
        #expect(show.topic == "Das Traumschiff")
        #expect(show.channel == "ZDF")
        #expect(show.url_website == "https://www.zdf.de/video/serien/das-traumschiff-104/bangkok-112")
        #expect(show.versions.count == 2)
        #expect(show.currentVersion(of: show.versions) == show.versions.first)
        #expect(show.subtitles.map(\.url.pathExtension) == ["vtt"])
        let streamRequest = try #require(await server.requests.last)
        #expect(streamRequest.url.path() == "/tmd/2/ngplayer_2_5/vod/ptmd/mediathek/260911_1000_sendung_trs/9")
        #expect(streamRequest.token == "Bearer fake-video-1")
    }

    @Test func aVideoWithoutFilesStoresItsStream() async throws {
        let show = try await fakeServer(changes: ["video/mp4": "video/webm"]).source.loadVideo(item)
        #expect(show.storesStream && show.downloadQualities == [.low, .medium, .high])
    }

    /// A refused answer is a fault with a message of its own.
    @MainActor
    @Test(arguments: [429, 500])
    func aRefusedVideoHasNoLineAboutDownloads(status: Int) async {
        let server = ZdfFakeServer { request in
            if request.query == "Video" { return try ZdfFakeServer.fixture("zdf-video") }
            throw HTTPClient.StatusError(statusCode: status)
        }
        let model = DetailsModel(item: item, catalog: CatalogRepository(sources: [server.source]))
        await model.load(startedShows: [], choice: SourceChoice())
        #expect(!model.hasNoDownload && !model.isDownloadOpen && model.video == nil && model.videoError != nil)
    }

    @Test func downloadsUseTheFilesWithNormalSound() async throws {
        let server = fakeServer()

        let show = try await server.source.loadVideo(item)

        #expect(show.url_video.hasSuffix("_a1a2_1628k_p13v17.mp4"))
        #expect(show.url_video_hd?.hasSuffix("_a1a2_6628k_p61v17.mp4") == true)
        // The smallest file is the normal one, so there is nothing lower
        #expect(show.url_video_low == nil)
    }

    @Test func filesAreChosenByHeightAndUnusableOnesAreLeftOut() async throws {
        func quality(_ height: Int, _ name: String, scheme: String = "https", audio: String = "main") -> String {
            """
            {"highestVerticalResolution":\(height),"audio":{"tracks":[
             {"class":"\(audio)","language":"deu","uri":"\(scheme)://example.org/\(name)"}]}}
            """
        }
        let files = [
            quality(1080, "fhd"), quality(270, "low"), quality(360, "high"), quality(540, "veryhigh"),
            quality(720, "hd"), quality(540, "description", audio: "ad"), quality(1080, "plain", scheme: "http"),
        ].joined(separator: ",")
        let streams = """
        {"priorityList":[{"formitaeten":[
         {"mimeType":"video/mp4","facets":["progressive"],"qualities":[\(files)]},
         {"mimeType":"video/mp4","facets":["progressive","restriction_useragent"],"qualities":[\(quality(540, "restricted"))]},
         {"mimeType":"video/webm","facets":["progressive"],"qualities":[\(quality(540, "webm"))]}
        ]}]}
        """
        let server = ZdfFakeServer { request in
            request.query == "Video" ? try ZdfFakeServer.fixture("zdf-video") : Data(streams.utf8)
        }

        let show = try await server.source.loadVideo(item)

        #expect(show.url_video == "https://example.org/veryhigh")
        #expect(show.url_video_low == "https://example.org/low")
        #expect(show.url_video_hd == "https://example.org/fhd")
        #expect(show.url_hls == nil)
    }

    @Test func plainHttpFilesOfKikaAreNotUsed() async throws {
        let server = fakeServer(
            video: ["/tmd/2/{playerId}/vod/ptmd/mediathek/260911_1000_sendung_trs/9":
                "/content/documents/vod-kika-fake.json?profile=tmd"],
            streams: "zdf-ptmd-kika"
        )

        let show = try await server.source.loadVideo(item)

        #expect(show.url_hls?.hasPrefix("https://kika-vod.ard-mcdn.de/") == true)
        #expect(show.url_video == "")
        #expect(show.url_video_low == nil)
        #expect(await server.requests.last?.url.absoluteString
            == "https://api.zdf.de/content/documents/vod-kika-fake.json?profile=tmd")
    }

    @Test func liveStreamLimitedToSomeCountriesIsNotBlocked() async throws {
        let server = fakeServer(streams: "zdf-ptmd-live")

        let show = try await server.source.loadVideo(item)

        #expect(show.url_hls?.hasPrefix("https://") == true)
        #expect(show.url_video == "")
    }

    @Test func streamRefusedForThisCountryIsBlocked() async throws {
        let server = ZdfFakeServer { request in
            if request.query == "Video" { return try ZdfFakeServer.fixture("zdf-video") }
            if request.url.host() == "api.zdf.de" { return try ZdfFakeServer.fixture("zdf-ptmd-live") }
            throw HTTPClient.StatusError(statusCode: 403)
        }

        await #expect(throws: VideoBlockedError.region) { try await server.source.loadVideo(item) }
    }

    @Test(arguments: [("fsk12", "20:00"), ("fsk16", "22:00"), ("fsk18", "23:00")])
    func ageBlockedVideoNamesTheTime(fsk: String, time: String) async {
        let server = fakeServer(video: [
            #""fskBlocked": false"#: #""fskBlocked": true"#,
            #""fsk": "none""#: "\"fsk\": \"\(fsk)\"",
        ])

        await #expect(throws: VideoBlockedError.age(availableFrom: time)) {
            try await server.source.loadVideo(item)
        }
        #expect(await server.requests.count == 1)
    }
}
