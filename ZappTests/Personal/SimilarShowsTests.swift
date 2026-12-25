import Foundation
import Testing
@testable import Zapp

struct SimilarShowsTests {
    private func item(_ title: String, _ source: Broadcaster = .ard) -> CatalogItem {
        CatalogItem(id: title, source: source, kind: .series, title: title)
    }

    private func known(_ item: CatalogItem) -> ShowKeys {
        var keys = ShowKeys()
        _ = keys.insert(item)
        return keys
    }

    private var rows: [CatalogRow] {
        [
            CatalogRow(id: "top_series", title: "", items: [item("Tatort"), item("Hit")]),
            CatalogRow(id: "crime", title: "", items: [item("Tatort"), item("A"), item("B"), item("C")])
        ]
    }

    @Test func recommendationsOfTheSourceComeFirstAndNothingTwice() {
        let chosen = SimilarShows.choose(
            recommended: [item("R", .arte), item("tatort", .arte), item("a", .arte)],
            genre: RowGroups.genre(of: item("Tatort"), in: rows), rows: rows, leavingOut: known(item("Tatort")), minimum: 3
        )
        #expect(chosen.map(\.title) == ["R", "a", "B", "C"])
    }

    @Test func tooFewAreLeftOutAndRowsWithoutGenreDoNotCount() {
        #expect(SimilarShows.choose(recommended: [], genre: "crime", rows: rows, leavingOut: known(item("Tatort")), minimum: 5).isEmpty)
        #expect(SimilarShows.choose(recommended: [], genre: "top_series", rows: rows, leavingOut: ShowKeys(), minimum: 1).isEmpty)
        #expect(RowGroups.genre(of: item("Hit"), in: rows) == nil)
    }

    @Test func whatIsBlockedInTheCountryIsNeverRecommended() {
        var french = item("R", .arte)
        french.countryLimit = CountryLimit(allowed: ["FR"])
        var rows = rows
        rows[1].items[1].countryLimit = CountryLimit(excluded: ["DE"])
        func titles(in country: String?) -> [String] {
            SimilarShows.choose(
                recommended: [french], genre: "crime", rows: rows, leavingOut: ShowKeys(), minimum: 1, country: country
            ).map(\.title)
        }

        #expect(titles(in: "DE") == ["Tatort", "B", "C"])
        #expect(titles(in: "FR") == ["R", "Tatort", "A", "B", "C"])
        // Playing still finds out
        #expect(titles(in: nil).count == 5)
    }

    @Test func theReasonIsWhatWasFinishedLast() {
        func show(_ title: String, daysAgo: Double, share: Double?) -> UserShow {
            UserShow(showId: "ard:" + title, title: title, kind: .series, group: nil, date: Date(timeIntervalSinceNow: -daysAgo * 86_400), watchedShare: share)
        }
        let shows = [show("Alt", daysAgo: 9, share: 1), show("Neu", daysAgo: 2, share: 0.97), show("Offen", daysAgo: 1, share: 0.5), show("Gemerkt", daysAgo: 0, share: nil)]
        #expect(SimilarShows.lastFinished(shows)?.title == "Neu")
    }
}
