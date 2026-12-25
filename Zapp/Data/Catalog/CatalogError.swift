enum CatalogError: Error, Equatable {
    case noSourceAvailable
    /// The series exists but has nothing to play at the moment.
    case noEpisodes
    /// Refuses because of too many requests and is left alone for a while.
    case resting(Broadcaster)
}

nonisolated enum VideoBlockedError: Error, Equatable {
    case region
    /// Hour and minute in Germany from which on the video can be played, for example "22:00".
    case age(availableFrom: String)

    /// The usual times in German television. Without a known rating the one for 16 applies.
    static func age(rating: Int?) -> VideoBlockedError {
        switch rating ?? 16 {
        case 18...: .age(availableFrom: "23:00")
        case 16...: .age(availableFrom: "22:00")
        default: .age(availableFrom: "20:00")
        }
    }
}
