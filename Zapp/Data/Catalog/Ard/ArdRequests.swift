import Foundation

nonisolated enum ArdError: Error, Equatable {
    case missingAddress
    case noPlayer
    case noStream
}

/// Builds the addresses of the ARD Mediathek.
nonisolated enum ArdRequests {
    static let itemsPerRow = 24
    static let itemsPerSearch = 100
    private static let gateway = "https://api.ardmediathek.de/page-gateway"

    /// Returns nil for addresses that are not safe to request, links of answers could point anywhere.
    static func trustedURL(_ address: String?) -> URL? {
        guard let address, let url = URL(string: address),
              url.scheme == "https", url.host() == "api.ardmediathek.de" else { return nil }
        return url
    }

    /// Without embedded rows the answer is small, only the shown rows are loaded then.
    static func pageURL(_ page: CatalogPage) throws -> URL {
        let path = switch page {
        case .home: "ard/home"
        case .series: "ard/editorial/serien"
        case .films: "ard/editorial/filme"
        case .documentaries: "ard/editorial/dokus"
        case .kids: "kika/home"
        }
        return try url("\(gateway)/pages/\(path)", setting: ["embedded": "false"])
    }

    static func rowURL(_ widget: ArdWidget) throws -> URL {
        try url(widget.links?.selfLink?.href, setting: [
            "embedded": "true", "pageNumber": "0", "pageSize": String(itemsPerRow)
        ])
    }

    static func pageURL(_ pageNumber: Int, of list: URL) throws -> URL {
        try url(list.absoluteString, setting: ["pageNumber": String(pageNumber)])
    }

    static func seriesURL(_ item: CatalogItem) throws -> URL {
        // Series found through one of their episodes only have an id
        try url(item.detailsUrl?.absoluteString ?? "\(gateway)/pages/ard/grouping/\(item.id)", setting: ["seasoned": "true"])
    }

    static func videoURL(_ item: CatalogItem) throws -> URL {
        try url(item.detailsUrl?.absoluteString ?? "\(gateway)/pages/ard/item/\(item.id)", setting: ["embedded": "true", "mcV6": "true"])
    }

    /// `type` is "grouping" for series and "vod" for videos.
    static func searchURL(_ type: String, query: String) throws -> URL {
        try url("\(gateway)/widgets/ard/search/\(type)", setting: [
            "searchString": query, "pageNumber": "0", "pageSize": String(itemsPerSearch), "embedded": "true"
        ])
    }

    /// The other search has a film sometimes only at place 300 for its exact title, this one nearly always first.
    static func titleSearchURL(_ query: String) throws -> URL {
        try url("https://api.ardmediathek.de/search-system/search/vods/ard", setting: [
            "query": query, "pageNumber": "0", "pageSize": String(itemsPerRow), "platform": "MEDIA_THEK"
        ])
    }

    /// The address with these query parameters, replacing the ones it already has.
    private static func url(_ address: String?, setting parameters: KeyValuePairs<String, String>) throws -> URL {
        guard let trusted = trustedURL(address) else { throw ArdError.missingAddress }
        return trusted.setting(parameters)
    }
}
