import Foundation

/// What says which episode of a series this is, whatever broadcaster it comes from.
nonisolated struct EpisodeIdentity {
    static let toleratedSeconds = 60

    /// Name of the season, the same for "Staffel 1" and "Blood - Staffel 1".
    let season: String
    let number: Int?
    /// Nil if the title only repeats the series and the number, like "North and South (1/4)".
    let title: String?
    let seconds: Int?

    init(_ episode: Episode, season: String, seriesTitle: String) {
        self.season = season
        number = episode.number ?? Self.numberInTitle(episode.item.title)
        title = Self.ownTitle(episode.item.title, seriesTitle: seriesTitle)
        seconds = episode.item.durationSeconds
    }

    /// Whether these two episodes show that both series are the same one.
    func proves(_ other: EpisodeIdentity) -> Bool {
        if let title, title == other.title {
            return hasNumber(of: other) || hasLength(of: other)
        }
        return title == nil && other.title == nil && isNumbered(like: other) && hasLength(of: other)
    }

    func isNumbered(like other: EpisodeIdentity) -> Bool {
        season == other.season && hasNumber(of: other)
    }

    func hasTitle(of other: EpisodeIdentity) -> Bool {
        title != nil && title == other.title
    }

    func hasLength(of other: EpisodeIdentity) -> Bool {
        guard let seconds, let otherSeconds = other.seconds else { return false }
        return abs(seconds - otherSeconds) <= Self.toleratedSeconds
    }

    /// Broadcasters count differently, so the same number with another title and length is another episode.
    func contradicts(_ other: EpisodeIdentity) -> Bool {
        guard let title, let otherTitle = other.title else { return false }
        return title != otherTitle && !hasLength(of: other)
    }

    private func hasNumber(of other: EpisodeIdentity) -> Bool {
        number != nil && number == other.number
    }

    /// 1 for "Happy Birthday (1/6)".
    private static func numberInTitle(_ title: String) -> Int? {
        title.firstMatch(of: #/\((\d+)/\d+\)/#).flatMap { Int($0.1) }
    }

    private static func ownTitle(_ title: String, seriesTitle: String) -> String? {
        var own = comparedTitle(title)
        let series = comparedTitle(seriesTitle)
        // "Blood - Staffel 1", but not "Bloodline"
        if own.hasPrefix(series), own.dropFirst(series.count).first?.isLetter != true {
            own.removeFirst(series.count)
        }
        own.replace(#/\(\d+/\d+\)|\(s\d+/e\d+\)|\bstaffel \d+\b|^\W*(folge|episode|teil) \d+\b/#, with: "")
        own = own.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return own.isEmpty ? nil : own
    }
}
