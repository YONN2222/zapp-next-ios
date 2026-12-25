import Combine
import Foundation
import OSLog

@MainActor
final class DetailsModel: ObservableObject {
    @Published private(set) var item: CatalogItem
    /// The episodes of everybody who offers the series.
    @Published private(set) var united: UnitedSeries?
    @Published private(set) var nextEpisode: UnitedEpisode?
    @Published private(set) var seasonIndex: Int?
    /// The same film at every broadcaster, this one first.
    @Published private(set) var filmOffers: [CatalogItem]
    @Published private(set) var isLoading = true
    /// The other broadcasters have answered too, or there are none.
    @Published private(set) var hasAskedEverybody = false
    /// Why the page can not be loaded.
    @Published private(set) var error: (any Error)?
    /// Answers of everybody who offers the video of the play button, the first one plays.
    @Published private(set) var shows: [MediathekShow] = []
    /// Why it can not be played.
    @Published private(set) var videoError: (any Error)?
    @Published private(set) var related: [CatalogItem] = []
    /// The last page of episodes could not be loaded, the ones before stay.
    @Published private(set) var episodesFailed = false

    private let catalog: CatalogRepository
    private var hasPickedSeason = false
    private var loadingPages: [UnitedSeason.Page] = []

    init(item: CatalogItem, catalog: CatalogRepository) {
        self.item = item
        self.catalog = catalog
        filmOffers = [item]
    }

    var season: UnitedSeason? {
        guard let united, let seasonIndex, united.seasons.indices.contains(seasonIndex) else { return nil }
        return united.seasons[seasonIndex]
    }

    var video: MediathekShow? { shows.first }

    /// The best version with something to store.
    var downloadableVideo: MediathekShow? { shows.first { !$0.downloadQualities.isEmpty } }

    /// Nothing to store so far, but not all have answered.
    var isDownloadOpen: Bool { downloadableVideo == nil && !hasAskedEverybody && videoError == nil }

    /// The video plays, but nobody has something to store.
    var hasNoDownload: Bool { downloadableVideo == nil && hasAskedEverybody && video != nil }

    /// What the play button starts, at every broadcaster.
    var playOffers: [CatalogItem] { nextEpisode?.offers.map(\.item) ?? filmOffers }

    /// Called when the page appears and when an episode was watched, because that changes the next one.
    func load(startedShows: [PersistedMediathekShow], choice: SourceChoice) async {
        isLoading = true
        error = nil
        do {
            if item.kind == .series {
                try await loadSeries(startedShows: startedShows)
            }
            await loadVideo(choice: choice)
        } catch {
            if isCancelled(error) { return }
            log(error)
            self.error = error
        }
        isLoading = false

        await findOtherBroadcasters(startedShows: startedShows, choice: choice)
        if Task.isCancelled { return }
        hasAskedEverybody = true
        if related.isEmpty { related = await catalog.similarShows(to: item) }
    }

    private func loadSeries(startedShows: [PersistedMediathekShow]) async throws {
        let start = try await catalog.loadStart(of: item, startedShows: startedShows)
        item = start.series.item
        item.seasonCount = start.series.seasonCount
        show([start.series] + (united?.offers.dropFirst() ?? []))
        nextEpisode = start.nextEpisode.map { unitedEpisode(of: $0) }
        if let error = start.error { log(error) }
        episodesFailed = start.error != nil
        if !hasPickedSeason, let index = start.seasonIndex {
            let title = start.series.seasons[index].title
            seasonIndex = united?.seasons.firstIndex { $0.title == title }
        }
    }

    /// The page is already complete without them, so nobody waits for this.
    private func findOtherBroadcasters(startedShows: [PersistedMediathekShow], choice: SourceChoice) async {
        if item.kind == .series {
            guard let main = united?.offers.first else { return }
            let others = await catalog.unite(main).offers.dropFirst()
            guard !others.isEmpty, !Task.isCancelled, let current = united?.offers.first else { return }
            show([current] + others)
            await updateNextEpisode(startedShows: startedShows)
        } else {
            var offers = [item]
            for offer in await catalog.offers(like: item) where !offers.contains(where: { $0.source == offer.source }) {
                offers.append(offer)
            }
            guard offers.count > 1, !Task.isCancelled else { return }
            filmOffers = offers
        }
        await loadVideo(choice: choice)
    }

