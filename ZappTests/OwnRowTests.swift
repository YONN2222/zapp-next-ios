import Foundation
import Testing
@testable import Zapp

@MainActor
struct OwnRowTests {
    private let defaults: UserDefaults
    private let search = OwnRow.Search(query: "tatort", limits: SearchLimits(minMinutes: 60), order: .longest, tab: .all)

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    @Test func rowSurvivesARestartAndCanBeRenamedAndDeleted() throws {
        let store = OwnRowStore(defaults: defaults)
        store.add(search, name: "  ")
        let row = try #require(store.rows.first)
        #expect(row.name == "tatort")

        store.rename(row.id, to: "Krimis")
        let restarted = OwnRowStore(defaults: defaults)
        #expect(restarted.rows.map(\.name) == ["Krimis"])
        #expect(restarted.rows.first?.search == search)

        restarted.delete(row.id)
        #expect(OwnRowStore(defaults: defaults).rows.isEmpty)
    }

    @Test func noMoreThanTenRows() {
        let store = OwnRowStore(defaults: defaults)
        for number in 1...12 { store.add(search, name: "\(number)") }

        #expect(store.isFull)
        #expect(store.rows.count == 10)
    }

    @Test func rowLoadsItsSearchWithItsFilterAndAtMost24Items() async throws {
        let source = FakeCatalogSource(.ard)
        source.results = (1...30).map {
            CatalogItem(id: "\($0)", source: .ard, kind: .video, title: "\($0)", durationSeconds: $0 * 600)
        }
        let row = OwnRow(name: "Krimis", search: search)

        guard case .catalog(let items) = try await row.load(catalog: CatalogRepository(sources: [source])) else {
            Issue.record("Not from the catalog")
            return
        }

        #expect(source.queries == ["tatort"])
        #expect(items.count == 24)
        #expect(items.first?.id == "30")
    }
}
