import Foundation

/// What a series page shows first.
struct SeriesStart {
    var series: SeriesDetails
    var seasonIndex: Int?
    /// Nil if there is nothing to play.
    var nextEpisode: Episode?
    /// Why the episodes of the season could not be loaded. The seasons can still be chosen.
    var error: (any Error)?
}

extension CatalogRepository {
    /// Finds the episode Play starts and loads only the pages that are needed for it.
    /// A started episode is continued. After a finished one the next one follows, except for running shows,
    /// which start with the newest episode.
    func loadStart(of item: CatalogItem, startedShows: [PersistedMediathekShow]) async throws -> SeriesStart {
        var start = SeriesStart(series: try await loadSeries(item))
        do {
            try await findNextEpisode(for: &start, startedShows: startedShows)
        } catch {
            try Task.checkCancellation()
            start.error = error
        }
        return start
    }

    private func findNextEpisode(for start: inout SeriesStart, startedShows: [PersistedMediathekShow]) async throws {
        let item = start.series.item
        guard var firstIndex = start.series.firstSeasonIndex else { return }
        try await openSeason(firstIndex, of: &start)
        if start.series.seasons[firstIndex].isRunning, let last = start.series.lastNumberedSeasonIndex, last > firstIndex {
            firstIndex = last
            try await openSeason(last, of: &start)
        }

        let lastWatched = startedShows
            .filter { $0.show.seriesId == item.libraryId }
            .max { ($0.lastPlayedBackAt ?? .distantPast) < ($1.lastPlayedBackAt ?? .distantPast) }
        let watchedIndex = start.series.seasons.firstIndex { $0.title == lastWatched?.show.seasonTitle }
        guard let lastWatched, let watchedIndex, let watchedItem = lastWatched.show.catalogItem else { return }
        if start.series.seasons[firstIndex].isRunning && lastWatched.isFinished { return }

        try await openSeason(watchedIndex, of: &start)
        if lastWatched.isFinished, let next = try await episode(after: watchedItem) {
            start.series = try await loadSeries(item)
            start.seasonIndex = start.series.seasons.firstIndex { $0.title == next.item.seasonTitle }
            start.nextEpisode = next
            return
        }

        let known = start.series.seasons[watchedIndex].episodes.first { $0.item.libraryId == lastWatched.apiId }
        if let known {
            start.nextEpisode = known
        } else if !lastWatched.isFinished {
            // It can be on a page that is not loaded yet, but the library knows enough to play it
            start.nextEpisode = Episode(item: watchedItem, number: watchedItem.episodeNumber)
        }
    }

    /// The episode that follows in the same series. Nil for films and at the end of a series.
    func episode(after item: CatalogItem) async throws -> Episode? {
        guard let seriesId = item.seriesId, let (source, id) = CatalogItem.parse(libraryId: seriesId) else { return nil }
        let seriesItem = CatalogItem(id: id, source: source, kind: .series, title: "")
        var series = try await loadSeries(seriesItem)
        guard let index = series.seasons.firstIndex(where: { $0.title == item.seasonTitle }) else { return nil }

        var isFound = false
        while true {
            let season = series.seasons[index]
            let position = season.episodes.firstIndex { $0.item.libraryId == item.libraryId }
            isFound = isFound || position != nil
            if season.isRunning {
                // Newest first, so the following one is above. Older pages can be thousands, nobody waits for them.
                return position.flatMap { position in season.episodes[..<position].last { !$0.isBlocked } }
            }
            if let position, let next = season.episodes[(position + 1)...].first(where: { !$0.isBlocked }) {
                return next
            }
            guard let page = season.nextPage else { break }
            series = try await loadMoreEpisodes(of: seriesItem, seasonIndex: index)
            // Nothing new came, asking again would never end
            if series.seasons[index].nextPage == page { break }
        }

        guard isFound else {
            // The broadcaster has removed the episode, the numbers still tell what follows
            return item.episodeNumber.flatMap { watched in
                series.seasons[index].episodes.first { ($0.number ?? 0) > watched }
            }
        }

        let nextIndex = index + 1
        guard series.seasons.indices.contains(nextIndex) else { return nil }
        return try await loadFirstEpisodes(of: series, seasonIndex: nextIndex).seasons[nextIndex].episodes.firstPlayable
    }

    private func openSeason(_ index: Int, of start: inout SeriesStart) async throws {
        start.seasonIndex = index
        start.series = try await loadFirstEpisodes(of: start.series, seasonIndex: index)
        start.nextEpisode = start.series.seasons[index].episodes.firstPlayable ?? start.nextEpisode
    }

    /// Asks for pages until the season has an episode, or until nothing new comes.
    private func loadFirstEpisodes(of series: SeriesDetails, seasonIndex: Int) async throws -> SeriesDetails {
        var series = series
        while series.seasons[seasonIndex].episodes.isEmpty, let page = series.seasons[seasonIndex].nextPage {
            series = try await loadMoreEpisodes(of: series.item, seasonIndex: seasonIndex)
            if series.seasons[seasonIndex].nextPage == page { break }
        }
        return series
    }
}