    /// The last episode can have been watched at another broadcaster.
    private func updateNextEpisode(startedShows: [PersistedMediathekShow]) async {
        nextEpisode = nextEpisode.map { unitedEpisode(of: $0.shown) }
        while let next = united?.nextEpisode(startedShows: startedShows) {
            switch next {
            case .episode(let season, let episode):
                nextEpisode = united?.seasons[season].episodes[episode]
                if !hasPickedSeason { seasonIndex = season }
                return
            case .unknown(let season):
                let pages = united?.seasons[season].nextPages
                do {
                    try await loadPages(ofSeason: season)
                    // Nothing new came, asking again would never end
                    if united?.seasons[season].nextPages == pages { return }
                } catch {
                    if !isCancelled(error) { log(error) }
                    return
                }
            }
        }
    }

    private func unitedEpisode(of episode: Episode) -> UnitedEpisode {
        guard let united, let position = united.position(ofLibraryId: episode.item.libraryId) else {
            return UnitedEpisode(offers: [episode])
        }
        return united.seasons[position.season].episodes[position.episode]
    }

    /// Other broadcasters can add seasons, the chosen one stays.
    private func show(_ offers: [SeriesDetails]) {
        let title = season?.title
        let new = UnitedSeries(offers: offers)
        united = new
        if let title { seasonIndex = new.seasons.firstIndex { $0.title == title } ?? seasonIndex }
    }

    /// Tells before playing whether the video is blocked and whether it can be downloaded.
    func loadVideo(choice: SourceChoice) async {
        if item.kind == .series && nextEpisode == nil { return }
        do {
            shows = try await catalog.loadShows(playOffers, choice: choice, isAhead: true)
            videoError = nil
            if item.kind == .video, let video {
                item.description = video.description ?? item.description
                item.durationSeconds = item.durationSeconds ?? video.duration
            }
        } catch {
            if isCancelled(error) { return }
            log(error)
            shows = []
            videoError = error
        }
    }

    func pickSeason(_ index: Int) {
        hasPickedSeason = true
        episodesFailed = false
        seasonIndex = index
    }

    /// Called when the end of the list comes near.
    func loadMoreEpisodes() async {
        guard let seasonIndex, let pages = season?.nextPages, !pages.isEmpty, pages != loadingPages else { return }
        loadingPages = pages
        defer { loadingPages = [] }
        episodesFailed = false
        do {
            try await loadPages(ofSeason: seasonIndex)
        } catch {
            if isCancelled(error) { return }
            log(error)
            episodesFailed = true
        }
    }

    /// The next page of every broadcaster that has one. If one fails the others still appear.
    private func loadPages(ofSeason index: Int) async throws {
        var failure: (any Error)?
        for page in united?.seasons[index].nextPages ?? [] {
            let loaded: SeriesDetails
            do {
                loaded = try await catalog.loadMoreEpisodes(of: page.series, seasonIndex: page.seasonIndex)
            } catch {
                failure = error
                continue
            }
            guard var offers = united?.offers,
                  let position = offers.firstIndex(where: { $0.item.source == page.series.source }) else { return }
            offers[position].seasons = loaded.seasons
            show(offers)
        }
        if let failure { throw failure }
    }

    /// Leaving the page also ends its requests, that is no fault to show.
    private func isCancelled(_ error: any Error) -> Bool {
        Task.isCancelled || (error as? URLError)?.code == .cancelled
    }

    private func log(_ error: any Error) {
        let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "DetailsModel")
        logger.error("Could not load \(self.item.libraryId): \(String(describing: error))")
    }
}
