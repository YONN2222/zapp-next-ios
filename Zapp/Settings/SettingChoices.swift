import Foundation

// The values of the settings. The raw values are stored.

enum MobileDataUse: String, CaseIterable {
    case ask, always, wifiOnly
}

enum StartPage: String, CaseIterable {
    case home, live, search, myList, lastOpened
}

enum CardSize: String, CaseIterable {
    case small, normal, large

    var scale: CGFloat {
        switch self {
        case .small: 0.85
        case .normal: 1
        case .large: 1.2
        }
    }
}

enum LiveViewKind: String, CaseIterable {
    case cards, list
}

enum LiveFilter: String, CaseIterable {
    case all, favorites, regional, kids

    var title: LocalizedStringResource {
        switch self {
        case .all: "filter_all"
        case .favorites: "live_filter_favorites"
        case .regional: "live_filter_regional"
        case .kids: "live_filter_kids"
        }
    }
}

enum SortOrder: String, CaseIterable {
    case relevance, newest, shortest, longest
}

enum ClassicRowLook: String, CaseIterable {
    case compact, normal, withPicture
}

enum ClassicTap: String, CaseIterable {
    case details, play
}

nonisolated enum AudioPreference: String, CaseIterable {
    case german, original
}

enum SubtitlePreference: String, CaseIterable {
    /// Only if the sound is not German, or if they are switched on in the system.
    case automatic
    case always, never
}

enum SkipLength: Int, CaseIterable {
    case five = 5, ten = 10, fifteen = 15, thirty = 30
}
