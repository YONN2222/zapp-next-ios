import Foundation

/// What a notification or a widget opens.
nonisolated enum AppTarget: Codable, Hashable, Sendable {
    case details(CatalogItem)
    /// Plays the channel with this id.
    case channel(String)
    /// Goes on playing a started show, by its library id.
    case started(String)
    case myList

    /// The address that a widget opens.
    static func link(_ host: String, id: String) -> URL? {
        var link = URLComponents()
        link.scheme = "zapp"
        link.host = host
        link.queryItems = [URLQueryItem(name: "id", value: id)]
        // Without it a "+" in an id would arrive as a space
        link.percentEncodedQuery = link.percentEncodedQuery?.replacing("+", with: "%2B")
        return link.url
    }

    /// For example zapp://channel?id=arte, the addresses of the widgets.
    init?(url: URL) {
        let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
        guard url.scheme == "zapp", let id else { return nil }
        switch url.host() {
        case "channel": self = .channel(id)
        case "started": self = .started(id)
        default: return nil
        }
    }
}
