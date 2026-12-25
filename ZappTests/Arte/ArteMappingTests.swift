import Foundation
import Testing
@testable import Zapp

private func decode<Value: Decodable>(_ json: String) throws -> Value {
    try JSONDecoder().decode(Value.self, from: Data(json.utf8))
}

private func teaser(
    id: String = "1",
    kind: String = "SHOW",
    isCollection: Bool = false,
    extra: String = ""
) -> String {
    """
    {"programId":"\(id)","title":"Title \(id)","kind":{"code":"\(kind)","isCollection":\(isCollection)},
     "mainImage":{"url":"https://img/__SIZE__"}\(extra)}
    """
}

private func zone(_ code: String, template: String, teasers: [String]) -> String {
    """
    {"code":"\(code)","title":"Row \(code)","displayOptions":{"template":"\(template)"},
     "content":{"data":[\(teasers.joined(separator: ","))]}}
    """
}

private func rows(_ zones: [String]) throws -> [CatalogRow] {
    ArteCatalogMapping.rows(from: try decode("{\"zones\":[\(zones.joined(separator: ","))]}"))
}

struct ArteMappingTests {
    @Test func unusableZonesAreSkippedAndOnlyPortraitRowsHavePortraits() throws {
        let result = try rows([
            zone("top", template: "slider-square", teasers: [teaser()]),
            zone("event", template: "event-textOnRightSide", teasers: [teaser()]),
            zone("newsletter", template: "single-newsletter", teasers: [teaser()]),
            zone("links", template: "text-linear", teasers: [teaser()]),
            zone("favorites", template: "horizontal-landscape", teasers: [teaser()]),
            zone("resume-watching", template: "horizontal-landscape", teasers: [teaser()]),
            zone("empty", template: "horizontal-portrait", teasers: []),
            zone("landscape", template: "horizontal-landscape", teasers: [teaser()])
        ])

        #expect(result.map(\.id) == ["landscape"])
        #expect(result.first?.items.first?.portraitImageUrl == nil)
    }

    @Test func onlyAFewRowsWithoutAGroupAreShown() throws {
        let teasers = (0..<30).map { teaser(id: "\($0)") }
        let zones = (0..<10).map { zone("\($0)", template: "horizontal-landscape", teasers: teasers) }

        let result = try rows(zones)

        #expect(result.map(\.id) == (0..<4).map { "\($0)" })
    }

    @Test func onlyVideosAndCollectionsBecomeItems() throws {
        let result = try rows([zone("a", template: "horizontal-landscape", teasers: [
            teaser(id: "link", kind: "EXTERNAL"),
            teaser(id: "clip", kind: "CLIP"),
            teaser(id: "manual", kind: "MANUAL_CLIP"),
            teaser(id: "trailer", kind: "TRAILER"),
            teaser(id: "noCollection", kind: "TV_SERIES"),
            teaser(id: "film"),
            teaser(id: "magazine", kind: "MAGAZINE", isCollection: true),
            teaser(id: "topic", kind: "TOPIC", isCollection: true)
        ])])

        #expect(result.first?.items.map(\.id) == ["film", "magazine", "topic"])
        #expect(result.first?.items.map(\.kind) == [.video, .series, .series])
    }

    @Test func episodesAreNamedByTheirSubtitle() throws {
        let json = [
            teaser(id: "extra", extra: #","subtitle":"Film by someone""#),
            teaser(id: "second", extra: #","subtitle":"Second","episodeInfo":{"episode":2}"#),
            teaser(id: "series", kind: "TV_SERIES", isCollection: true),
            teaser(id: "first", extra: #","subtitle":"First","episodeInfo":{"episode":1},"availability":{"end":"2026-12-28T22:59:00Z"}"#)
        ].joined(separator: ",")
        let content: ArteContent = try decode("{\"data\":[\(json)]}")

        let episodes = ArteSeriesMapping.episodePage(from: content).episodes

        #expect(episodes.map(\.item.title) == ["Title extra", "Second", "First"])
        #expect(episodes.map(\.number) == [nil, 2, 1])
        #expect(episodes.last?.item.availableUntil == Date(timeIntervalSince1970: 1_798_498_740))
    }
}
