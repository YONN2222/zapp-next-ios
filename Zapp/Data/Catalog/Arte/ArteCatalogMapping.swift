import Foundation
import OSLog

/// Turns the zones and teasers of ARTE into rows and items.
nonisolated enum ArteCatalogMapping {
    // The image server only knows some sizes and has none in 3:4, so portraits are 2:3.
    private static let landscapeSize = "768x432"
    private static let portraitSize = "300x450"

    // The slider is a single teaser with an internal title, the others contain no videos.
    private static let skippedTemplates: Set<String> = ["slider-square", "single-newsletter", "text-linear"]
    private static let personalZones: Set<String> = ["favorites", "resume-watching"]
    private static let collectionKinds: Set<String> = ["TV_SERIES", "MAGAZINE", "TOPIC"]

    static func rows(from page: ArtePage) -> [CatalogRow] {
        RowGroups.shared.choose(from: page.zones.elements.compactMap { row(from: $0) }, title: \.title, id: \.id)
    }

    private static func row(from zone: ArteZone) -> CatalogRow? {
        let template = zone.displayOptions?.template ?? ""
        let isSkipped = skippedTemplates.contains(template)
            || template.hasPrefix("event-")
            || personalZones.contains(zone.code ?? "")
        if isSkipped {
            return nil
        }

        let withPortrait = template.hasSuffix("portrait")
        guard let content = zone.content else { return nil }
        let page = itemPage(from: content, withPortrait: withPortrait)
        if page.items.isEmpty { return nil }

        guard let id = zone.code, let title = zone.title else {
            arteLogger.error("Left out a row without id or title: \(zone.code ?? "?", privacy: .public)")
            return nil
        }
        return CatalogRow(
            id: id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            page: page,
            source: .arte
        )
    }

    static func itemPage(from content: ArteContent, withPortrait: Bool) -> CatalogItemPage {
        CatalogItemPage(
            items: (content.data?.elements ?? []).compactMap { item(from: $0, withPortrait: withPortrait) },
            nextPage: content.pagination?.links?.next
        )
    }

    /// Returns nil for links, trailers, clips and teasers without id or title.
    static func item(from teaser: ArteTeaser, withPortrait: Bool) -> CatalogItem? {
        let code = teaser.kind?.code ?? ""
        let isCollection = teaser.kind?.isCollection == true

        let kind: CatalogItemKind
        if code == "SHOW" && !isCollection {
            kind = .video
        } else if collectionKinds.contains(code) && isCollection {
            kind = .series
        } else {
            return nil
        }

        guard let id = teaser.programId, let title = teaser.title else {
            arteLogger.error("Left out a teaser without id or title: \(teaser.programId ?? "?", privacy: .public)")
            return nil
        }
        let image = teaser.mainImage?.url

        return CatalogItem(
            id: id,
            source: .arte,
            kind: kind,
            title: title,
            subtitle: teaser.subtitle,
            description: teaser.shortDescription,
            channel: "ARTE",
            landscapeImageUrl: imageUrl(image, size: landscapeSize),
            portraitImageUrl: withPortrait ? imageUrl(image, size: portraitSize) : nil,
            durationSeconds: teaser.duration,
            availableUntil: Date(iso: teaser.availability?.end),
            countryLimit: teaser.geoblocking.flatMap(countryLimit),
            minimumAge: teaser.ageRating
        )
    }

    /// Only the region Germany and France is exact, the others only tell who is left out.
    private static func countryLimit(_ geoblocking: ArteGeoblocking) -> CountryLimit? {
        let excluded = Set(geoblocking.exclusion ?? [])
        if geoblocking.code == "DE_FR" {
            return CountryLimit(allowed: Set(["DE", "FR"] + (geoblocking.inclusion ?? [])), excluded: excluded)
        }
        return excluded.isEmpty ? nil : CountryLimit(excluded: excluded)
    }

    private static func imageUrl(_ template: String?, size: String) -> URL? {
        template.flatMap { URL(string: $0.replacingOccurrences(of: "__SIZE__", with: size)) }
    }
}
