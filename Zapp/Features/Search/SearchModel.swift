import Combine
import Foundation
import OSLog

enum SearchFilter: String, Codable, CaseIterable {
    case all, series, films, videos

    /// No broadcaster marks films, so every long video counts as one.
    private static let filmSeconds = 60 * 60

    func contains(_ item: CatalogItem) -> Bool {
        let isFilm = item.kind == .video && (item.durationSeconds ?? 0) >= Self.filmSeconds
        return switch self {
        case .all: true
        case .series: item.kind == .series
        case .films: isFilm
        case .videos: item.kind == .video && !isFilm
        }
    }
}

extension [CatalogItem] {
    /// What the search shows of its results. Sorted by length, entries without a known one come last.
    /// The catalog knows no dates, so `newest` keeps the order of the sources.
    func matching(_ tab: SearchFilter, _ limits: SearchLimits, order: SortOrder) -> [CatalogItem] {
        let found = filter { tab.contains($0) && limits.contains($0) }
        guard order == .shortest || order == .longest else { return found }
        func rank(_ item: CatalogItem) -> Int {
            item.durationSeconds.map { order == .shortest ? $0 : -$0 } ?? .max
        }
        return found.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}

@MainActor
final class SearchModel: ObservableObject {
    struct Request: Equatable {
        let query: String
        /// Other channels have other results.
        let channelFilter: ChannelFilter
    }

    @Published var query = "" {
        didSet {
            // The next search starts with the standard filter again
            if trimmedQuery.isEmpty && !oldValue.isEmpty { limits.restoreStandard() }
        }
    }
    @Published var filter = SearchFilter.all
    @Published var limits = ActiveLimits()
    @Published var order = SortOrder.relevance
    @Published var channelFilter = ChannelFilter()
    @Published private(set) var results: [CatalogItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasFailed = false
    /// The query the results belong to.
    @Published private(set) var searchedQuery = ""

    private let catalog: CatalogRepository
    private var searchedFilter = ChannelFilter()
    /// Goes on when a result is opened, so late answers are there when the page comes back.
    private var running: Task<Void, Never>?

    init(catalog: CatalogRepository) {
        self.catalog = catalog
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var request: Request { Request(query: trimmedQuery, channelFilter: channelFilter) }

    var items: [CatalogItem] {
        results.matching(filter, limits.current, order: order)
    }

    var ownRowSearch: OwnRow.Search {
        OwnRow.Search(query: searchedQuery, limits: limits.current, order: order, tab: filter)
    }

    /// Asks again and keeps the old results until the new ones are there.
    func refresh() async {
        let wanted = searchedQuery
        guard !wanted.isEmpty, let found = try? await catalog.search(wanted), wanted == trimmedQuery, wanted == searchedQuery else { return }
        results = found
    }

    /// Runs for every change of the request and ends the one before. Also runs when the page comes back.
    func search() async {
        let wanted = trimmedQuery
        let filter = channelFilter
        if wanted == searchedQuery && filter == searchedFilter && !hasFailed { return }
        running?.cancel()
        hasFailed = false
        results = []
        searchedQuery = ""
        guard !wanted.isEmpty else {
            isLoading = false
            return
        }

        isLoading = true
        let search = Task { await ask(wanted, filter) }
        running = search
        await search.value
    }

    private func ask(_ wanted: String, _ filter: ChannelFilter) async {
        do {
            // Waits until the user pauses typing
            try await Task.sleep(for: .milliseconds(400))
            let show = { [weak self] (found: [CatalogItem]) in
                guard let self, wanted == trimmedQuery, filter == channelFilter else { return }
                results = found
                searchedQuery = wanted
                searchedFilter = filter
                isLoading = false
            }
            show(try await catalog.search(wanted, onUpdate: show))
            return
        } catch {
            // Another search has taken over
            if Task.isCancelled || wanted != trimmedQuery || filter != channelFilter { return }
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "SearchModel")
            logger.error("Search failed: \(String(describing: error))")
            hasFailed = true
        }
        isLoading = false
    }
}
