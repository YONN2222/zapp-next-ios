import Foundation

/// Progress belongs to the episode, whoever it was watched at.
extension UnitedSeries {
    enum NextEpisode: Equatable {
        case episode(season: Int, episode: Int)
        /// The next one is in a season that is not loaded yet.
        case unknown(season: Int)
    }

    /// Continues a started episode, after a finished one the next one follows.
    /// Nil if nothing of this series was watched, or to start with the newest episode of a running show.
    func nextEpisode(startedShows: [PersistedMediathekShow]) -> NextEpisode? {
        let watched = startedShows.compactMap { show in
            position(ofLibraryId: show.apiId).map { (show: show, position: $0) }
        }
        let last = watched.max { ($0.show.lastPlayedBackAt ?? .distantPast) < ($1.show.lastPlayedBackAt ?? .distantPast) }
        guard let last else { return nil }

        let (seasonIndex, episodeIndex) = last.position
        if !last.show.isFinished { return .episode(season: seasonIndex, episode: episodeIndex) }
        if seasons[seasonIndex].isRunning { return nil }

        if let next = seasons[seasonIndex].episodes[(episodeIndex + 1)...].firstIndex(where: { !$0.isBlocked }) {
            return .episode(season: seasonIndex, episode: next)
        }
        if !seasons[seasonIndex].nextPages.isEmpty { return .unknown(season: seasonIndex) }
        guard seasons.indices.contains(seasonIndex + 1) else { return nil }
        let following = seasons[seasonIndex + 1].episodes
        if !following.isEmpty { return .episode(season: seasonIndex + 1, episode: following.firstIndex { !$0.isBlocked } ?? 0) }
        return seasons[seasonIndex + 1].nextPages.isEmpty ? nil : .unknown(season: seasonIndex + 1)
    }
}

/// The entry that was played last of a video with several library ids.
func lastPlayed(of libraryIds: [String], in startedShows: [PersistedMediathekShow]) -> PersistedMediathekShow? {
    startedShows
        .filter { libraryIds.contains($0.apiId) }
        .max { ($0.lastPlayedBackAt ?? .distantPast) < ($1.lastPlayedBackAt ?? .distantPast) }
}
