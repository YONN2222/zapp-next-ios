import BackgroundTasks
import Foundation
import OSLog

/// Looks for new episodes of followed series, when the app is opened and a few times a day in the background.
final class SeriesChecker {
    static let shared = SeriesChecker()
    private static let taskId = "com.yonn2222.Zapp.new-episodes"
    private static let interval: TimeInterval = 4 * 3600

    /// Set when the app starts.
    var catalog: CatalogRepository?
    private var isChecking = false
    private let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "SeriesChecker")

    /// Must happen before the app has finished launching.
    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskId, using: .main) { [weak self] task in
            MainActor.assumeIsolated { self?.run(task) }
        }
    }

    /// The system decides when it really happens.
    func planNextCheck() {
        let store = ProfileStore.shared
        guard store.profiles.contains(where: { !store.session(of: $0).following.series.isEmpty }) else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskId)
        request.earliestBeginDate = Date().addingTimeInterval(Self.interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Not possible everywhere, the app still checks when it is opened
            logger.info("No checks in the background: \(String(describing: error))")
        }
    }

    private func run(_ task: BGTask) {
        planNextCheck()
        let work = Task {
            await checkAll()
            task.setTaskCompleted(success: !Task.isCancelled)
        }
        task.expirationHandler = { work.cancel() }
    }

    func checkAll(now: Date = Date()) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }

        for profile in ProfileStore.shared.profiles {
            let session = ProfileStore.shared.session(of: profile)
            // Nothing of the catalog is asked for in the classic mode
            if session.settings.classicMode { continue }
            let filter = session.settings.channelFilter
            let due = session.following.series.filter { series in
                // A time in the future comes from a wrong clock
                filter.shows(series.item) && !(0..<Self.interval).contains(now.timeIntervalSince(series.checkedAt ?? .distantPast))
            }
            for series in due {
                if Task.isCancelled { return }
                await check(series.id, of: profile, now: now)
            }
        }
    }

    /// The first check only remembers what is there already.
    func check(_ id: String, of profile: Profile, now: Date = Date()) async {
        guard let catalog, let item = store(of: profile).series.first(where: { $0.id == id })?.item else { return }
        let list: (episodes: [Episode], isNewestFirst: Bool)
        do {
            list = try await catalog.loadNewestSeason(of: item)
        } catch {
            logger.error("Could not check \(id): \(String(describing: error))")
            return
        }
        // The user can have changed something in the meantime
        let store = store(of: profile)
        guard var series = store.series.first(where: { $0.id == id }) else { return }

        let newIds = series.update(with: list.episodes.map(\.item.libraryId), isNewestFirst: list.isNewestFirst)
        series.checkedAt = now
        guard !newIds.isEmpty else { return store.save(series) }

        // One notification per series, also if more episodes come during the night
        let stillWaiting = series.waiting.map { $0.until > now ? $0.count : 0 } ?? 0
        series.waiting = FollowedSeries.Waiting(count: stillWaiting + newIds.count, until: NotificationPlan.afterNight(now))
        store.save(series)

        guard await LocalNotifications.shared.isAllowed() else { return }
        let titles = list.episodes.filter { newIds.contains($0.item.libraryId) }.map(\.numberedTitle)
        let notification = NotificationPlan.newEpisodes(of: series, titles: titles, now: now)
        let showsProfile = ProfileStore.shared.profiles.count > 1
        await LocalNotifications.shared.add([notification.request(for: profile, showsProfile: showsProfile, now: now)])
    }

    private func store(of profile: Profile) -> FollowStore {
        ProfileStore.shared.session(of: profile).following
    }
}

extension CatalogRepository {
    private static let maximumPages = 10

    /// The season in which new episodes appear. Of running shows only the first page, it has the newest ones.
    func loadNewestSeason(of item: CatalogItem) async throws -> (episodes: [Episode], isNewestFirst: Bool) {
        var series = try await loadSeries(item)
        guard let index = series.lastNumberedSeasonIndex ?? series.firstSeasonIndex else { return ([], false) }
        for _ in 0..<Self.maximumPages {
            let season = series.seasons[index]
            if season.nextPage == nil || (season.isRunning && !season.episodes.isEmpty) { break }
            series = try await loadMoreEpisodes(of: item, seasonIndex: index)
        }
        return (series.seasons[index].episodes, series.seasons[index].isRunning)
    }
}
