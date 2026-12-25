import Foundation
@testable import Zapp

/// Answers for the ARD tests, recorded ones and small ones written by hand.
enum ArdTestData {
    static func fixture<Answer: Decodable>(_ name: String, as type: Answer.Type) throws -> Answer {
        try JSONDecoder().decode(type, from: Fixture.data(name))
    }

    static func decoded<Answer: Decodable>(_ json: String, as type: Answer.Type) throws -> Answer {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    static func teaser(
        id: String = "abc",
        type: String = "ondemand",
        title: String = "Titel",
        coreAssetType: String = "EPISODE",
        href: String = "https://api.ardmediathek.de/page-gateway/pages/ard/item/abc"
    ) -> String {
        """
        {"type": "\(type)", "coreAssetType": "\(coreAssetType)", "mediumTitle": "\(title)",
         "links": {"target": {"id": "\(id)", "href": "\(href)"}}}
        """
    }

    static func mp4(_ width: Int, url: String? = nil) -> String {
        media(url ?? "https://a.de/\(width).mp4", mimeType: "video/mp4", width: width)
    }

    static func media(_ url: String, mimeType: String, width: Int) -> String {
        """
        {"url": "\(url)", "mimeType": "\(mimeType)", "maxHResolutionPx": \(width), "audios": [{"kind": "standard"}]}
        """
    }

    static func video(_ media: [String], isGeoBlocked: Bool = true) -> String {
        """
        {"widgets": [{"type": "player_ondemand", "mediaCollection": {"embedded": {
            "isGeoBlocked": \(isGeoBlocked),
            "streams": [{"kind": "main", "media": [\(media.joined(separator: ","))]}]
        }}}]}
        """
    }
}
