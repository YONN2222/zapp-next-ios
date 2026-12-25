import Foundation
import OSLog

extension CatalogRepository {
    private static let classicListLifetime: TimeInterval = 24 * 3600

    /// The second way to a video: its file from the list of the classic search. Only when no broadcaster gives something
    /// that can be stored. `errors` are what they have answered.
    func showFromClassicList(_ offers: [CatalogItem], after errors: [any Error]) async -> MediathekShow? {
        guard let searchClassicList, let item = offers.first, await mayUseClassicList(offers, after: errors) else { return nil }
        let seriesTitle = item.seriesId.flatMap { series[$0]?.value.item.title } ?? item.subtitle
        guard let request = ClassicListMatch.request(for: offers, seriesTitle: seriesTitle) else { return nil }

        let key = offers.map(\.libraryId).joined(separator: " ")
        let found: MediathekShow?
        if let known = classicListAnswers[key], isFresh(known, for: Self.classicListLifetime) {
            found = known.value
        } else {
            do {
                let shows = try await withTimeout(timeout) { try await searchClassicList(request) }
                found = ClassicListMatch.best(for: offers, seriesTitle: seriesTitle, in: shows)
                classicListAnswers[key] = Cached(value: found, loadedAt: now())
            } catch {
                logger.error("No answer from the classic list: \(String(describing: error))")
                return nil
            }
        }
        guard let found else { return nil }
        let show = MediathekShow(
            id: item.libraryId, topic: item.subtitle ?? item.title, title: item.title, description: item.description ?? found.description,
            channel: item.channel ?? found.channel, timestamp: found.timestamp, size: found.size, duration: item.durationSeconds,
            filmlisteTimestamp: 0, url_website: found.url_website, url_video: found.url_video,
            url_video_low: found.url_video_low, url_video_hd: found.url_video_hd
        )
        return await completed(show, by: item)
    }

    /// A kids profile never gets there. Blocks by country and a server that wants a rest are respected.
    private func mayUseClassicList(_ offers: [CatalogItem], after errors: [any Error]) async -> Bool {
        if channelFilter().isForKids || Task.isCancelled { return false }
        let isRefused = errors.contains { error in
            switch error {
            case VideoBlockedError.region, CatalogError.resting, is CancellationError, URLError.cancelled: true
            case let error as HTTPClient.StatusError: [429, 451].contains(error.statusCode)
            default: false
            }
        }
        if isRefused { return false }
        let limits = offers.compactMap(\.countryLimit)
        guard !limits.isEmpty else { return true }
        // Nobody has said whether it is blocked here
        guard let country = await currentCountry() else { return false }
        return !limits.contains { $0.blocks(country) }
    }
}
