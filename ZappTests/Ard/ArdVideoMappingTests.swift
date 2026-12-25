import Foundation
import Testing
@testable import Zapp

struct ArdVideoMappingTests {
    private let item = CatalogItem(id: "abc", source: .ard, kind: .video, title: "Titel")

    private func mappedShow(_ json: String) throws -> MediathekShow {
        try ArdVideoMapping.show(from: ArdTestData.decoded(json, as: ArdPage.self), item: item)
    }

    private func fixtureShow(_ name: String) throws -> MediathekShow {
        try ArdVideoMapping.show(from: ArdTestData.fixture(name, as: ArdPage.self), item: item)
    }

    @Test func showUsesStandardAudioOnly() throws {
        let show = try fixtureShow("ard-item-episode")

        #expect(show.url_hls?.hasSuffix("master.m3u8") == true)
        #expect(show.url_video.hasSuffix("640x360-50p-1200kbit.mp4"))
        // the only 1080p file is the audio description
        #expect(show.url_video_hd == nil)
        #expect(show.url_video_low == nil)
        #expect(show.id == "ard:abc")
        #expect(show.topic == "Babylon Berlin")
        #expect(show.duration == 2313)
        #expect(show.channel == "ARD")
        #expect(show.url_website == "https://www.ardmediathek.de/video/abc")
        #expect(show.timestamp == 1_789_841_700)
    }

    @Test func qualitiesAreChosenByWidth() throws {
        let media = [1920, 640, 1280, 960].map { ArdTestData.mp4($0) }

        let show = try mappedShow(ArdTestData.video(media))

        #expect(show.url_video_low == "https://a.de/640.mp4")
        #expect(show.url_video == "https://a.de/960.mp4")
        #expect(show.url_video_hd == "https://a.de/1920.mp4")
        #expect(show.url_hls == nil)
    }

    /// "The Whale" lists the English files next to the German ones.
    @Test func germanFilesWinOverOtherLanguages() throws {
        func media(_ language: String, _ width: Int) -> String {
            """
            {"url": "https://a.de/\(language)\(width).mp4", "mimeType": "video/mp4", "maxHResolutionPx": \(width),
             "audios": [{"kind": "standard", "languageCode": "\(language)"}]}
            """
        }

        let both = try mappedShow(ArdTestData.video([media("eng", 1920), media("deu", 960), media("eng", 960)]))
        let onlyEnglish = try mappedShow(ArdTestData.video([media("eng", 960)]))

        #expect(both.url_video == "https://a.de/deu960.mp4")
        #expect(both.url_video_hd == nil)
        #expect(onlyEnglish.url_video == "https://a.de/eng960.mp4")
        #expect(both.versions.map(\.language).sorted { ($0 ?? "") < ($1 ?? "") } == ["deu", "eng"])
        #expect(both.currentVersion(of: both.versions)?.language == "deu")
        #expect(onlyEnglish.currentVersion(of: onlyEnglish.versions)?.language == "eng")
    }

    @Test func otherSoundsAndSubtitlesCanBeChosen() throws {
        let show = try mappedShow("""
        {"widgets": [{"type": "player_ondemand", "mediaCollection": {"embedded": {
          "streams": [
            {"kind": "main", "media": [
              {"url": "https://a.de/a.mp4", "mimeType": "video/mp4", "audios": [{"kind": "audio-description", "languageCode": "deu"}]},
              {"url": "https://a.de/s.mp4", "mimeType": "video/mp4", "audios": [{"kind": "standard", "languageCode": "deu"}]}]},
            {"kind": "sign-language", "media": [
              {"url": "https://a.de/d.mp4", "mimeType": "video/mp4", "audios": [{"kind": "standard", "languageCode": "deu"}]}]}],
          "subtitles": [{"kind": "normal", "languageCode": "deu", "sources": [
            {"kind": "ebutt", "url": "https://a.de/s.xml"}, {"kind": "webvtt", "url": "https://a.de/s.vtt"}]}]
        }}}]}
        """)

        #expect(show.url_video == "https://a.de/s.mp4")
        #expect(Set(show.versions.map(\.url_video)) == ["https://a.de/a.mp4", "https://a.de/s.mp4", "https://a.de/d.mp4"])
        #expect(Set(show.versions.map(\.label)).count == 3)
        #expect(show.subtitles.map(\.url.absoluteString) == ["https://a.de/s.vtt"])
    }

    @Test func liveStreamHasNoMp4AndNoDuration() throws {
        let show = try fixtureShow("ard-item-live")

        #expect(show.url_video == "")
        #expect(show.url_hls?.hasSuffix("master.m3u8") == true)
        #expect(show.duration == nil)
        // its time has fractions of a second
        #expect(show.timestamp == 1_634_713_938)
    }

    @Test func unencryptedStreamsOfARestrictedVideoMeanBlockedRegion() {
        let media = [ArdTestData.mp4(640, url: "http://a.de/640.mp4")]

        #expect(throws: VideoBlockedError.region) {
            try mappedShow(ArdTestData.video(media))
        }
        #expect(throws: ArdError.noStream) {
            try mappedShow(ArdTestData.video(media, isGeoBlocked: false))
        }
    }

    @Test func videoWithoutPlayerIsAnError() {
        #expect(throws: ArdError.noPlayer) {
            try mappedShow("{\"widgets\": []}")
        }
    }

    @Test func blockedByAgeTellsWhenItCanBePlayed() {
        let json = """
        {"widgets": [{"type": "player_ondemand", "mediaCollection": {"embedded": {
            "meta": {"maturityContentRating": {"age": 12, "isBlocked": true}}}}}]}
        """

        #expect(throws: VideoBlockedError.age(availableFrom: "20:00")) {
            try mappedShow(json)
        }
    }

    @Test(arguments: [("FSK16", "22:00"), ("FSK18", "23:00")])
    func blockedVideoWithoutStreamsUsesTheRatingText(rating: String, time: String) {
        let json = """
        {"fskRating": "\(rating)", "widgets": [{"type": "player_ondemand", "blockedByFsk": true}]}
        """

        #expect(throws: VideoBlockedError.age(availableFrom: time)) {
            try mappedShow(json)
        }
    }
}
