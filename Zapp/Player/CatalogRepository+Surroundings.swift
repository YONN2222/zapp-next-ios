import Foundation

/// What the player wants to know about a video while it plays.
struct VideoSurroundings {
    /// Everybody who offers the video.
    var offers: [CatalogItem] = []
    /// Nil for films and at the end of a series.
    var next: UnitedEpisode?
    var choice = SourceChoice()
}

extension CatalogRepository {
    /// The next episode can come from another broadcaster, some have more than others.
    func loadSurroundings(of item: CatalogItem) async throws -> VideoSurroundings {
        guard let seriesId = item.seriesId, let (source, id) = CatalogItem.parse(libraryId: seriesId) else {
            return VideoSurroundings(offers: [item] + (await offers(like: item)))
        }
        // Loads the pages of the list up to the next one
        let ownNext = try await episode(after: item)
        let series = try await loadSeries(CatalogItem(id: id, source: source, kind: .series, title: ""))
        let united = await unite(series)
        return VideoSurroundings(
            offers: united.offers(of: item),
            next: united.episode(after: item, ownNext: ownNext),
            choice: AppSettings.shared.sourceChoice(for: series.item, choices: ProfileStore.shared.session.sourceChoices)
        )
    }
}

extension UnitedSeries {
    func offers(of item: CatalogItem) -> [CatalogItem] {
        guard let position = position(ofLibraryId: item.libraryId) else { return [item] }
        return seasons[position.season].episodes[position.episode].offers.map(\.item)
    }

    /// `ownNext` is what follows at the broadcaster of the item. It also knows pages that are not loaded at the others.
    func episode(after item: CatalogItem, ownNext: Episode?) -> UnitedEpisode? {
        if let position = position(ofLibraryId: item.libraryId) {
            let season = seasons[position.season]
            // Running shows have the newest one on top
            let index = position.episode + (season.isRunning ? -1 : 1)
            if season.episodes.indices.contains(index) { return season.episodes[index] }
            if ownNext == nil, !season.isRunning, season.nextPages.isEmpty, seasons.indices.contains(position.season + 1) {
                return seasons[position.season + 1].episodes.first
            }
        }
        guard let ownNext else { return nil }
        guard let position = position(ofLibraryId: ownNext.item.libraryId) else { return UnitedEpisode(offers: [ownNext]) }
        return seasons[position.season].episodes[position.episode]
    }
}
