import Foundation
import Testing
@testable import Zapp

/// The examples are shared with the Android app, both must come to the same order.
struct ForYouTests {
    private struct Example: Decodable {
        struct Show: Decodable {
            let id: String
            let title: String?
            let kind: CatalogItemKind?
            let group: String
            let share: Double?
            let daysAgo: Double
        }
        struct Item: Decodable {
            let id: String
            let title: String?
            let kind: CatalogItemKind?
        }
        struct Row: Decodable {
            let id: String
            let items: [Item]
        }

        let name: String
        let shows: [Show]
        let rows: [Row]
        let expected: [String]
    }

    private let now = Date(timeIntervalSince1970: 1_798_070_400)

    @Test func sameOrderAsInTheSharedExamples() throws {
        let examples = try JSONDecoder().decode([Example].self, from: Fixture.data("for-you"))
        #expect(examples.count >= 10)

        for example in examples {
            let shows = example.shows.map { show in
                UserShow(
                    showId: show.id, title: show.title ?? show.id, kind: show.kind ?? .series, group: show.group,
                    date: now.addingTimeInterval(-show.daysAgo * 86_400), watchedShare: show.share
                )
            }
            let rows = try example.rows.map { row in
                CatalogRow(id: row.id, title: "", items: try row.items.map { item in
                    let (source, id) = try #require(CatalogItem.parse(libraryId: item.id))
                    return CatalogItem(id: id, source: source, kind: item.kind ?? .series, title: item.title ?? item.id)
                })
            }
            let chosen = ForYou.choose(from: rows, shows: shows, now: now)
            #expect(chosen.map(\.libraryId) == example.expected, "\(example.name)")
        }
    }

    @Test func neverMoreThanTwentyShows() {
        let genres = ["crime", "comedy", "drama", "nature", "history", "travel", "science"]
        let shows = (0..<5).map { UserShow(showId: "srf:\($0)", title: "\($0)", kind: .series, group: "crime", date: now, watchedShare: 1) }
        let rows = genres.map { genre in
            CatalogRow(id: genre, title: "", items: (0..<10).map { CatalogItem(id: "\(genre)\($0)", source: .ard, kind: .series, title: "\(genre)\($0)") })
        }
        #expect(ForYou.choose(from: rows, shows: shows, now: now).count == 20)
    }
}
