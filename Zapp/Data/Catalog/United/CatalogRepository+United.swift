import Foundation

extension CatalogRepository {
    /// The same film or series at the other broadcasters, as far as titles tell.
    func offers(like item: CatalogItem) async -> [CatalogItem] {
        await withTaskGroup(of: (Int, [CatalogItem]).self) { group in
            for (index, broadcaster) in askedBroadcasters.enumerated() where broadcaster != item.source {
                group.addTask { (index, await self.offers(like: item, at: broadcaster)) }
            }
            var offers: [(Int, [CatalogItem])] = []
            for await answer in group { offers.append(answer) }
            return offers.sorted { $0.0 < $1.0 }.flatMap(\.1).filter { $0.isSameShow(as: item) && channelFilter().shows($0) }
        }
    }

    /// Not filtered, because all profiles share the stored answers.
    private func offers(like item: CatalogItem, at broadcaster: Broadcaster) async -> [CatalogItem] {
        let key = "\(broadcaster.rawValue):\(item.kind.rawValue):\(item.comparedTitle)"
        if let known = await offerCache.items(for: key) { return known }
        // A failed request is not remembered and asked again next time
        guard let results = try? await search(item.title, at: broadcaster) else { return [] }
        let offers = results.filter { $0.kind == item.kind && $0.comparedTitle == item.comparedTitle }
        await offerCache.save(offers, for: key)
        return offers
    }

    /// The series together with every broadcaster whose episodes prove that it is the same one.
    func unite(_ series: SeriesDetails) async -> UnitedSeries {
        var offers = [series]
        for item in await self.offers(like: series.item) where !offers.contains(where: { $0.item.source == item.source }) {
            guard let details = try? await loadSeries(item),
                  let opened = try? await openSeasons(of: details, like: series),
                  UnitedSeries.isSame(series, opened) else { continue }
            offers.append(opened)
        }
        return UnitedSeries(offers: offers)
    }

    /// Loads the first page of the seasons that are open in the other series, there is nothing to compare without.
    private func openSeasons(of details: SeriesDetails, like series: SeriesDetails) async throws -> SeriesDetails {
        var details = details
        let openNumbers = series.seasons.filter { !$0.episodes.isEmpty }.map(\.number)
        for index in details.seasons.indices where openNumbers.contains(details.seasons[index].number) {
            if details.seasons[index].episodes.isEmpty {
                details = try await loadMoreEpisodes(of: details.item, seasonIndex: index)
            }
        }
        return details
    }

    /// Asks everybody who offers a video and returns all answers, the one to play first.
    /// `isAhead` keeps the answers for a moment, until the video is played.
    func loadShows(_ offers: [CatalogItem], choice: SourceChoice, isAhead: Bool = false) async throws -> [MediathekShow] {
        let results = await withTaskGroup(of: (Int, Result<MediathekShow, any Error>).self) { group in
            for (index, offer) in offers.enumerated() {
                group.addTask {
                    do {
                        return (index, .success(try await self.loadShow(offer, isAhead: isAhead)))
                    } catch {
                        return (index, .failure(error))
                    }
                }
            }
            var results: [(Int, Result<MediathekShow, any Error>)] = []
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
        try Task.checkCancellation()

        let shows = results.compactMap { try? $0.get() }
        if shows.allSatisfy(\.downloadQualities.isEmpty) {
            let errors = results.compactMap { result in
                if case .failure(let error) = result { error } else { nil }
            }
            if let show = await showFromClassicList(offers, after: errors) { return [show] }
        }
        // Nobody can play it, the first one is the broadcaster the user has opened
        if shows.isEmpty, let first = results.first { return [try first.get()] }
        return choice.sorted(shows)
    }

    /// Nobody waits longer for one broadcaster, the others have the same video.
    private func loadShow(_ offer: CatalogItem, isAhead: Bool) async throws -> MediathekShow {
        try await withTimeout(timeout) { try await isAhead ? self.loadVideoAhead(offer) : self.loadFromSource(offer) }
    }
}
