import Foundation

/// Finds a video of the catalog in the list of the classic search. Nil if it is not clear that both are the same.
nonisolated enum ClassicListMatch {
    static let toleratedSeconds = 120
    /// Shorter ones without a number or a date are often shows with the same title every day.
    private static let minimumFilmSeconds = 45 * 60
    /// A film is repeated a few times, a show with the same title every week.
    private static let maximumFilmDays = 3

    /// The broadcasters that offer the video and those whose channels it is from.
    static func mediatheken(of offers: [CatalogItem]) -> Set<String> {
        Set(offers.map(\.source.rawValue) + offers.compactMap { ChannelTable.shared.find(name: $0.channel ?? "")?.mediathek })
    }

    /// Nil if nothing can be found, for example without a length to compare.
    static func request(for offers: [CatalogItem], seriesTitle: String?) -> MediathekQueryRequest? {
        guard let item = offers.first, item.kind == .video, let seconds = item.durationSeconds else { return nil }
        let mediatheken = mediatheken(of: offers)
        let channels = MediathekChannel.allCases.filter {
            ChannelTable.shared.find(name: $0.rawValue).map { mediatheken.contains($0.mediathek) } == true
        }
        guard !channels.isEmpty else { return nil }
        let title = item.title.replacing(numbers, with: "").trimmingCharacters(in: .whitespaces)
        let ownTitle = ownTitle(item.title, series: seriesTitle)
        // The list only answers with the newest videos, too few for the series alone
        let query = isGeneric(ownTitle) ? seriesTitle.map { "\($0) \(ownTitle.capitalized)" } ?? title : title
        return .search(
            query: query.trimmingCharacters(in: .whitespaces), channels: channels,
            minDurationSeconds: max(1, seconds - toleratedSeconds), maxDurationSeconds: seconds + toleratedSeconds, size: 100
        )
    }

    static func best(for offers: [CatalogItem], seriesTitle: String?, in shows: [MediathekShow]) -> MediathekShow? {
        guard let item = offers.first, item.kind == .video, let seconds = item.durationSeconds else { return nil }
        let title = ownTitle(item.title, series: seriesTitle)
        let mediatheken = mediatheken(of: offers)
        let found = shows.filter { show in
            guard hasFile(show), !isVariantTitle(show.title), !isVariantTopic(show.topic),
                  let mediathek = ChannelTable.shared.find(name: show.channel)?.mediathek, mediatheken.contains(mediathek),
                  let length = show.duration, abs(length - seconds) <= toleratedSeconds else { return false }
            return !title.isEmpty && ownTitle(show.title, series: seriesTitle) == title
        }

        let number = number(in: item.title) ?? item.episodeNumber.map { (seasonNumber(item.seasonTitle), $0) }
        let clear: [MediathekShow]
        if item.seriesId != nil || number != nil {
            let ofSeries = found.filter { belongs($0, to: seriesTitle, title: title) }
            let sameNumber = ofSeries.filter { isSame(number, Self.number(in: $0.title)) }
            if hasDate(title) {
                clear = ofSeries
            } else if sameNumber.isEmpty, isOnlyBareEpisode(item, title: title, series: seriesTitle, in: ofSeries) {
                clear = ofSeries
            } else {
                clear = sameNumber
            }
        } else if hasDate(title) {
            clear = found
        } else {
            let days = Set(found.map { $0.timestamp / 86_400 })
            let isFilm = seconds >= minimumFilmSeconds && title != comparedTitle(seriesTitle ?? "") && days.count <= maximumFilmDays
            clear = isFilm ? found : []
        }

        let channel = ChannelTable.shared.find(name: item.channel ?? "")?.channel
        func rank(_ show: MediathekShow) -> [Int] {
            [
                ChannelTable.shared.find(name: show.channel)?.channel == channel ? 0 : 1,
                show.videoUrlHd == nil ? 1 : 0,
                -show.timestamp
            ]
        }
        return clear.min { rank($0).lexicographicallyPrecedes(rank($1)) }
    }

    // MARK: Titles

    private static var numbers: some RegexComponent { #/\s*\((S\d+\/E\d+|\d+\/\d+)\)/#.ignoresCase() }

    /// Without the series in front and the number, which are not everywhere in the title.
    private static func ownTitle(_ title: String, series: String?) -> String {
        comparedTitle(title.replacing(numbers, with: "").withoutSeries(series))
    }

    /// "folge 3" says nothing without its series.
    private static func isGeneric(_ ownTitle: String) -> Bool {
        ownTitle.wholeMatch(of: #/(folge|episode|teil)? ?\d*/#) != nil
    }

    private static func hasDate(_ ownTitle: String) -> Bool {
        ownTitle.contains(#/\b\d{1,2}\. ?(\d{1,2}\.|\p{L}+) ?\d{4}/#)
    }

    private static func isVariantTopic(_ topic: String) -> Bool {
        let topic = topic.lowercased()
        return ["audiodeskription", "gebärdensprache", "originalversion"].contains(where: topic.contains)
    }

    private static func belongs(_ show: MediathekShow, to series: String?, title: String) -> Bool {
        guard let series, !series.isEmpty else { return !isGeneric(title) }
        return [show.topic, show.title].contains { $0.localizedCaseInsensitiveContains(series) }
    }

    /// Daily series are only called "Folge 4681". That is clear if the list has no other video with this title.
    private static func isOnlyBareEpisode(_ item: CatalogItem, title: String, series: String?, in shows: [MediathekShow]) -> Bool {
        guard let series, title.wholeMatch(of: #/folge \d+/#) != nil, number(in: item.title) == nil else { return false }
        let areBare = shows.allSatisfy { show in
            number(in: show.title) == nil
                && (comparedTitle(show.topic) == comparedTitle(series) || comparedTitle(show.title) != title)
        }
        // Several channels list the same broadcast
        let broadcasts = Set(shows.map { [$0.timestamp / 86_400, $0.duration ?? 0] })
        return areBare && broadcasts.count == 1
    }

    // MARK: Numbers

    /// 3 and 6 for "Herzflimmern (S03/E06)", only 6 for "Herzflimmern (6/6)".
    private static func number(in title: String) -> (season: Int?, episode: Int)? {
        if let match = title.firstMatch(of: #/\(S(\d+)\/E(\d+)\)/#.ignoresCase()), let episode = Int(match.2) { return (Int(match.1), episode) }
        return title.firstMatch(of: #/\((\d+)\/\d+\)/#).flatMap { Int($0.1) }.map { (nil, $0) }
    }

    private static func seasonNumber(_ title: String?) -> Int? {
        title?.firstMatch(of: #/\d+/#).flatMap { Int($0.0) }
    }

    private static func isSame(_ first: (season: Int?, episode: Int)?, _ second: (season: Int?, episode: Int)?) -> Bool {
        guard let first, let second, first.episode == second.episode else { return false }
        guard let season = first.season, let otherSeason = second.season else { return true }
        return season == otherSeason
    }

    private static func hasFile(_ show: MediathekShow) -> Bool {
        show.url_video.hasPrefix("https://") && show.videoUrl?.pathExtension.lowercased() == "mp4"
    }
}
