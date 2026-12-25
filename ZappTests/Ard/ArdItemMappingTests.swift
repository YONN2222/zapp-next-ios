import Foundation
import Testing
@testable import Zapp

struct ArdItemMappingTests {
    private func home() throws -> ArdPage {
        try ArdTestData.fixture("ard-home", as: ArdPage.self)
    }

    private func item(_ json: String) throws -> CatalogItem? {
        ArdItemMapping.item(try ArdTestData.decoded(json, as: ArdTeaser.self))
    }

    @Test func navigationBannerAndRegionRowsAreSkipped() throws {
        let rows = ArdItemMapping.rowWidgets(try home())

        #expect(rows.map { $0.type } == ["stage", "gridlist"])
    }

    @Test func emptyRowsAreSkipped() throws {
        let page = try ArdTestData.decoded(
            """
            {"widgets": [{"type": "gridlist", "pagination": {"totalElements": 0},
              "links": {"self": {"href": "https://api.ardmediathek.de/w"}}}]}
            """,
            as: ArdPage.self
        )

        #expect(ArdItemMapping.rowWidgets(page).isEmpty)
    }

    @Test func subPagesAndExternalLinksAreDropped() throws {
        let items = ArdItemMapping.rowWidgets(try home()).flatMap { ArdItemMapping.items($0.teasers?.elements ?? []) }

        #expect(Set(items.map { $0.kind }) == [.series, .video, .live])
        #expect(!items.contains { $0.detailsUrl?.path().contains("/editorial/") == true })
        #expect(!items.contains { $0.title.hasPrefix("Handverlesene Tipps") })
    }

    @Test func itemUsesTheTargetAndFillsImagePlaceholders() throws {
        let stage = try #require(ArdItemMapping.rowWidgets(try home()).first)
        let teaser = try #require(stage.teasers?.elements[1])

        let item = try #require(ArdItemMapping.item(teaser))

        #expect(item.id == teaser.links?.target?.id)
        #expect(item.detailsUrl?.absoluteString == teaser.links?.target?.href)
        #expect(item.kind == .video)
        #expect(item.landscapeImageUrl?.absoluteString.contains("w=960") == true)
        #expect(item.portraitImageUrl == nil)
        #expect(item.durationSeconds == 2673)
        #expect(item.channel == "ARD")
        #expect(item.subtitle == "Die 5. Staffel der Historienserie führt ins Berlin von 1831")
    }

    @Test func postersHaveAPortraitImageAndCanBeSeries() throws {
        let posters = ArdItemMapping.rowWidgets(try home())
            .flatMap { $0.teasers?.elements ?? [] }
            .filter { $0.type == "poster" }
        let film = try #require(posters.first.flatMap(ArdItemMapping.item))

        #expect(film.kind == .video)
        #expect(film.portraitImageUrl?.absoluteString.contains("w=720") == true)

        let series = try item(ArdTestData.teaser(type: "poster", href: "https://api.ardmediathek.de/pages/ard/grouping/abc"))
        #expect(series?.kind == .series)
    }

    @Test(arguments: [
        "Titel (Audiodeskription)", "Titel (mit Gebärdensprache)", "Titel (Originalversion)",
        "Titel (OV)", "Titel (Klare Sprache)", "Titel (Hörfassung)"
    ])
    func variantsAreNoItems(title: String) throws {
        #expect(try item(ArdTestData.teaser(title: title)) == nil)
    }

    @Test func partAfterTheLineIsTheSubtitle() throws {
        let item = try #require(try item(ArdTestData.teaser(title: "Cold Case - Der Fall | Doku-Serie")))

        #expect(item.title == "Cold Case - Der Fall")
        #expect(item.subtitle == "Doku-Serie")
    }

    @Test func trailersAndForeignAddressesAreNoItems() throws {
        #expect(try item(ArdTestData.teaser()) != nil)
        #expect(try item(ArdTestData.teaser(coreAssetType: "EXTRA_TRAILER")) == nil)
        #expect(try item(ArdTestData.teaser(href: "https://example.com/item/abc")) == nil)
        #expect(try item(ArdTestData.teaser(href: "http://api.ardmediathek.de/item/abc")) == nil)
    }

    @Test func brokenTeasersDoNotLoseTheOthers() throws {
        let widget = try ArdTestData.decoded(
            """
            {"teasers": [\(ArdTestData.teaser(id: "1")), {"duration": "long"}, null, 7,
              \(ArdTestData.teaser(id: "2", type: "somethingNew")), \(ArdTestData.teaser(id: "3")),
              \(ArdTestData.teaser(id: "1"))]}
            """,
            as: ArdWidget.self
        )

        #expect(ArdItemMapping.items(widget.teasers?.elements ?? []).map { $0.id } == ["1", "3"])
    }

    @Test func variantsAreNotShownAsSearchResults() throws {
        let teasers = try ArdTestData.fixture("ard-search-vod", as: ArdWidget.self).teasers?.elements ?? []

        let items = ArdItemMapping.items(teasers)

        #expect(items.count == teasers.count - 1)
        #expect(!items.contains { $0.title.contains("Audiodeskription") })
    }

    @Test(arguments: [
        ("Das Erste", "ARD"), ("rbb", "RBB"), ("hr-fernsehen", "HR"), ("ARD alpha", "ARD-alpha"),
        ("3Sat", "3sat"), ("arte", "ARTE"), ("Radio Bremen", "rbtv"), ("Neuer Sender", "Neuer Sender")
    ])
    func publisherNamesBecomeChannelsOfTheApp(publisher: String, channel: String) {
        #expect(ArdItemMapping.channel(publisher) == channel)
    }
}
