import Foundation
import Testing
@testable import Zapp

struct CountryLimitTests {
    /// As ARTE delivered it on 24 December 2026.
    private func arteItem(_ geoblocking: String) throws -> CatalogItem? {
        let teaser = """
        {"programId": "1-A", "title": "Film", "kind": {"code": "SHOW", "isCollection": false}, "geoblocking": \(geoblocking)}
        """
        return ArteCatalogMapping.item(from: try JSONDecoder().decode(ArteTeaser.self, from: Data(teaser.utf8)), withPortrait: false)
    }

    private func zdfItem(_ region: String) throws -> CatalogItem? {
        let teaser = """
        {"__typename": "Video", "canonical": "film-100", "title": "Film",
         "currentMedia": {"nodes": [{"vodMediaType": "DEFAULT", "geoLocation": "\(region)"}]}}
        """
        return ZdfTeaserMapping.item(try JSONDecoder().decode(ZdfTeaser.self, from: Data(teaser.utf8)))
    }

    @Test func regionOfGermanyAndFranceIsExact() throws {
        let limit = try #require(try arteItem(#"{"code": "DE_FR", "inclusion": ["AT"], "exclusion": []}"#)?.countryLimit)
        #expect(!limit.blocks("DE") && !limit.blocks("AT"))
        #expect(limit.blocks("CH"))
        #expect(!limit.blocks(nil))
    }

    @Test func otherRegionsOnlyBlockWhatTheyExclude() throws {
        let limit = try #require(try arteItem(#"{"code": "SAT", "inclusion": [], "exclusion": ["AT"]}"#)?.countryLimit)
        #expect(limit.blocks("AT"))
        #expect(!limit.blocks("US"))
        #expect(try arteItem(#"{"code": "ALL", "inclusion": [], "exclusion": []}"#)?.countryLimit == nil)
    }

    @Test func regionsOfTheZdf() throws {
        #expect(try zdfItem("DE")?.countryLimit?.blocks("AT") == true)
        #expect(try zdfItem("DACH")?.countryLimit?.blocks("AT") == false)
        #expect(try zdfItem("DACH")?.countryLimit?.blocks("FR") == true)
        #expect(try zdfItem("EBU")?.countryLimit == nil)
        #expect(try zdfItem("NONE")?.countryLimit == nil)
    }
}
