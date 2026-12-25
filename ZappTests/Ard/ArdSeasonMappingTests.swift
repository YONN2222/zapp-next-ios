import Foundation
import Testing
@testable import Zapp

struct ArdSeasonMappingTests {
    private func widgets(of fixture: String) throws -> [ArdWidget] {
        ArdSeasonMapping.seasonWidgets(try ArdTestData.fixture(fixture, as: ArdPage.self))
    }

    private func season(_ number: Int) -> String {
        """
        {"compilationType": "itemsOfSeason", "title": "Staffel \(number)",
         "links": {"self": {"href": "https://api.ardmediathek.de/w?seasonNumber=\(number)"}}}
        """
    }

    @Test func variantListsAreLeftOut() throws {
        let seasoned = try widgets(of: "ard-grouping-seasoned")

        #expect(seasoned.map { $0.title } == ["Staffel 5"])
        #expect(seasoned.first.flatMap(ArdSeasonMapping.seasonNumber) == 5)
        #expect(try widgets(of: "ard-grouping-originalversion").map { $0.title } == ["Staffel 1"])
    }

    @Test func seasonsAreAscending() throws {
        let series = try ArdTestData.decoded(
            "{\"widgets\": [\(season(10)), \(season(2)), \(season(1))]}", as: ArdPage.self
        )

        let titles = ArdSeasonMapping.seasonWidgets(series).map { $0.title }

        #expect(titles == ["Staffel 1", "Staffel 2", "Staffel 10"])
    }

    @Test func episodesHaveNumberAndEnd() throws {
        let teasers = try widgets(of: "ard-grouping-seasoned").first?.teasers?.elements ?? []

        let episodes = ArdSeasonMapping.episodes(teasers)

        #expect(episodes.compactMap { $0.number }.sorted() == [1, 2])
        #expect(episodes.first { $0.number == 1 }?.item.availableUntil == Date(timeIntervalSince1970: 1_820_547_000))
    }

    @Test func episodesKeepTheOrderOfTheList() throws {
        let widget = try ArdTestData.decoded(
            """
            {"teasers": [\(ArdTestData.teaser(id: "b", title: "Bonus B")),
              \(ArdTestData.teaser(id: "2", title: "Folge 2: Zwei")),
              \(ArdTestData.teaser(id: "a", title: "Bonus A"))]}
            """,
            as: ArdWidget.self
        )

        let episodes = ArdSeasonMapping.episodes(widget.teasers?.elements ?? [])

        #expect(episodes.map { $0.item.id } == ["b", "2", "a"])
    }

    @Test(arguments: [
        ("Folge 3: Das große Spiel", "Das große Spiel", 3),
        ("Folge 1 · Der Anfang | Babylon Berlin (S05/E01)", "Der Anfang", 1),
        ("Das Ende (S05/E08)", "Das Ende", 8),
        ("Folge 4", "Folge 4", 4)
    ])
    func titlesDoNotRepeatTheNumber(title: String, shown: String, number: Int) throws {
        let widget = try ArdTestData.decoded("{\"teasers\": [\(ArdTestData.teaser(title: title))]}", as: ArdWidget.self)

        let episode = try #require(ArdSeasonMapping.episodes(widget.teasers?.elements ?? []).first as Episode?)

        #expect(episode.item.title == shown)
        #expect(episode.number == number)
    }

    @Test(arguments: [
        ("Folge 1 · Staffel 5 | Babylon Berlin (S05/E02)", 2),
        ("Folge 3: Das große Spiel", 3),
        ("Teil der Geschichte, Folge 3", nil)
    ] as [(String, Int?)])
    func episodeNumbersComeFromTheTitle(title: String, number: Int?) {
        #expect(ArdSeasonMapping.episodeNumber(title) == number)
    }

    @Test(arguments: [(0, 126, "1"), (1, 126, "2"), (2, 126, nil), (0, 48, nil), (0, 49, "1"), (0, 0, nil)] as [(Int, Int, String?)])
    func nextPageEndsWithTheLastEpisode(page: Int, total: Int, next: String?) throws {
        let pagination = ArdPagination(pageNumber: page, pageSize: 48, totalElements: total)
        let address = URL(string: "https://api.ardmediathek.de/list?pageNumber=\(page)")

        let nextPage = try ArdSeasonMapping.nextPage(after: pagination, of: address)

        #expect(nextPage == next.map { "https://api.ardmediathek.de/list?pageNumber=\($0)" })
    }
}
