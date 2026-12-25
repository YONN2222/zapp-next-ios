import Foundation
import OSLog

/// Joins the catalogs of all broadcasters. A source that fails never breaks the page.
@MainActor
final class CatalogRepository {
    struct PageKey: Hashable {
        let source: Broadcaster
        let page: CatalogPage
    }

    /// The rows of home that are switched on, nil for all.
    let homeGroups: () -> Set<String>?

    struct Cached<Value> {
        var value: Value
        let loadedAt: Date
    }

    let sources: [any CatalogSource]
    let channelFilter: () -> ChannelFilter
    let homeRowsStore: HomeRowsStore
    let offerCache: DailyItemCache
    /// What the broadcasters recommend for a show.
    let recommendations: DailyItemCache
    /// The list of the classic mode, nil if it is not used as a second way to a video.
    let searchClassicList: (@Sendable (MediathekQueryRequest) async throws -> [MediathekShow])?
    let joiner = RowJoiner(groups: .shared)
    let timeout: Duration
    /// How long a search waits for all, before it shows what is there.
    let searchPatience: Duration
    let now: () -> Date
    let currentCountry: @Sendable () async -> String?
    private let cacheLifetime: TimeInterval = 15 * 60
    let videoLifetime: TimeInterval = 5 * 60
    /// Also over a restart, because a broadcaster refuses people who open the app again and again.
    let pageLifetime: TimeInterval = 30 * 60
    let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "CatalogRepository")

    var pages: [PageKey: StoredRows] = [:]
    var series: [String: Cached<SeriesDetails>] = [:]
    var videosAhead: [String: Cached<MediathekShow>] = [:]
    /// Nil for videos that are not in the list.
    var classicListAnswers: [String: Cached<MediathekShow?>] = [:]

    /// The order of the sources decides the order of the rows.
    init(
        sources: [any CatalogSource],
        homeRowsStore: HomeRowsStore = .standard,
        offerCache: DailyItemCache = .offers,
        channelFilter: @escaping () -> ChannelFilter = { ChannelFilter() },
        homeGroups: @escaping () -> Set<String>? = { nil },
        country: @escaping @Sendable () async -> String? = { await GeoRestrictionService.shared.currentCountryCode() },
        timeout: Duration = .seconds(10),
        searchPatience: Duration = .seconds(3),
        searchClassicList: (@Sendable (MediathekQueryRequest) async throws -> [MediathekShow])? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.sources = sources
        currentCountry = country
        self.homeRowsStore = homeRowsStore
        self.offerCache = offerCache
        recommendations = DailyItemCache(file: homeRowsStore.directory.appending(path: "recommendations.json"), now: { Date() })
        self.channelFilter = channelFilter
        self.homeGroups = homeGroups
        self.timeout = timeout
        self.searchPatience = searchPatience
        self.searchClassicList = searchClassicList
        self.now = now
    }

    /// A Mediathek that is switched off is not asked. What the user saved there can still be opened.
    var askedSources: [any CatalogSource] {
        sources.filter { channelFilter().asks($0.broadcaster) }
    }

    var askedBroadcasters: [Broadcaster] { askedSources.map(\.broadcaster) }

    func source(of item: CatalogItem) throws -> any CatalogSource {
        guard let source = sources.first(where: { $0.broadcaster == item.source }) else {
            throw CatalogError.noSourceAvailable
        }
        return source
    }

    /// A time in the future comes from a wrong clock and is not fresh.
    func isFresh<Value>(_ cached: Cached<Value>?, for lifetime: TimeInterval? = nil) -> Bool {
        cached.map { isFresh($0.loadedAt, for: lifetime ?? cacheLifetime) } ?? false
    }

    func isFresh(_ loadedAt: Date, for lifetime: TimeInterval) -> Bool {
        (0..<lifetime).contains(now().timeIntervalSince(loadedAt))
    }

    /// Asks the sources at the same time. `onSuccess` gets every answer as soon as it is there,
    /// but nothing for sources that failed or were too slow.
    func loadFromEach<Value: Sendable>(
        _ sources: [any CatalogSource],
        load: @escaping @Sendable (any CatalogSource) async throws -> Value,
        onSuccess: (Broadcaster, Value) async -> Void
    ) async throws {
        let timeout = timeout

        await withTaskGroup(of: (Broadcaster, Result<Value, any Error>).self) { group in
            for source in sources {
                group.addTask {
                    do {
                        return (source.broadcaster, .success(try await withTimeout(timeout) { try await load(source) }))
                    } catch {
                        return (source.broadcaster, .failure(error))
                    }
                }
            }
            for await (source, result) in group {
                switch result {
                case .success(let value):
                    await onSuccess(source, value)
                case .failure(let error):
                    logger.error("\(source.rawValue) failed: \(String(describing: error))")
                }
            }
        }

        // When the caller gave up, every source reports an error that says nothing about the source
        try Task.checkCancellation()
    }
}

/// The sources read large answers, which would make scrolling stutter on the main actor.
@concurrent
nonisolated func awayFromMainActor<Value: Sendable>(
    _ load: @Sendable () async throws -> Value
) async throws -> Value {
    try await load()
}

@concurrent
nonisolated func withTimeout<Value: Sendable>(
    _ timeout: Duration,
    operation: @escaping @Sendable () async throws -> Value
) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: timeout)
            throw URLError(.timedOut)
        }
        defer { group.cancelAll() }
        guard let value = try await group.next() else { throw CancellationError() }
        return value
    }
}
