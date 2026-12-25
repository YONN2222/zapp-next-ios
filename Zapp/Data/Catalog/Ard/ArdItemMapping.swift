import Foundation

/// Turns rows and teasers of the ARD Mediathek into catalog items.
nonisolated enum ArdItemMapping {
    private static let rowWidgetTypes: Set<String> = ["stage", "gridlist", "extended_gridlist", "round"]
    private static let landscapeWidth = 960
    private static let portraitWidth = 720

    private static let channels = [
        "ARD", "ARD-alpha", "ZDF", "ZDFneo", "ZDFinfo", "SWR", "NDR", "BR", "DW", "3sat", "SR", "SRF", "MDR",
        "KiKA", "HR", "RBB", "ORF", "WDR", "PHOENIX", "ZDF-tivi", "ONE", "tagesschau24"
    ]

    /// Widgets of a page that can become rows, without navigation, banners and empty ones.
    static func rowWidgets(_ page: ArdPage) -> [ArdWidget] {
        (page.widgets?.elements ?? []).filter { widget in
            rowWidgetTypes.contains(widget.type ?? "")
                && widget.pagination?.totalElements != 0
                && ArdRequests.trustedURL(widget.links?.selfLink?.href) != nil
        }
    }

    static func items(_ teasers: [ArdTeaser]) -> [CatalogItem] {
        var seen = Set<String>()
        return teasers.compactMap(item).filter { seen.insert($0.id).inserted }
    }

    /// Returns nil for variants, trailers, links to sub pages and incomplete teasers.
    static func item(_ teaser: ArdTeaser) -> CatalogItem? {
        guard let id = teaser.links?.target?.id,
              let detailsUrl = ArdRequests.trustedURL(teaser.links?.target?.href),
              let fullTitle = teaser.mediumTitle ?? teaser.shortTitle ?? teaser.longTitle,
              !isVariantTitle(fullTitle),
              teaser.coreAssetType != "EXTRA_TRAILER" else { return nil }

        let kind: CatalogItemKind
        switch teaser.type {
        case "show": kind = .series
        case "live": kind = .live
        case "ondemand": kind = .video
        // a poster can show a film or a series
        case "poster": kind = detailsUrl.pathComponents.contains("grouping") ? .series : .video
        default: return nil
        }

        let title = mainTitle(fullTitle)
        let showTitle = teaser.show?.title.map(mainTitle)

        return CatalogItem(
            id: id,
            source: .ard,
            kind: kind,
            title: title,
            subtitle: showTitle == title ? titleAddition(fullTitle) : showTitle ?? titleAddition(fullTitle),
            channel: teaser.publicationService?.name.map(channel),
            landscapeImageUrl: landscapeImageURL(teaser.images?.aspect16x9),
            portraitImageUrl: imageURL(teaser.images?.aspect3x4, width: portraitWidth),
            durationSeconds: teaser.duration,
            detailsUrl: detailsUrl,
            availableUntil: kind == .video ? Date(iso: teaser.availableTo) : nil,
            isForKids: teaser.isChildContent,
            minimumAge: CatalogItem.minimumAge(from: teaser.maturityContentRating)
        )
    }

    /// The part before " | ", what follows is a kind of subtitle.
    static func mainTitle(_ fullTitle: String) -> String {
        let end = fullTitle.firstRange(of: " | ")?.lowerBound ?? fullTitle.endIndex
        return fullTitle[..<end].trimmingCharacters(in: .whitespaces)
    }

    private static func titleAddition(_ fullTitle: String) -> String? {
        guard let separator = fullTitle.firstRange(of: " | ") else { return nil }
        let addition = fullTitle[separator.upperBound...].trimmingCharacters(in: .whitespaces)
        return addition.isEmpty ? nil : addition
    }

    static func landscapeImageURL(_ image: ArdImage?) -> URL? {
        imageURL(image, width: landscapeWidth)
    }

    /// The channel name the rest of the app uses, or the given name if there is none.
    static func channel(_ publisher: String) -> String {
        var name = simplified(publisher)
        if name.hasSuffix("fernsehen") {
            name.removeLast("fernsehen".count)
        }

        switch name {
        case "daserste": return "ARD"
        case "arte": return "ARTE"
        case "funk": return "Funk.net"
        case "radiobremen": return "rbtv"
        default: return channels.first { simplified($0) == name } ?? publisher
        }
    }

    private static func simplified(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
    }

    private static func imageURL(_ image: ArdImage?, width: Int) -> URL? {
        guard let source = image?.src else { return nil }
        return URL(string: source.replacingOccurrences(of: "{width}", with: String(width)))
    }
}
