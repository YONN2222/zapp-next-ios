import Foundation
import OSLog

extension CatalogRepository {
    /// `onUpdate` gets what is there after a few seconds, and then again with every later answer.
    func search(_ query: String, onUpdate: @escaping ([CatalogItem]) -> Void = { _ in }) async throws -> [CatalogItem] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [] }

        let answers = SearchAnswers(sources: askedBroadcasters, query: trimmedQuery, joiner: joiner, onUpdate: onUpdate)
        let patience = Task {
            try await Task.sleep(for: searchPatience)
            answers.stopWaiting()
        }
        defer { patience.cancel() }
        try await loadFromEach(askedSources) { source in
            try await source.search(trimmedQuery)
        } onSuccess: { source, items in
            answers.add(items.filter { channelFilter().shows($0) }, from: source)
        }
        guard answers.hasAnswer else { throw CatalogError.noSourceAvailable }
        answers.stopWaiting()
        return answers.items
    }

    /// Also finds what the profile does not show.
    func search(_ query: String, at broadcaster: Broadcaster) async throws -> [CatalogItem] {
        guard let source = askedSources.first(where: { $0.broadcaster == broadcaster }) else { return [] }
        return try await withTimeout(timeout) { try await source.search(query) }
    }

    /// What the broadcaster recommends for a show, then others of its genre from the rows that are loaded.
    /// `genre` and `rows` are looked up if the caller does not know them.
    func similarShows(
        to item: CatalogItem,
        genre: String? = nil,
        rows: [CatalogRow]? = nil,
        leavingOut: ShowKeys = ShowKeys(),
        minimum: Int = SimilarShows.minimumOnDetails
    ) async -> [CatalogItem] {
        let recommended = await loadRecommendations(for: item).filter { channelFilter().shows($0) }
        let allRows = await loadedRows()
        let usedRows = rows ?? allRows
        let country = await country(for: usedRows + [CatalogRow(id: "recommended", title: "", items: recommended)])
        return SimilarShows.choose(
            recommended: recommended, genre: genre ?? RowGroups.genre(of: item, in: allRows), rows: usedRows,
            leavingOut: leavingOut.adding([item]), minimum: minimum, country: country
        )
    }

    private func loadRecommendations(for item: CatalogItem) async -> [CatalogItem] {
        guard channelFilter().asks(item.source) else { return [] }
        if let known = await recommendations.items(for: item.libraryId) { return known }
        do {
            let source = try source(of: item)
            let items = try await withTimeout(timeout) { try await source.loadRecommendations(for: item) }
            await recommendations.save(items, for: item.libraryId)
            return items
        } catch {
            logger.error("No recommendations of \(item.source.rawValue): \(String(describing: error))")
            return []
        }
    }
}
