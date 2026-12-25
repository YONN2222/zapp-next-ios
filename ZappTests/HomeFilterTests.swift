import Foundation
import Testing
@testable import Zapp

/// The cases are the start pages of all broadcasters of 24 December 2026. Android tests with the same file.
@MainActor
struct HomeFilterTests {
    private struct Cases: Decodable {
        struct Row: Decodable {
            let key: String
            let items: [Item]
        }

        struct Item: Decodable {
            let id: String
            let source: Broadcaster
            let kind: CatalogItemKind
            let title: String
            let showTitle: String?
            let seconds: Int?
        }

        struct Expected: Decodable {
            let key: String
            let isShown: Bool
            let onlyFrom: Broadcaster?
            let ids: [String]?
        }

        struct Removed: Decodable {
            let row, title: String
            let reason: HomeFilter.Reason
        }

        let rows: [Row]
        let expected: [Expected]
        let removed: [Removed]
    }

    private let filter = HomeFilter.shared

    private func item(_ title: String, _ source: Broadcaster = .ard, kind: CatalogItemKind = .video, minutes: Int? = 90) -> CatalogItem {
        CatalogItem(id: title, source: source, kind: kind, title: title, durationSeconds: minutes.map { $0 * 60 })
    }

    private func row(_ id: String, _ items: [CatalogItem]) -> CatalogRow {
        CatalogRow(id: id, title: CatalogRow.groupTitle(id), items: items)
    }

    @Test func realStartPagesAreCleanedLikeOnAndroid() throws {
        let cases = try JSONDecoder().decode(Cases.self, from: Fixture.data("home-cases"))
        let rows = cases.rows.map { row in
            CatalogRow(id: row.key, title: CatalogRow.groupTitle(row.key), items: row.items.map { item in
                CatalogItem(id: item.id, source: item.source, kind: item.kind, title: item.title, subtitle: item.showTitle, durationSeconds: item.seconds)
            })
        }

        let start = ContinuousClock.now
        let result = filter.clean(rows)
        print("TIME cleaning \(rows.flatMap(\.items).count) shows of home: \(ContinuousClock.now - start)")

        #expect(result.rows.map(\.id) == cases.expected.filter(\.isShown).map(\.key))
        for expected in cases.expected where expected.isShown {
            #expect(result.rows.first { $0.id == expected.key }?.items.map(\.libraryId) == expected.ids, "\(expected.key)")
        }
        #expect(result.removed == cases.removed.map { HomeFilter.Removed(row: $0.row, title: $0.title, reason: $0.reason) })
    }

    @Test(arguments: [
        ("Tatort | Trailer", HomeFilter.Reason.preview), ("Vorschau: Die neue Staffel", .preview), ("Brainteaser", nil),
        ("Tagesschau vom 23.12.2026: Hauptausgabe", .edition), ("heute journal vom 23. Dezember 2026", .edition), ("Der Mann vom 3. Stock", nil),
        ("Die besten Videos aus der ARD Mediathek", .promotion), ("Kinder unbesorgt schauen lassen?", .promotion)
    ])
    func junkIsRecognisedByItsTitle(title: String, reason: HomeFilter.Reason?) {
        #expect(filter.reason(against: item(title)) == reason)
    }

    @Test func rowsOnlyHoldWhatTheirNameSays() {
        #expect(filter.reason(against: item("Kurz", minutes: 9)) == .short)
        #expect(filter.reason(against: item("Kurzfilm", minutes: 45), in: "top_films") == .short)
        #expect(filter.reason(against: item("Serie", kind: .series, minutes: nil), in: "top_films") == .kind)
        #expect(filter.reason(against: item("Film"), in: "top_series") == .kind)
        // phoenix does not say how long its documentaries are
        #expect(filter.reason(against: item("Doku", .phoenix, minutes: nil), in: "top_docs") == nil)
        #expect(filter.reason(against: item("Livestream", kind: .live)) == .live)
        var abroad = item("Nur in Österreich", .orf)
        abroad.countryLimit = CountryLimit(allowed: ["AT"])
        #expect(filter.reason(against: abroad, country: "DE") == .blocked)
        #expect(filter.reason(against: abroad, country: "AT") == nil)
    }

    @Test func aRowOfOneBroadcasterSaysSoAndPopularIsLeftOut() {
        let items = (1...6).map { item("Film \($0)a", .srf) }
        let result = filter.clean([row("popular", items), row("new", items)]).rows

        // The hidden row has not taken its shows away
        #expect(result.map(\.id) == ["new"])
        #expect(result.first?.title.contains("SRF") == true)
        #expect(result.first?.items.count == 6)
    }

    @Test func broadcastersTakeTurnsAndSmallRowsAreLeftOut() {
        let mixed = (1...4).map { item("ARD \($0)a") } + (1...3).map { item("ARTE \($0)a", .arte) }
        #expect(filter.clean([row("new", mixed)]).rows.first?.items.map(\.source) == [.ard, .arte, .ard, .arte, .ard, .arte, .ard])
        #expect(filter.clean([row("christmas", Array(mixed.prefix(4)))]).rows.isEmpty)
    }

    @Test func newOpensWithFilmsAndNeverWithDW() {
        let items = [item("Clip der Woche", .dw, minutes: 95), item("Kurze Doku", .arte, minutes: 45), item("Langer Film", .arte),
                     item("Serie", .srf, kind: .series, minutes: nil), item("Magazin", .srf, minutes: 30)]
        #expect(filter.clean([row("new", items)]).rows.first?.items.map(\.title) == ["Serie", "Langer Film", "Kurze Doku", "Clip der Woche", "Magazin"])
        #expect(filter.clean([row("top_docs", items)]).rows.first?.items.first?.source == .arte)
    }

    @Test func onlyTwoTopicsStandOnHomeAndTheOthersTakeNothingAway() {
        let topics = ["A", "B", "C"].map { name in row(CatalogRow.topicPrefix + name, (1...5).map { item("\(name) \($0)") }) }
        let christmas = row("christmas", topics[2].items)

        let result = filter.clean(topics + [christmas]).rows

        #expect(result.map(\.id) == [topics[0].id, topics[1].id, "christmas"])
        #expect(result.last?.items == topics[2].items)
    }

    @Test func theSameShowIsOnlyThereOnce() {
        #expect(showName("Inside High Society (Staffel 1, Folge 2)") == showName("Inside High Society – Die Reichen"))
        #expect(showName("(1)") == "1")
        var episode = item("Der Fall", minutes: 45)
        episode.subtitle = "Charité"
        let others = (1...5).map { item("Titel \($0)a", .arte) }
        let shows = [item("Charité", kind: .series, minutes: nil), episode, item("Kobra (1)"), item("Kobra (2)")]

        #expect(filter.clean([row("christmas", shows + others)]).removed.map(\.title) == ["Der Fall", "Kobra (2)"])
    }
}
