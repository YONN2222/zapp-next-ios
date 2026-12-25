import Combine
import Foundation

/// What a profile has started and downloaded.
@MainActor
final class MediathekRepository: ObservableObject {
    /// The one of the active profile. Never keep it, the profile can change.
    static var shared: MediathekRepository { ProfileStore.shared.session.library }

    /// Last played first. Finished ones stay, so a series knows which episode is next.
    @Published private(set) var startedShows: [PersistedMediathekShow] {
        didSet { storage.saveJSON(startedShows, forKey: startedShowsKey) }
    }
    @Published private(set) var downloads: [PersistedMediathekShow] = []

    let changes: ListChanges
    private let profileId: String
    private let storage: any ListStorage
    private let downloadStore: DownloadStore
    private let startedShowsKey = "continueWatching"
    private let maximumOpenShows = 200
    private let maximumFinishedShows = 500

    init(profileId: String, storage: any ListStorage, downloadStore: DownloadStore) {
        self.profileId = profileId
        self.storage = storage
        changes = ListChanges(SyncList.progress, storage: storage)
        self.downloadStore = downloadStore
        let started: [PersistedMediathekShow] = storage.loadJSON(forKey: startedShowsKey) ?? []
        startedShows = started.filter(\.isPlausible).sorted { ($0.lastPlayedBackAt ?? .distantPast) > ($1.lastPlayedBackAt ?? .distantPast) }
        downloadStore.$downloads
            .map { downloads in downloads.filter { $0.owners?.contains(profileId) == true } }
            .assign(to: &$downloads)
    }

    // MARK: Progress

    /// Started but not finished, last played first.
    var continueWatching: [PersistedMediathekShow] {
        startedShows.filter { !$0.isFinished }
    }

    /// Where to resume, nil for shows that were not started or are finished.
    func playbackPosition(for apiId: String) -> TimeInterval? {
        continueWatching.first { $0.apiId == apiId && $0.playbackPosition > 0 }?.playbackPosition
    }

    func savePlaybackPosition(show: MediathekShow, position: TimeInterval, duration: TimeInterval) {
        let known = startedShows.first { $0.apiId == show.id }
        var started = known ?? PersistedMediathekShow(show: show)
        started.show = show
        // Rows of the home page do not know the series of an episode, its own page did
        started.show.seriesId = show.seriesId ?? known?.show.seriesId
        started.show.seasonTitle = show.seasonTitle ?? known?.show.seasonTitle
        started.show.episodeNumber = show.episodeNumber ?? known?.show.episodeNumber
        started.show.genre = show.genre ?? known?.show.genre
        started.playbackPosition = position
        started.videoDuration = duration
        started.lastPlayedBackAt = Date()
        started.updatedAt = Date()

        let others = startedShows.filter { $0.apiId != show.id }
        change([started] + others)
    }

    /// Marks videos as watched by hand. The last one of the list counts as the one that was watched last.
    func markWatched(_ items: [CatalogItem], now: Date = Date()) {
        let watched = items.enumerated().map { offset, item in
            let known = startedShows.first { $0.apiId == item.libraryId }
            var entry = known ?? PersistedMediathekShow(show: MediathekShow(item: item))
            if entry.videoDuration <= 0 { entry.videoDuration = TimeInterval(max(1, item.durationSeconds ?? 1)) }
            entry.playbackPosition = entry.videoDuration
            entry.lastPlayedBackAt = now.addingTimeInterval(Double(offset) / 1000)
            entry.updatedAt = now
            return entry
        }
        let ids = Set(items.map(\.libraryId))
        change(watched.reversed() + startedShows.filter { !ids.contains($0.apiId) })
    }

    /// Also forgets the position.
    func markUnwatched(_ items: [CatalogItem]) {
        let ids = Set(items.map(\.libraryId))
        change(startedShows.filter { !ids.contains($0.apiId) })
    }

    /// The progress of a backup that is not known yet or newer than the own one.
    func newer(_ others: [BackupProgress]) -> [BackupProgress] {
        others.filter { other in
            guard let known = startedShows.first(where: { $0.apiId == other.show.id }) else { return true }
            return other.playedAt > known.lastPlayedBackAt ?? .distantPast
        }
    }

    func add(_ others: [BackupProgress]) {
        var ids = Set<String>()
        bring(newer(others).filter { ids.insert($0.show.id).inserted })
    }

