import Foundation
import Testing
@testable import Zapp

@MainActor
struct HeroItemsTests {
    private func row(_ id: String, _ source: Broadcaster, _ items: [String], isStage: Bool = false) -> CatalogRow {
        let catalogItems = items.map { name in
            let image = name.hasPrefix("poster") ? URL(string: "https://example.org/\(name).jpg") : nil
            let kind: CatalogItemKind = name.hasPrefix("live") ? .live : .video
            let minutes = name.hasPrefix("clip") ? 45 : 60
            return CatalogItem(id: name, source: source, kind: kind, title: name, portraitImageUrl: image, durationSeconds: minutes * 60)
        }
        return CatalogRow(id: id, title: id, items: catalogItems, isStage: isStage)
    }

    @Test func broadcastersTakeTurns() {
        let rows = [row("a", .ard, ["a1", "a2", "a3"]), row("b", .zdf, ["z1", "z2"]), row("c", .arte, ["r1", "r2"])]

        #expect(heroItems(from: rows).map(\.id) == ["a1", "z1", "r1", "a2", "z2"])
        // Neither what stands below nor what was already watched
        #expect(heroItems(from: rows, firstRow: rows[0], finishedIds: ["zdf:z1"]).map(\.id) == ["z2", "r1", "r2"])
    }

    @Test func onPhonesOnlySharpPicturesStandOnTheLargeStage() {
        func item(_ id: String, _ source: Broadcaster, poster: String? = nil, landscape: String? = nil) -> CatalogItem {
            CatalogItem(
                id: id, source: source, kind: .series, title: id,
                landscapeImageUrl: landscape.flatMap(URL.init(string:)), portraitImageUrl: poster.flatMap(URL.init(string:))
            )
        }
        let ard = (1...3).map { item("ard\($0)", .ard, poster: "https://api.ardmediathek.de/image-service/images/urn:\($0)?w=720") }
        let srf = item("srf", .srf, poster: "https://il.srgssr.ch/images/?imageUrl=a&width=480")
        let arte = item("arte", .arte, poster: "https://api-cdn.arte.tv/img/v2/image/a/300x450")
        let orf = item("orf", .orf, poster: "https://api-tvthek.orf.at/assets/a.jpg")
        let zdf = item("zdf", .zdf, landscape: "https://www.zdf.de/assets/a~1280x720")
        func ids(_ items: [CatalogItem], isOnPhone: Bool = true) -> [String] {
            heroItems(from: [CatalogRow(id: "a", title: "a", items: items)], isOnPhone: isOnPhone).map(\.id)
        }

        #expect(ids([arte, zdf] + ard + [srf, orf]) == ["zdf", "ard1", "srf", "orf", "ard2"])
        // Too few of them, so another one fills up
        #expect(ids([arte, zdf, ard[0]]) == ["zdf", "ard1", "arte"])
        #expect(ids([arte, zdf, ard[0]], isOnPhone: false) == ["arte", "zdf", "ard1"])
    }

    @Test(arguments: [("3sat", Broadcaster.ard, false), ("WDR", .ard, true), ("KiKA", .ard, true), ("3sat", .zdf, true), ("Neuer Sender", .ard, true)])
    func onlyPostersOf3satNeedATitle(channel: String, source: Broadcaster, hasTitle: Bool) {
        var item = CatalogItem(id: "a", source: source, kind: .series, title: "Serie", channel: channel)
        #expect(!item.hasTitleInPoster)
        item.portraitImageUrl = URL(string: "https://example.org/a.jpg")
        #expect(item.hasTitleInPoster == hasTitle)
    }

    @Test func clipsAreNoTitlesForTheLargeImage() {
        var series = CatalogItem(id: "series", source: .orf, kind: .series, title: "Serie")
        series.durationSeconds = nil
        let unknown = CatalogItem(id: "unknown", source: .orf, kind: .video, title: "Ohne Länge")
        var clips = row("a", .orf, ["clip1", "clip2", "film"], isStage: true)
        clips.items += [unknown, series]

        #expect(heroItems(from: [clips]).map(\.id) == ["film", "series"])
    }

    @Test func titlesOfTheHeroDoNotOpenARow() {
        let rows = [row("a", .ard, ["a1", "a2", "a3", "a4"]), row("b", .zdf, ["z1", "z2"]), row("c", .arte, ["r1", "r2", "r3"])]
        let hero = [rows[0].items[1], rows[1].items[0], rows[2].items[2]]

        // A row of two has nothing else to show
        #expect(withoutHeroInFront(rows, hero: hero).map { $0.items.map(\.id) } == [["a1", "a3", "a2", "a4"], ["z1", "z2"], ["r1", "r2", "r3"]])
    }

    @Test func everyCardHasAUsefulLine() {
        func facts(_ subtitle: String?, minutes: Int?, kind: CatalogItemKind = .video) -> String {
            CatalogItem(id: "a", source: .srf, kind: kind, title: "Titel", subtitle: subtitle, durationSeconds: minutes.map { $0 * 60 }).cardFacts
        }
        #expect(facts("Ein Dichter, eine Muse", minutes: 120) == "Ein Dichter, eine Muse")
        #expect(facts("Film", minutes: 135).hasPrefix("Film, 135"))
        #expect(facts("Film", minutes: nil) == "Film, SRF")
        #expect(facts(nil, minutes: 52).hasPrefix("52"))
        #expect(facts(nil, minutes: nil, kind: .series).hasSuffix(", SRF"))
    }

    @Test func postersAndStageComeFirstAndLiveIsLeftOut() {
        let rows = [row("a", .ard, ["a1", "poster1"]), row("stage", .ard, ["live", "s1", "poster2"], isStage: true)]

        #expect(heroItems(from: rows).map(\.id) == ["poster2", "poster1", "s1"])
    }
}
