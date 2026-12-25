import Combine
import Foundation
import OSLog

/// Searches the list of MediathekView, which knows every video of all channels.
@MainActor
final class MediathekSearchModel: ObservableObject {
    struct Request: Equatable {
        var query: String
        var limits: SearchLimits
        var order: SortOrder
        /// Channels that are switched off in the settings.
        var channelFilter = ChannelFilter()
    }

    typealias Load = (MediathekQueryRequest) async throws -> MediathekAnswer.MediathekResult

    nonisolated static let pageSize = 30
    static let askServer: Load = { request in try await MediathekAPI.shared.search(request: request).result.withOurNames }

    @Published var query = "" {
        didSet {
            // The next search starts with the standard filter again
            if request.query.isEmpty && !oldValue.isEmpty { limits.restoreStandard() }
        }
    }
    @Published var limits = ActiveLimits()
    @Published var order = SortOrder.newest
    @Published var channelFilter = ChannelFilter()
    @Published private(set) var shows: [MediathekShow] = []
    @Published private(set) var totalCount: Int?
    @Published private(set) var isLoading = false
    @Published private(set) var hasFailed = false
    /// Where the next page starts, nil after the last one.
    @Published private(set) var nextOffset: Int?
    @Published private(set) var hasMoreFailed = false

    private let load: Load
    /// The request the shows belong to.
    private var loadedRequest: Request?

    init(load: Load? = nil) {
        self.load = load ?? Self.askServer
    }

    var request: Request {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return Request(query: query, limits: limits.current, order: order, channelFilter: channelFilter)
    }

    /// Every channel that could be asked is switched off.
    var hasNoChannels: Bool { Self.apiRequest(request, offset: 0) == nil }

    var ownRowSearch: OwnRow.Search {
        OwnRow.Search(query: request.query, limits: request.limits, order: order)
    }

    /// Runs for every change of the request, the one before is cancelled. Also runs when the page comes back.
    /// Without a text it is the list of everything.
    func search() async {
        let wanted = request
        if wanted == loadedRequest && !hasFailed { return }
        loadedRequest = nil
        shows = []
        totalCount = nil
        nextOffset = nil
        hasFailed = false
        hasMoreFailed = false
        let first = Self.apiRequest(wanted, offset: 0)
        isLoading = first != nil
        guard let first else { return }

        do {
            // Waits until the user pauses typing
            try await Task.sleep(for: .milliseconds(400))
            let result = try await load(first)
            guard wanted == request else { return }
            loadedRequest = wanted
            totalCount = result.queryInfo.totalResults
            append(result, of: wanted, offset: 0)
        } catch {
            // Another search has taken over
            if Task.isCancelled || wanted != request { return }
            log(error)
            hasFailed = true
        }
        isLoading = false
    }

    /// Asks again and keeps the old results until the new ones are there.
    func refresh() async {
        guard let request = loadedRequest, let query = Self.apiRequest(request, offset: 0),
              let result = try? await load(query), request == loadedRequest else { return }
        shows = []
        totalCount = result.queryInfo.totalResults
        append(result, of: request, offset: 0)
    }

    func loadMore() async {
        guard let loadedRequest, let offset = nextOffset,
              let next = Self.apiRequest(loadedRequest, offset: offset) else { return }
        hasMoreFailed = false
        do {
            let result = try await load(next)
            guard loadedRequest == self.loadedRequest, offset == nextOffset else { return }
            append(result, of: loadedRequest, offset: offset)
        } catch {
            if Task.isCancelled { return }
            log(error)
            hasMoreFailed = true
        }
    }

    private func append(_ result: MediathekAnswer.MediathekResult, of request: Request, offset: Int) {
        // New videos move the pages, so one can come twice
        let known = Set(shows.map(\.id))
        shows += result.results.filter { !known.contains($0.id) && request.channelFilter.shows(channelNamed: $0.channel) }
        nextOffset = result.results.count < Self.pageSize ? nil : offset + result.results.count
    }

    /// Nil if no channel is left, without one the server would search all of them.
    static func apiRequest(_ request: Request, offset: Int, size: Int = pageSize) -> MediathekQueryRequest? {
        let chosen = request.limits.sources.sorted().compactMap(MediathekChannel.init)
        let channels = (chosen.isEmpty ? MediathekChannel.allCases : chosen)
            .filter { request.channelFilter.shows(channelNamed: $0.rawValue) }
        guard !channels.isEmpty else { return nil }

        var query = MediathekQueryRequest.search(
            query: request.query,
            channels: channels,
            minDurationSeconds: request.limits.minSeconds > 0 ? request.limits.minSeconds : nil,
            maxDurationSeconds: request.limits.maxSeconds > 0 ? request.limits.maxSeconds : nil,
            offset: offset,
            size: size
        )
        switch request.order {
        // Without a field the server orders by relevance
        case .relevance: query.sortBy = nil
        case .newest: break
        case .shortest, .longest:
            query.sortBy = "duration"
            query.sortOrder = request.order == .shortest ? "asc" : "desc"
        }
        return query
    }

    private func log(_ error: any Error) {
        Logger(subsystem: "com.yonn2222.Zapp", category: "MediathekSearchModel")
            .error("Search failed: \(String(describing: error))")
    }
}
