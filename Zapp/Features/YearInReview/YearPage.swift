import Foundation

/// The pages of "Dein Zapp-Jahr" in their order.
enum YearPage: CaseIterable {
    case hours, series, shows, channel, genre, month, evening, viewer, summary

    /// A page without enough data is left out.
    static func pages(of review: YearInReview) -> [YearPage] {
        allCases.filter { page in
            switch page {
            case .series: review.topSeries != nil
            case .shows: !review.topShows.isEmpty
            case .channel: review.topChannel != nil
            case .genre: review.topGenre != nil
            case .month: review.topMonth != nil
            case .evening: review.longestEvening != nil
            case .hours, .viewer, .summary: true
            }
        }
    }

    /// The small heading of the page.
    func heading(of review: YearInReview) -> String {
        switch self {
        case .hours: String(localized: "year_hours")
        case .series: String(localized: "year_series")
        case .shows: String(localized: "year_shows")
        case .channel: String(localized: "year_channel")
        case .genre: String(localized: "year_genre")
        case .month: String(localized: "year_month")
        case .evening: String(localized: "year_evening")
        case .viewer: String(localized: "year_viewer")
        case .summary: String(localized: "year_of \(String(review.year))")
        }
    }

    /// The large text of the page. The top shows and the summary have lists instead.
    func value(of review: YearInReview) -> String {
        switch self {
        case .hours: String(review.seconds / 3600)
        case .series: review.topSeries?.title ?? ""
        case .channel: review.topChannel?.title ?? ""
        case .genre: review.topGenre.map { CatalogRow.groupTitle($0.title) } ?? ""
        case .month: review.topMonth.map { DateFormatter().standaloneMonthSymbols[$0.number - 1] } ?? ""
        case .evening: review.longestEvening?.seconds.watchedTime ?? ""
        case .viewer: review.viewer.title
        case .shows, .summary: ""
        }
    }

    /// The line below the large text.
    func detail(of review: YearInReview) -> String {
        switch self {
        case .hours: String(localized: "year_hours_detail \(String(review.year))")
        case .series: review.topSeries?.seconds.watchedTime ?? ""
        case .channel: review.topChannel?.seconds.watchedTime ?? ""
        case .genre: review.topGenre?.seconds.watchedTime ?? ""
        case .month: review.topMonth?.seconds.watchedTime ?? ""
        case .evening: review.longestEvening?.start.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? ""
        case .viewer: review.viewer.explanation
        case .shows, .summary: ""
        }
    }

    /// The whole page as one sentence for VoiceOver.
    func sentence(of review: YearInReview) -> String {
        let texts: [String]
        switch self {
        case .shows:
            texts = review.topShows.enumerated().map { "\($0.offset + 1). \($0.element.title), \($0.element.seconds.watchedTime)" }
        case .summary:
            texts = Self.summaryLines(of: review, showsTitles: true).map { "\($0.heading): \($0.value)" }
        default:
            texts = [value(of: review), detail(of: review)]
        }
        return ([heading(of: review)] + texts).joined(separator: ", ")
    }

    /// What the last page and the shared picture list. Without titles no series and shows are named.
    static func summaryLines(of review: YearInReview, showsTitles: Bool) -> [(heading: String, value: String)] {
        var listed = pages(of: review).filter { $0 != .summary && $0 != .shows }
        if !showsTitles { listed.removeAll { $0 == .series } }
        var lines = listed.map { page in
            let value = page == .hours ? review.seconds.watchedTime : page.value(of: review)
            return (heading: page.heading(of: review), value: value)
        }
        if showsTitles && !review.topShows.isEmpty {
            let titles = review.topShows.map(\.title).joined(separator: ", ")
            lines.append((heading: YearPage.shows.heading(of: review), value: titles))
        }
        return lines
    }
}

extension ViewerType {
    var title: String {
        switch self {
        case .nightOwl: String(localized: "viewer_night_owl")
        case .crime: String(localized: "viewer_crime")
        case .docs: String(localized: "viewer_docs")
        case .comedy: String(localized: "viewer_comedy")
        case .films: String(localized: "viewer_films")
        case .marathon: String(localized: "viewer_marathon")
        case .explorer: String(localized: "viewer_explorer")
        }
    }

    var explanation: String {
        switch self {
        case .nightOwl: String(localized: "viewer_night_owl_text")
        case .crime: String(localized: "viewer_crime_text")
        case .docs: String(localized: "viewer_docs_text")
        case .comedy: String(localized: "viewer_comedy_text")
        case .films: String(localized: "viewer_films_text")
        case .marathon: String(localized: "viewer_marathon_text")
        case .explorer: String(localized: "viewer_explorer_text")
        }
    }
}
