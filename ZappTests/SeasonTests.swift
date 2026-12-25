import Foundation
import Testing
@testable import Zapp

struct SeasonTests {
    private func episode(_ id: String, _ number: Int? = nil, day: Int? = nil) -> Episode {
        let item = CatalogItem(id: id, source: .ard, kind: .video, title: id)
        let date = day.map { Date(timeIntervalSince1970: Double($0) * 86_400) }
        return Episode(item: item, number: number, publishedAt: date)
    }

    private func ids(_ season: Season) -> [String] {
        season.episodes.map(\.item.id)
    }

    @Test func numberedEpisodesAreAscendingWithExtrasAtTheEnd() {
        let page = EpisodePage(episodes: [episode("extra", day: 1), episode("b", 2, day: 9), episode("a", 1, day: 8)])

        #expect(ids(Season(title: "Staffel 1", page: page)) == ["a", "b", "extra"])
    }

    @Test func listsWithoutNumbersShowTheNewestFirst() {
        let page = EpisodePage(episodes: [episode("old", day: 1), episode("new", day: 3), episode("middle", day: 2)])

        #expect(ids(Season(title: "Tatort", page: page)) == ["new", "middle", "old"])
    }

    @Test func yearsShowTheNewestFirstEvenWithNumbers() {
        let page = EpisodePage(episodes: [episode("a", 1, day: 1), episode("b", 2, day: 2)])

        #expect(ids(Season(title: "2026", page: page)) == ["b", "a"])
    }

    /// "Sturm der Liebe" is one list with 1000 numbered episodes.
    @Test func longNumberedListsStayNewestFirst() {
        var season = Season(title: "Sturm der Liebe", page: EpisodePage(episodes: [episode("c", 3), episode("b", 2)], nextPage: "2"))
        #expect(season.isRunning)

        season.append(EpisodePage(episodes: [episode("b", 2), episode("a", 1)]))

        #expect(ids(season) == ["c", "b", "a"])
        #expect(season.nextPage == nil)
    }

    @Test(arguments: [("2025", true), ("Staffel 2025", true), ("Berlin 1945", false), ("1922 - Staffel 1", false), ("Staffel 12", false)])
    func onlyATitleThatIsAYearIsAYear(title: String, isYear: Bool) {
        #expect(Season(title: title, firstPage: "1").isYear == isYear)
    }

    @Test(arguments: [("1922 - Staffel 1", 1), ("Staffel 12", 12), ("2026", 2026), ("Specials", nil)] as [(String, Int?)])
    func numberOfTheSeasonComesFromTheTitle(title: String, number: Int?) {
        #expect(Season(title: title, firstPage: "1").number == number)
    }
}
