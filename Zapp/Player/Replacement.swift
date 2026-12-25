import Foundation

/// Finds another address for the open video: at the next broadcaster if this one breaks off, or a fresh one.
@MainActor
final class Replacement {
    private var playing: String
    private var offers: [CatalogItem]
    private var tried: Set<String>
    private let choice: SourceChoice
    private let catalog: CatalogRepository

    /// `playing` is the library id of the open video.
    init(playing: String, offers: [CatalogItem], choice: SourceChoice, catalog: CatalogRepository) {
        self.playing = playing
        self.offers = offers
        self.choice = choice
        self.catalog = catalog
        tried = [playing]
    }

    var hasOther: Bool { offers.contains { !tried.contains($0.libraryId) } }

    /// Broadcasters that became known later.
    func add(_ others: [CatalogItem]) {
        offers += others.filter { other in !offers.contains { $0.libraryId == other.libraryId } }
    }

    /// Nil if nobody is left. Every broadcaster is asked once.
    func next() async -> MediathekShow? {
        let untried = offers.filter { !tried.contains($0.libraryId) }
        let shows = (try? await catalog.loadShows(untried, choice: choice)) ?? []
        // Those without an answer are blocked or broken
        tried.formUnion(untried.map(\.libraryId))
        tried.subtract(shows.dropFirst().map(\.id))
        return use(shows.first)
    }

    /// The viewer wants to try it again, so everybody gets another chance.
    func fresh() async -> MediathekShow? {
        tried = []
        return use(try? await catalog.loadShows(offers, choice: choice).first)
    }

    /// The progress belongs to the video, whoever plays it.
    private func use(_ show: MediathekShow?) -> MediathekShow? {
        guard let show, !Task.isCancelled else { return nil }
        if show.id != playing {
            MediathekRepository.shared.takeOverProgress(of: [playing], for: show)
        }
        playing = show.id
        tried.insert(show.id)
        return show
    }
}
