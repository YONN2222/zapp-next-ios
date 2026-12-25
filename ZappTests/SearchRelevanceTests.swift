import Foundation
import Testing
@testable import Zapp

/// The same examples as on Android.
@MainActor
struct SearchRelevanceTests {
    private func item(_ title: String, _ subtitle: String? = nil, _ source: Broadcaster = .ard) -> CatalogItem {
        var item = CatalogItem(id: title, source: source, kind: .series, title: title)
        item.subtitle = subtitle
        return item
    }

    /// The first results for "maus" on 24 December 2026, in the order of the broadcasters.
    @Test func showsWithTheQueryInTheirNameComeFirst() async throws {
        let ard = FakeCatalogSource(.ard), zdf = FakeCatalogSource(.zdf)
        ard.results = [
            item("Die Maus"), item("Lernen fürs Leben", "Die Rockies"), item("Die Sendung mit der Maus"), item("Twist"),
            item("Lach- und Sachgeschichten", "Die Sendung mit der Maus"), item("Maus")
        ]
        zdf.results = [
            item("Das Haus der Wissenschaft", nil, .zdf), item("Servus Kasperl - Kasperl & Co.: Die Mausefalle", nil, .zdf),
            item("Blackout: Halchter ist vorbereitet", nil, .zdf), item("Maus und Mäuse", nil, .zdf)
        ]

        let found = try await CatalogRepository(sources: [ard, zdf]).search(" Maus ")

        #expect(found.map(\.title) == [
            "Maus", "Maus und Mäuse", "Die Maus", "Die Sendung mit der Maus", "Lach- und Sachgeschichten",
            "Servus Kasperl - Kasperl & Co.: Die Mausefalle",
            "Das Haus der Wissenschaft", "Lernen fürs Leben", "Blackout: Halchter ist vorbereitet", "Twist"
        ])
    }

    /// ZDF never answers, SRF late.
    @Test func nobodyWaitsForTheSlowestAndNothingOnTheScreenMoves() async throws {
        let ard = FakeCatalogSource(.ard), zdf = FakeCatalogSource(.zdf), srf = FakeCatalogSource(.srf)
        ard.results = [item("Twist"), item("Die Maus")]
        srf.results = [item("Das Haus der Wissenschaft", nil, .srf), item("Maus", nil, .srf)]
        srf.delay = .seconds(1)
        zdf.delay = .seconds(3600)
        let catalog = CatalogRepository(sources: [zdf, srf, ard], timeout: .seconds(2), searchPatience: .milliseconds(300))
        let model = SearchModel(catalog: catalog)
        model.query = "Maus"

        let search = Task { await model.search() }
        // The model waits 0.4 s for more letters
        try await Task.sleep(for: .milliseconds(1000))
        #expect(model.results.map(\.title) == ["Die Maus", "Twist"] && !model.isLoading)

        // A result is opened, which ends the task of the page
        search.cancel()
        try await Task.sleep(for: .seconds(1))
        await model.search()
        #expect(model.results.map(\.title) == ["Die Maus", "Twist", "Maus", "Das Haus der Wissenschaft"])
        #expect(!model.hasFailed)
    }

    @Test func theFirstAnswerIsShownAtOnceIfNobodyWasInTime() async throws {
        let ard = FakeCatalogSource(.ard), zdf = FakeCatalogSource(.zdf)
        ard.results = [item("Die Maus")]
        ard.delay = .milliseconds(500)
        zdf.delay = .seconds(3600)
        var updates: [[String]] = []

        let found = try await CatalogRepository(sources: [ard, zdf], timeout: .seconds(1), searchPatience: .milliseconds(100))
            .search("Maus") { updates.append($0.map(\.title)) }

        #expect(updates.first == ["Die Maus"] && found.map(\.title) == ["Die Maus"])
    }

    @Test func severalWordsAccentsAndCaseAreCompared() {
        func rank(_ title: String) -> Int { SearchRelevance.rank(of: item(title), query: "kleine löwen") }

        #expect(rank("KLEINE LÖWEN") == 0)
        #expect(rank("Zwei kleine Lowen") == rank("Löwen, ganz kleine"))
        #expect(rank("Kleine Löwenkinder") == rank("Kleinere Löwen"))
        #expect(rank("Kleine Löwenkinder") < rank("Kleine Tiger"))
        #expect(SearchRelevance.rank(of: item("Die Straße"), query: "STRASSE") == SearchRelevance.rank(of: item("Die Strasse"), query: "straße"))
    }
}
