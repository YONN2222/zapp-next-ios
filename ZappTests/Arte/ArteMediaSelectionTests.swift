import Foundation
import Testing
@testable import Zapp

private func stream(_ name: String, slot: Int, audio: String, subtitle: String, description: Bool = false) -> String {
    """
    {"url":"https://\(name).m3u8","slot":\(slot),
     "versions":[{"audioLanguage":"\(audio)","subtitleLanguage":"\(subtitle)","audioDescription":\(description)}]}
    """
}

private let film = CatalogItem(id: "1", source: .arte, kind: .video, title: "Card")

private func show(
    _ item: CatalogItem = film,
    streams: [String] = [stream("a", slot: 1, audio: "de", subtitle: "und")],
    restriction: String = "{}",
    metadata: String = #"{"title":"Title"}"#,
    at time: String = "2026-12-23T12:00:00+01:00"
) throws -> MediathekShow {
    let json = """
    {"data":{"attributes":{"metadata":\(metadata),"restriction":\(restriction),
     "streams":[\(streams.joined(separator: ","))]}}}
    """
    let config = try JSONDecoder().decode(ArtePlayerConfig.self, from: Data(json.utf8))
    let now = try #require(ISO8601DateFormatter().date(from: time))
    return try ArteMediaSelection.show(item, config: config, now: now)
}

struct ArteMediaSelectionTests {
    @Test func germanAudioIsPreferredOverGermanSubtitlesAndTheMainVersion() throws {
        let original = stream("original", slot: 1, audio: "hr", subtitle: "en")
        let subtitled = stream("subtitled", slot: 2, audio: "hr", subtitle: "de")
        let description = stream("description", slot: 3, audio: "de", subtitle: "und", description: true)
        let german = stream("german", slot: 4, audio: "de", subtitle: "und")
        let french = stream("french", slot: 2, audio: "fr", subtitle: "und")

        #expect(try show(streams: [original, subtitled, description, german]).url_hls == "https://german.m3u8")
        #expect(try show(streams: [original, subtitled]).url_hls == "https://subtitled.m3u8")
        #expect(try show(streams: [french, original]).url_hls == "https://original.m3u8")
    }

    @Test func episodeKeepsTheTitleOfItsSeries() throws {
        let metadata = #"{"title":"Catherine the Great (1/4)","subtitle":"Der gewisse Gefangene"}"#
        var episode = CatalogItem(id: "1", source: .arte, kind: .video, title: "Der gewisse Gefangene", subtitle: "Catherine The Great")
        episode.seriesId = "arte:RC-027969"

        let played = try show(episode, metadata: metadata)
        #expect(played.topic == "Catherine The Great")
        #expect(played.title == "Der gewisse Gefangene")

        #expect(try show(metadata: metadata).topic == "Catherine the Great (1/4)")
    }

    @Test func geoBlockedVideoIsReported() {
        #expect(throws: VideoBlockedError.region) {
            try show(streams: [], restriction: #"{"geoblocking":{"restrictedArea":true}}"#)
        }
    }

    @Test func videoWithAgeRatingIsOnlyPlayableInItsTimeSlot() throws {
        let slot = #"{"timeSlot":{"startDate":"2026-12-23T21:00:00+00:00","endDate":"2026-12-24T04:59:59+00:00"}}"#

        #expect(throws: VideoBlockedError.age(availableFrom: "22:00")) {
            try show(restriction: slot)
        }
        #expect(try show(restriction: slot, at: "2026-12-24T01:00:00+01:00").url_hls != nil)
    }

    @Test func missingStreamTitleOrDataIsAnError() {
        #expect(throws: ArteError.noStream) { try show(streams: []) }
        #expect(throws: ArteError.noTitle) { try show(metadata: "{}") }
        #expect(throws: ArteError.noPlayerData) {
            try ArteMediaSelection.show(film, config: ArtePlayerConfig(data: nil), now: Date())
        }
    }
}
