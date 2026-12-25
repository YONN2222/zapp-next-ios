import Foundation
import UIKit

/// The Umami website that gets the usage numbers.
nonisolated struct UsageTarget {
    let batchAddress: URL
    let websiteId: String

    /// Nil if one of the build variables is empty or the address is not a safe one.
    init?(address: String?, websiteId: String?) {
        guard let address, let websiteId, !websiteId.isEmpty,
              let url = URL(string: address), url.scheme == "https", url.host() != nil else { return nil }
        batchAddress = url.appending(path: "api/batch")
        self.websiteId = websiteId
    }
}

/// One event in the format of Umami. A page has no name, everything else is a custom event.
nonisolated struct UsageMessage: Encodable {
    nonisolated struct Payload: Encodable {
        let website: String
        let hostname = "ios.zapp"
        let url: String
        let name: String?
        let data: [String: String]?
        let language: String?
        let os = "iOS"
        let device: String
        /// Umami refuses senders it does not know as a browser.
        let userAgent: String
        /// Without it Umami derives the place of the user from the real address.
        let ip = "127.0.0.1"
        let timestamp: Int
    }

    let type = "event"
    let payload: Payload

    @MainActor
    init(_ event: UsageEvent, at date: Date, websiteId: String) {
        let isTablet = UIDevice.current.userInterfaceIdiom == .pad
        let systemVersion = UIDevice.current.systemVersion
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let url: String
        var name: String?
        var data: [String: String]?
        switch event {
        case .appStart:
            url = "/"
            name = "app_start"
            data = ["app_version": appVersion, "system_version": systemVersion]
        case .page(let page):
            url = "/" + page.rawValue
        case .feature(let feature):
            url = "/"
            name = feature.rawValue
        }
        let system = isTablet ? "iPad; CPU OS" : "iPhone; CPU iPhone OS"
        payload = Payload(
            website: websiteId,
            url: url,
            name: name,
            data: data,
            language: Bundle.main.preferredLocalizations.first,
            device: isTablet ? "tablet" : "mobile",
            userAgent: "Mozilla/5.0 (\(system) \(systemVersion.replacing(".", with: "_")) like Mac OS X) Zapp/\(appVersion)",
            timestamp: Int(date.timeIntervalSince1970)
        )
    }
}
