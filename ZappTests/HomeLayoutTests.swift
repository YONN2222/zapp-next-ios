import Foundation
import Testing
@testable import Zapp

@MainActor
struct HomeLayoutTests {
    private let tatort = OwnRow(name: "Krimis", search: .init(query: "tatort", limits: SearchLimits(), order: .relevance, tab: .all))

    private func item(_ id: String) -> CatalogItem {
        CatalogItem(id: id, source: .ard, kind: .series, title: id)
    }

    private func row(_ id: String, _ items: [String]) -> CatalogRow {
        CatalogRow(id: id, title: id, items: items.map(item))
    }

    /// One text per row: its key, and the shows of rows from the catalog.
    private func layout(_ rows: [CatalogRow], _ arrangement: Arrangement, own: [OwnRow] = [], items: [OwnRow.ID: OwnRowItems] = [:]) -> [String] {
        HomeLayout.sections(rows: rows, arrangement: arrangement, ownRows: own, ownItems: items).flatMap { section in
            guard case .catalog(let rows) = section else { return [section.id] }
            return rows.map { $0.id + ":" + $0.items.map(\.id).joined() }
        }
    }

    @Test func aNewUserSeesFewRowsInAFixedOrder() {
        let names = ["crime", "popular", "current_topics:wahl", "top_docs", "christmas", "top_films", "new", "top_series", "for_you", "because_watched", "expiring"]
        let rows = names.map { row($0, ["a", "b", "c", "d", "e"]) }

        #expect(layout(rows, HomeLayout.arrangement(Arrangement())).map { String($0.split(separator: ":")[0]) } == [
            "continue_watching", "live", "for_you", "my_list", "new", "top_series", "top_films", "christmas", "top_docs",
            "because_watched", "expiring"
        ])
        // Whoever wants "Beliebt" has it, and so does everybody who arranged home before
        var arranged = HomeLayout.arrangement(Arrangement())
        arranged.setHidden(false, "popular", of: HomeLayout.keys(ownRows: []))
        #expect(HomeLayout.groups(arranged).contains("popular") && !HomeLayout.groups(arranged).contains("crime"))
        #expect(HomeLayout.groups(Arrangement()) == ["new", "top_series", "top_films", "christmas", "top_docs"])
    }

    @Test func emptyRowsDoNotCountForTheLimit() {
        let rows = ["new", "top_series", "top_films"].map { row($0, ["a"]) }
        let arrangement = HomeLayout.arrangement(Arrangement())
        func shown(_ maximum: Int, empty: Set<String>) -> [String] {
            HomeLayout.sections(
                rows: rows, arrangement: arrangement, ownRows: [], ownItems: [:], maximumRows: maximum, empty: empty
            ).flatMap { section in
                if case .catalog(let rows) = section { rows.map(\.id) } else { [section.id] }
            }
        }
        #expect(shown(4, empty: []) == ["continue_watching", "live", "my_list", "new"])
        #expect(shown(4, empty: ["continue_watching", "my_list"]) == ["live", "new", "top_series", "top_films"])
    }

    @Test func whoeverHasArrangedHomeKeepsIt() {
        let own = Arrangement(rawValue: "+crime\n+new\n-top_series")
        #expect(HomeLayout.arrangement(own) == own)
        #expect(layout([row("top_series", ["a"]), row("new", ["b"]), row("crime", ["c"])], own).filter { $0.contains(":") } == ["crime:c", "new:b"])
        #expect(HomeLayout.groups(own).isSuperset(of: ["crime", "new"]))
        #expect(!HomeLayout.groups(own).contains("top_series"))

        // The first change keeps everything else as it was
        var changed = HomeLayout.arrangement(Arrangement())
        changed.setHidden(false, "crime", of: HomeLayout.keys(ownRows: []))
        let stored = Arrangement(rawValue: changed.rawValue)
        #expect(!stored.hidden.contains("crime") && stored.hidden.contains("comedy"))
    }

    @Test func aPartOfTheListIsMovedWithoutTheOthers() {
        var arrangement = Arrangement()
        arrangement.move(["a", "c", "d"], of: ["a", "b", "c", "d"], from: [2], to: 0)
        #expect(arrangement.ordered(["a", "b", "c", "d"]) == ["d", "b", "a", "c"])
    }

    @Test func ownRowKeepsItsShows() {
        let rows = [row("crime", ["a", "b", "c"])]
        let items: [OwnRow.ID: OwnRowItems] = [tatort.id: .catalog([item("a")])]

        #expect(layout(rows, Arrangement(), own: [tatort], items: items).suffix(2) == [tatort.homeKey + ":a", "crime:abc"])
        #expect(layout(rows, Arrangement(), own: [tatort]).last == "crime:abc")
        #expect(HomeLayout.title(of: tatort.homeKey, ownRows: [tatort]) == "Krimis")
    }

    @Test func nothingIsLeftWhenAllIsHidden() {
        var arrangement = Arrangement()
        let keys = HomeLayout.keys(ownRows: [])
        #expect(Set(keys).count == keys.count)
        for key in keys { arrangement.setHidden(true, key, of: keys) }
        #expect(layout([row("crime", ["a", "b", "c"])], arrangement).isEmpty)
    }

    @Test func anOlderSearchDoesNotBringBackAChannelThatIsOff() async throws {
        let contents = OwnRowContents(file: .temporaryDirectory.appending(path: UUID().uuidString))
        let older = Task {
            await contents.load([tatort], channelFilter: ChannelFilter()) { _ in
                try await Task.sleep(for: .milliseconds(200))
                return .catalog([item("off"), item("on")])
            }
        }
        try await Task.sleep(for: .milliseconds(50))
        await contents.load([tatort], channelFilter: ChannelFilter(channelsOff: ["arte"])) { _ in .catalog([item("on")]) }
        await older.value

        guard case .catalog(let items) = contents.items[tatort.id] else {
            Issue.record("Nothing was found")
            return
        }
        #expect(items.map(\.id) == ["on"])
    }

    @Test func searchTextsOfDeletedRowsAndProfilesDoNotStay() async throws {
        let device = UserDefaults(suiteName: UUID().uuidString)!
        let store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: .temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let profile = try #require(store.create(name: "Zwei", picture: "red"))
        let file = OwnRowContents.file(ofProfile: profile.id)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let contents = OwnRowContents(file: file)
        func text() throws -> String { try String(contentsOf: file, encoding: .utf8) }

        await contents.load([tatort], channelFilter: ChannelFilter()) { _ in .catalog([]) }
        #expect(try text().contains("tatort"))
        await contents.load([], channelFilter: ChannelFilter()) { _ in .catalog([]) }
        #expect(try !text().contains("tatort"))

        store.delete(profile.id)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func ownRowsAreSearchedAgainAfterAWhileOrAChange() async {
        struct Failure: Error {}
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        var contents = OwnRowContents(file: file)
        let start = Date(timeIntervalSince1970: 0)
        var searches = 0
        func load(_ row: OwnRow, minutes: Double, fails: Bool = false) async {
            await contents.load([row], channelFilter: ChannelFilter(), now: start + minutes * 60) { _ in
                searches += 1
                if fails { throw Failure() }
                return .catalog([item("a")])
            }
        }

        await load(tatort, minutes: 0)
        await load(tatort, minutes: 29)
        #expect(searches == 1)
        // The next start of the app
        contents = OwnRowContents(file: file)
        await load(tatort, minutes: 29)
        #expect(searches == 1)
        #expect(contents.items.count == 1)
        await load(tatort, minutes: 31, fails: true)
        #expect(searches == 2)
        #expect(contents.items.count == 1)

        await load(tatort, minutes: 32)
        var changed = tatort
        changed.search?.query = "polizeiruf"
        await load(changed, minutes: 33)
        #expect(searches == 4)
    }
}
