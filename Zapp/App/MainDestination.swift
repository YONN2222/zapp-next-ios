import SwiftUI

enum MainDestination: String, CaseIterable, Hashable {
    case home, live, search, myList

    var name: LocalizedStringResource {
        switch self {
        case .home: "nav_home"
        case .live: "nav_live"
        case .search: "nav_search"
        case .myList: "nav_my_list"
        }
    }

    /// Live, unless the user has hidden it.
    static func startOfClassicMode(in destinations: [MainDestination]) -> MainDestination {
        destinations.contains(.live) ? .live : destinations.first ?? .live
    }

    /// The system puts its search tab at the end, so it is only used if the user has the search there as well.
    func role(in destinations: [MainDestination]) -> TabRole? {
        self == .search && destinations.last == .search ? .search : nil
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .live: "play.tv"
        case .search: "magnifyingglass"
        case .myList: "bookmark"
        }
    }
}
