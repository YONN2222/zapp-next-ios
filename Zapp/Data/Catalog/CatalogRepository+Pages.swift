import Foundation
import OSLog

extension CatalogRepository {
    /// The start page of the last visit, to show something while `loadPage` runs.
    func savedHomeRows() async -> [CatalogRow] {
        let page = channelFilter().isForKids ? CatalogPage.kids : .home
        await restore(page)
        return joinedRows(page)
    }

    /// Rows of the last visit count like those of this one, so a new start of the app asks nobody again.
    private func restore(_ page: CatalogPage) async {
        guard page == .home || page == .kids else { return }
        for source in askedSources {
            let key = PageKey(source: source.broadcaster, page: page)
            guard pages[key] == nil, let stored = await homeRowsStore.load(page, from: source.broadcaster) else { continue }
            // Another load may have finished while the file was read
            if pages[key] == nil { pages[key] = stored }
        }
    }

    /// `onPart` gets the rows known so far whenever another source has answered. `isForced` also asks for rows that are still fresh.
    func loadPage(_ page: CatalogPage, isForced: Bool = false, onPart: ([CatalogRow]) -> Void = { _ in }) async throws -> [CatalogRow] {
        let page = channelFilter().isForKids ? .kids : page
        await restore(page)
        let groups = page == .home ? homeGroups() : nil
        let outdated = askedSources.filter { source in
            guard !isForced, let known = pages[PageKey(source: source.broadcaster, page: page)] else { return true }
            return !isFresh(known.loadedAt, for: pageLifetime) || !known.contains(groups)
        }
        try await loadFromEach(outdated) { source in
            if let groups { try await source.loadHome(groups) } else { try await source.loadPage(page) }
        } onSuccess: { source, rows in
            // No broadcaster has an empty page, so this is a fault that must not replace good rows
            guard rows.contains(where: { !$0.items.isEmpty }) else {
                logger.error("\(source.rawValue) delivered no items for \(page.rawValue)")
                return
            }
            let stored = StoredRows(rows: rows, loadedAt: now(), groups: groups)
            pages[PageKey(source: source, page: page)] = stored
            if page == .home || page == .kids { await homeRowsStore.save(stored, of: page, from: source) }
            onPart(joinedRows(page))
        }

        let rows = joinedRows(page)
        guard !rows.isEmpty else { throw CatalogError.noSourceAvailable }
        return rows
    }

    /// The next items from all sources of a row. A source that fails keeps its page for the next attempt.
    func loadMore(of row: CatalogRow) async throws -> CatalogRow {
        var pages: [CatalogItemPage] = []
        var remaining: [CatalogRowPage] = []
        var firstError: (any Error)?
        for page in row.nextPages where channelFilter().asks(page.source) {
            guard let source = sources.first(where: { $0.broadcaster == page.source }) else { continue }
            do {
                let loaded = try await awayFromMainActor { try await source.loadRowPage(page.address) }
                pages.append(CatalogItemPage(items: channelFilter().visible(loaded.items, in: row)))
                if let next = loaded.nextPage, next != page.address { remaining.append(CatalogRowPage(source: page.source, address: next)) }
            } catch {
                try Task.checkCancellation()
                logger.error("\(page.source.rawValue) failed: \(String(describing: error))")
                firstError = firstError ?? error
                remaining.append(page)
            }
        }
        if pages.isEmpty, let firstError { throw firstError }

        var row = row
        row.items = joiner.appending(pages, to: row.items)
        row.nextPages = remaining
        return row
    }

    /// Only looked up if it makes a difference.
    func country(for rows: [CatalogRow]) async -> String? {
        rows.contains { $0.items.contains { $0.countryLimit != nil } } ? await currentCountry() : nil
    }

    /// The rows of all pages that are loaded anyway.
    func loadedRows() async -> [CatalogRow] {
        var rows: [CatalogRow] = []
        let pages: [CatalogPage] = channelFilter().isForKids ? [.kids] : [.home, .series, .films, .documentaries]
        for page in pages {
            await restore(page)
            rows += joinedRows(page)
        }
        return rows
    }

    private func joinedRows(_ page: CatalogPage) -> [CatalogRow] {
        joiner.join(askedSources.map { source in
            channelFilter().visible(pages[PageKey(source: source.broadcaster, page: page)]?.rows ?? [])
        })
    }
}
