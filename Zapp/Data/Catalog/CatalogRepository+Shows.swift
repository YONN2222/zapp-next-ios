import Foundation

extension CatalogRepository {
    /// The seasons with everything that has been loaded of them so far.
    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        if var cached = series[item.libraryId], isFresh(cached) {
            cached.value.item = cached.value.item.completed(by: item)
            series[item.libraryId] = cached
            return cached.value
        }
        let source = try source(of: item)
        var details = try await awayFromMainActor { try await source.loadSeries(item) }
        details.item = details.item.completed(by: series[item.libraryId]?.value.item ?? item).completed(by: item)
        let country = await country(for: details.seasons.flatMap(\.episodes))
        for index in details.seasons.indices {
            details.seasons[index].setSeries(details.item)
            details.seasons[index].markBlocked(in: country)
        }
        details.seasons = ascending(details.seasons.filter { !$0.episodes.isEmpty || $0.nextPage != nil })
        series[item.libraryId] = Cached(value: details, loadedAt: now())
        return details
    }

    /// Loads the next page of a season and returns the series with it.
    func loadMoreEpisodes(of item: CatalogItem, seasonIndex: Int) async throws -> SeriesDetails {
        // An outdated list is still the one on the screen, a new one would lose the pages loaded so far
        let known = if let cached = series[item.libraryId] { cached.value } else { try await loadSeries(item) }
        guard known.seasons.indices.contains(seasonIndex),
              let page = known.seasons[seasonIndex].nextPage else { return known }

        let source = try source(of: item)
        var loaded = try await awayFromMainActor { try await source.loadEpisodes(of: item, page: page) }
        // The same page again would load forever
        if loaded.nextPage == page { loaded.nextPage = nil }
        loaded.episodes.markBlocked(in: await country(for: loaded.episodes))

        // While it was loading, another request may have added this page or loaded the series again
        guard var cached = series[item.libraryId],
              let index = cached.value.seasons.firstIndex(where: {
                  $0.title == known.seasons[seasonIndex].title && $0.nextPage == page
              }) else {
            return series[item.libraryId]?.value ?? known
        }
        cached.value.seasons[index].append(loaded)
        series[item.libraryId] = cached
        return cached.value
    }

    /// The country is only asked for if it makes a difference.
    private func country(for episodes: [Episode]) async -> String? {
        episodes.contains { $0.item.countryLimit != nil } ? await currentCountry() : nil
    }

    /// By the number in the title. Seasons without a number, like specials, come last and keep their order.
    private func ascending(_ seasons: [Season]) -> [Season] {
        seasons.enumerated()
            .sorted { ($0.element.number ?? .max, $0.offset) < ($1.element.number ?? .max, $1.offset) }
            .map(\.element)
    }

    /// Keeps the answer for a moment, so Play starts faster.
    func loadVideoAhead(_ item: CatalogItem) async throws -> MediathekShow {
        if let known = videosAhead[item.libraryId], isFresh(known, for: videoLifetime) {
            try checkAge(known.value.minimumAge)
            return known.value
        }
        let show = try await loadFromSource(item)
        videosAhead[item.libraryId] = Cached(value: show, loadedAt: now())
        return show
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        do {
            let show = try await loadFromSource(item)
            if !show.downloadQualities.isEmpty { return show }
            return await showFromClassicList([item], after: []) ?? show
        } catch {
            guard let show = await showFromClassicList([item], after: [error]) else { throw error }
            return show
        }
    }

    /// Stream addresses expire. One that was loaded ahead is only used once, so the next attempt gets a new one.
    func loadFromSource(_ item: CatalogItem) async throws -> MediathekShow {
        try checkAge(item.minimumAge)
        if let ahead = videosAhead.removeValue(forKey: item.libraryId), isFresh(ahead, for: videoLifetime) {
            try checkAge(ahead.value.minimumAge)
            return ahead.value
        }
        let source = try source(of: item)
        var show = try await awayFromMainActor { try await source.loadVideo(item) }
        // Lists do not always name the age
        show.minimumAge = [item.minimumAge, show.minimumAge].compactMap { $0 }.max()
        try checkAge(show.minimumAge)
        return await completed(show, by: item)
    }

    /// With what only the item of the catalog knows.
    func completed(_ show: MediathekShow, by item: CatalogItem) async -> MediathekShow {
        var show = show
        show.minimumAge = show.minimumAge ?? item.minimumAge
        show.id = item.libraryId
        show.imageUrl = (item.landscapeImageUrl ?? item.portraitImageUrl)?.absoluteString ?? show.imageUrl
        show.detailsUrl = item.detailsUrl?.absoluteString
        show.availableUntil = item.availableUntil
        show.seriesId = item.seriesId
        show.seasonTitle = item.seasonTitle
        show.episodeNumber = item.episodeNumber
        show.genre = await genre(of: item)
        return show
    }

    /// A kids profile refuses what is above its age, wherever it comes from.
    func checkAge(_ minimumAge: Int?) throws {
        if channelFilter().isForKids && !KidsRule.isYoungEnough(minimumAge) { throw CatalogError.noSourceAvailable }
    }

    /// The rows know the series, not its episodes.
    private func genre(of item: CatalogItem) async -> String? {
        var shown = item
        if let seriesId = item.seriesId, let (source, id) = CatalogItem.parse(libraryId: seriesId) {
            shown = CatalogItem(id: id, source: source, kind: .series, title: series[seriesId]?.value.item.title ?? "")
        }
        return RowGroups.genre(of: shown, in: await loadedRows())
    }
}