    /// What other devices have started and forgotten.
    func bring(_ others: [BackupProgress], removing removedIds: Set<String> = []) {
        let added = others.map { other in
            var entry = PersistedMediathekShow(show: other.show)
            entry.playbackPosition = other.position
            entry.videoDuration = other.duration
            entry.lastPlayedBackAt = other.playedAt
            return entry
        }
        let replaced = removedIds.union(added.map(\.apiId))
        let shows = added + startedShows.filter { !replaced.contains($0.apiId) }
        change(shows.sorted { ($0.lastPlayedBackAt ?? .distantPast) > ($1.lastPlayedBackAt ?? .distantPast) })
    }

    /// The only way to change the list. What no longer fits is not deleted, so it stays on the other devices.
    private func change(_ shows: [PersistedMediathekShow]) {
        let kept = withoutOldest(shows)
        let pushedOut = Set(shows.map(\.apiId)).subtracting(kept.map(\.apiId))
        changes.note(from: Self.positions(startedShows.filter { !pushedOut.contains($0.apiId) }), to: Self.positions(kept))
        startedShows = kept
    }

    /// Everything of a started show that can change.
    private static func positions(_ shows: [PersistedMediathekShow]) -> [String: [Double]] {
        shows.keyed(by: \.apiId).mapValues { show in
            [show.playbackPosition, show.videoDuration, show.lastPlayedBackAt?.timeIntervalSince1970 ?? 0]
        }
    }

    /// Watching a whole series must not push the shows out that the user wants to go on with.
    private func withoutOldest(_ shows: [PersistedMediathekShow]) -> [PersistedMediathekShow] {
        let open = shows.filter { !$0.isFinished }.dropFirst(maximumOpenShows)
        let finished = shows.filter(\.isFinished).dropFirst(maximumFinishedShows)
        let old = Set((open + finished).map(\.apiId))
        return shows.filter { !old.contains($0.apiId) }
    }

    /// The same video had other ids at other broadcasters. Its last position moves to the one that plays now.
    func takeOverProgress(of ids: [String], for show: MediathekShow) {
        guard let last = lastPlayed(of: ids, in: startedShows) else { return }
        if last.apiId != show.id {
            savePlaybackPosition(show: show, position: last.playbackPosition, duration: last.videoDuration)
        }
        for id in ids where id != show.id { removeContinueWatching(apiId: id) }
    }

    func removeContinueWatching(apiId: String) {
        change(startedShows.filter { $0.apiId != apiId })
    }

    func deleteAllContinueWatching() {
        change([])
    }

    // MARK: Downloads

    /// Of a video that several broadcasters offer, whichever was loaded.
    func download(of apiIds: [String]) -> PersistedMediathekShow? {
        downloads.first { apiIds.contains($0.apiId) } ?? downloads.first { $0.isSameVideo(asOneOf: apiIds) }
    }

    /// Without internet nobody can be asked who else offers the video, so its download remembers it.
    func rememberOffers(_ ids: [String]) {
        guard let download = download(of: ids) else { return }
        let known = download.offerIds ?? [download.apiId]
        if known.isSuperset(of: ids) { return }
        downloadStore.update(download.apiId) { $0.offerIds = known.union(ids) }
    }

    /// If it is already there or loading, for example for another profile, this one only joins.
    func startDownload(show: MediathekShow, quality: MediathekShow.Quality) {
        guard BuildConfiguration.downloadsEnabled else { return }

        let known = downloadStore.download(show.id)
        if known?.downloadStatus == .paused {
            DownloadManager.shared.resume(show.id)
        } else if known?.downloadStatus.isUnfinished != true && known?.isPlayable != true {
            DownloadManager.shared.startDownload(show: show, quality: quality)
        }
        downloadStore.addOwner(profileId, to: show.id)
        UsageReporter.shared.record(.feature(.downloadStarted))
    }

    /// Also ends a running download. The file stays as long as another profile needs it.
    func deleteDownload(apiId: String) {
        guard let download = downloads.first(where: { $0.apiId == apiId }) else { return }
        if download.owners == [profileId] {
            DownloadManager.shared.deleteDownload(apiId: apiId)
        } else {
            downloadStore.removeOwner(profileId, from: apiId)
        }
    }

    func deleteAllDownloads() {
        downloads.map(\.apiId).forEach(deleteDownload)
    }
}
