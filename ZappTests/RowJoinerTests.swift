import Foundation
import Testing
@testable import Zapp

/// Titles as the broadcasters used them on 24 December 2026.
struct RowJoinerTests {
    private let joiner = RowJoiner(groups: .shared)

    private func video(_ title: String, _ source: Broadcaster = .ard, minutes: Int? = nil, channel: String? = nil) -> CatalogItem {
        CatalogItem(id: "\(title)-\(minutes ?? 0)", source: source, kind: .video, title: title, channel: channel, durationSeconds: minutes.map { $0 * 60 })
    }

    private func series(_ title: String, _ source: Broadcaster, channel: String? = nil) -> CatalogItem {
        CatalogItem(id: title, source: source, kind: .series, title: title, channel: channel)
    }

    private func row(_ title: String, _ source: Broadcaster, id: String? = nil, items: [String] = ["1", "2", "3"]) -> CatalogRow {
        CatalogRow(id: id ?? title, title: title, items: items.map { video("\(title) \($0)", source) })
    }

    @Test func crimeOfThreeSourcesIsOneRow() throws {
        let rows = joiner.join([
            [row("Crime und spannende Serien", .ard, items: ["a", "b"]), row("Westend Girl | Thriller-Drama-Serie mit Helena Zengel", .ard)],
            [row("Thriller", .zdf, id: "genre-10292", items: ["z"])],
            [row("Krimi und Thriller", .arte, items: ["r"])]
        ])

        let crime = try #require(rows.first { $0.id == "crime" })
        #expect(crime.items.map(\.source) == [.ard, .zdf, .arte, .ard])
        #expect(rows.map(\.title).contains("Westend Girl"))
        #expect(rows.count == 2)
    }

    @Test func rowsFollowTheTableAndOthersComeAfterTheDocumentaries() {
        let rows = joiner.join([[row("Comedy | Lustige Serien", .ard), row("Must-see | Was die Redaktion schaut", .ard),
                                 row("Unsere besten Dokuserien", .ard), row("Unsere Top-Serien", .ard)]])

        #expect(rows.map(\.id) == ["top_series", "top_docs", "current_topics:must-see", "comedy"])
    }

    @Test func seriesOfTwoSourcesAppearsOnceFromItsMaker() {
        let rows = joiner.join([
            [CatalogRow(id: "1", title: "Drama", items: [series("Twin Peaks", .ard, channel: "ARTE.DE"), series("Bad Banks", .ard)])],
            [CatalogRow(id: "2", title: "Drama", items: [series(" twin peaks", .arte, channel: "ARTE"), series("Borgen", .arte)])]
        ])

        #expect(rows.first?.items.map(\.source) == [.arte, .ard, .arte])
        #expect(rows.first?.items.count == 3)
    }

    @Test func filmsWithTheSameTitleOnlyMatchByTheirLength() {
        func count(_ first: Int?, _ second: Int?) -> Int? {
            joiner.join([
                [CatalogRow(id: "1", title: "Dramen", items: [video("Anna Karenina", minutes: first), video("A"), video("B")])],
                [CatalogRow(id: "2", title: "Dramen", items: [video("Anna Karenina", .arte, minutes: second)])]
            ]).first?.items.count
        }
        #expect(count(124, 123) == 3)
        #expect(count(124, 90) == 4)
        #expect(count(nil, 124) == 4)
    }

    @Test func editionsOfOneBroadcasterStayButTheCopyOfAnotherGoes() {
        func edition(_ id: String, _ source: Broadcaster, channel: String? = nil) -> CatalogItem {
            CatalogItem(id: id, source: source, kind: .video, title: "tagesschau", channel: channel, durationSeconds: 900)
        }
        let items = [edition("20 Uhr", .ard), edition("17 Uhr", .ard), edition("20 Uhr", .ard), edition("Kopie", .zdf, channel: "ARD")]

        #expect(ItemCollection(items).items.map(\.id) == ["20 Uhr", "17 Uhr"])
    }

    @Test(arguments: [
        ("ZDFneo", Broadcaster.ard, true), ("ARTE.DE", .ard, true), ("ARD-alpha", .zdf, true),
        ("WDR", .ard, false), ("ZDFinfo", .zdf, false), ("3Sat", .zdf, false), (nil, .ard, false)
    ] as [(String?, Broadcaster, Bool)])
    func channelTellsWhetherAnotherBroadcasterMadeIt(channel: String?, source: Broadcaster, isCopy: Bool) {
        #expect(series("Serie", source, channel: channel).isCopy == isCopy)
    }

    @Test func homeShowsEverythingOnlyInTheFirstRow() {
        let first = CatalogRow(id: "crime", title: "", items: ["a", "b", "c"].map { video($0) })
        let second = CatalogRow(id: "comedy", title: "", items: ["c", "d", "e", "f"].map { video($0) })
        let third = CatalogRow(id: "drama", title: "", items: ["a", "g", "h"].map { video($0) })

        let rows = joiner.withoutRepetitions([first, second, third])

        #expect(rows.map(\.id) == ["crime", "comedy"])
        #expect(rows.last?.items.map(\.title) == ["d", "e", "f"])
    }

    @Test func trailersAndMenusAreNotLoadedAndKnownRowsComeFirst() {
        let unknown = (1...6).map { "Thema \($0)" }
        let titles = ["Navigation", "Aktuelle Film-Highlights | Trailer", "Serien des ZDF"] + unknown + ["Komödien | Kinofilme"]

        let chosen = RowGroups.shared.choose(from: titles, title: { $0 }, id: { $0 })

        #expect(chosen == ["Komödien | Kinofilme"] + unknown.prefix(4))
    }

    @Test(arguments: ["de", "en"])
    func everyGroupHasATitle(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for group in RowGroups.shared.groups {
            #expect(bundle.localizedString(forKey: "row_" + group.key, value: "missing", table: nil) != "missing", "\(group.key)")
        }
    }
}
