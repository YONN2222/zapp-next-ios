import Combine
import Foundation
import OSLog

/// Starts videos from every screen: loads the current stream address and opens the player.
@MainActor
final class PlaybackStarter: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var error: (any Error)?

    private let catalog: CatalogRepository
    private let player = VideoPlayerManager.shared
    private var task: Task<Void, Never>?
    private var nextEpisodeTask: Task<Void, Never>?

    init(catalog: CatalogRepository) {
        self.catalog = catalog
    }

    /// Plays a video, or the next episode of a series.
    func play(_ item: CatalogItem) {
        start(at: item.source) {
            let video = try await self.video(for: item)
            return PlayableVideo(source: try await self.load([video], choice: SourceChoice()), offers: [video])
        }
    }

    /// Plays a video that several broadcasters offer. The progress goes on wherever it was watched before.
    func play(_ offers: [CatalogItem], choice: SourceChoice) {
        start(at: offers.first?.source) { PlayableVideo(source: try await self.load(offers, choice: choice), offers: offers, choice: choice) }
    }

    /// Plays a show of the library or the classic search. The addresses of catalog shows expire,
    /// so they are loaded again.
    func play(_ show: MediathekShow) {
        if let item = show.catalogItem {
            play(item)
        } else {
            start { PlayableVideo(source: .show(show, file: self.download(of: show.id)?.localVideoURL)) }
        }
    }

    func play(_ channel: Channel) {
        start { PlayableVideo(source: .live(channel)) }
    }

    /// The show with addresses that still work. Those of catalog shows expire.
    func loadShow(_ show: MediathekShow) async throws -> MediathekShow {
        guard let item = show.catalogItem else { return show }
        return try await catalog.loadVideo(item)
    }

    func loadShow(of item: CatalogItem) async throws -> MediathekShow {
        try await catalog.loadVideo(item)
    }

    /// The item itself, or the episode to watch next for a series.
    func video(for item: CatalogItem) async throws -> CatalogItem {
        guard item.kind == .series else { return item }

        let startedShows = MediathekRepository.shared.startedShows
        let start = try await catalog.loadStart(of: item, startedShows: startedShows)
        guard let episode = start.nextEpisode else {
            throw start.error ?? CatalogError.noEpisodes
        }
        return episode.item
    }

    /// The finished download of a show, if its file is still complete.
    func download(of showId: String) -> PersistedMediathekShow? {
        MediathekRepository.shared.downloads.first { $0.isSameVideo(asOneOf: [showId]) && $0.isPlayable }
    }

    func dismissError() {
        error = nil
    }

    /// Closes the player. Whatever is still loading must not open it again.
    func stop() {
        task?.cancel()
        nextEpisodeTask?.cancel()
        isLoading = false
        player.close()
        PlayerPresenter.shared.dismiss()
    }

    /// The download, or the best answer of everybody who offers the video.
    private func load(_ offers: [CatalogItem], choice: SourceChoice) async throws -> PlaybackSource {
        let ids = offers.map(\.libraryId)
        if let download = ids.lazy.compactMap({ self.download(of: $0) }).first {
            try catalog.checkAge(download.show.minimumAge)
            MediathekRepository.shared.takeOverProgress(of: ids, for: download.show)
            return .show(download.show, file: download.localVideoURL)
        }
        guard let show = try await catalog.loadShows(offers, choice: choice).first else { throw CatalogError.noSourceAvailable }
        if offers[0].kind == .live {
            return .live(Channel(id: show.id, name: offers[0].title, stream_url: show.url_hls ?? show.url_video))
        }
        try Task.checkCancellation()
        MediathekRepository.shared.takeOverProgress(of: ids, for: show)
        return .show(show)
    }

    /// Replaces a request that is still running. An open video plays on until the new one is known.
    private func start(at source: Broadcaster? = nil, _ findVideo: @escaping () async throws -> PlayableVideo) {
        task?.cancel()
        error = nil
        isLoading = true
        task = Task {
            do {
                let video = try await findVideo()
                try Task.checkCancellation()
                open(video)
            } catch {
                // A newer request has replaced this one and shows its own state
                if Task.isCancelled { return }
                let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "PlaybackStarter")
                logger.error("Could not start playback: \(String(describing: error))")
                let isRefused = (error as? HTTPClient.StatusError)?.statusCode == 429
                self.error = isRefused ? source.map(CatalogError.resting) ?? error : error
            }
            isLoading = false
        }
    }

    private func open(_ video: PlayableVideo) {
        player.open(video.source)
        PlayerPresenter.shared.show(self)

        nextEpisodeTask?.cancel()
        guard let show = video.source.show, let item = show.catalogItem else { return }
        let replacement = Replacement(playing: show.id, offers: video.offers, choice: video.choice, catalog: catalog)
        player.replacement = replacement

        nextEpisodeTask = Task { [weak self, catalog] in
            // Without a next episode the button stays away, whatever the reason
            guard let found = try? await catalog.loadSurroundings(of: item), !Task.isCancelled else { return }
            replacement.add(found.offers)
            if let next = found.next { self?.offer(next, choice: found.choice) }
        }
    }

    private func offer(_ episode: UnitedEpisode, choice: SourceChoice) {
        let offers = episode.offers.map(\.item)
        player.nextEpisode = NextEpisode(
            episode: episode.shown,
            prepare: { [weak self] in Task { await self?.prepare(offers, choice: choice) } },
            play: { [weak self] in self?.play(offers, choice: choice) }
        )
    }

    /// The repository keeps the addresses for a few minutes.
    private func prepare(_ offers: [CatalogItem], choice: SourceChoice) async {
        if offers.contains(where: { download(of: $0.libraryId) != nil }) { return }
        _ = try? await catalog.loadShows(offers, choice: choice, isAhead: true)
    }
}

/// A video with everybody who offers it.
private struct PlayableVideo {
    let source: PlaybackSource
    var offers: [CatalogItem] = []
    var choice = SourceChoice()
}
