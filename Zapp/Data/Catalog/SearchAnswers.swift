/// Collects the answers of the broadcasters to one search. What is on the screen keeps its place:
/// the first answers are shown together, a later one is sorted in itself and added at the end.
final class SearchAnswers {
    private let sources: [Broadcaster]
    private let query: String
    private let joiner: RowJoiner
    private let onUpdate: ([CatalogItem]) -> Void
    private var waiting: [Broadcaster: [CatalogItem]] = [:]
    private var showsEveryAnswer = false
    private(set) var hasAnswer = false
    private(set) var items: [CatalogItem] = []

    init(sources: [Broadcaster], query: String, joiner: RowJoiner, onUpdate: @escaping ([CatalogItem]) -> Void) {
        self.sources = sources
        self.query = query
        self.joiner = joiner
        self.onUpdate = onUpdate
    }

    func add(_ found: [CatalogItem], from source: Broadcaster) {
        hasAnswer = true
        waiting[source] = found
        if showsEveryAnswer { show() }
    }

    /// Nobody waits any longer for the slowest one.
    func stopWaiting() {
        showsEveryAnswer = true
        show()
    }

    private func show() {
        let joined = joiner.appending(sources.map { CatalogItemPage(items: waiting[$0] ?? []) }, to: [])
        waiting = [:]
        items = joiner.appending([CatalogItemPage(items: SearchRelevance.sorted(joined, query: query))], to: items)
        // Others can still find something
        if !items.isEmpty { onUpdate(items) }
    }
}
