import Foundation

/// Who offers what is shown on the page.
extension DetailsModel {
    /// The entry of every broadcaster, the one that was opened first.
    var offers: [CatalogItem] {
        item.kind == .series ? united?.offers.map(\.item) ?? [item] : filmOffers
    }

    /// The broadcaster the play button uses.
    var playingSource: Broadcaster? {
        video.flatMap { CatalogItem.parse(libraryId: $0.id)?.source }
    }

    /// Our names of the channels, each once.
    var channelNames: [String] {
        var names: [String] = []
        for channel in offers.compactMap(\.channel) {
            let name = ChannelTable.shared.name(ofChannelNamed: channel)
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    /// For example "ARD Mediathek (6 Folgen, bis 11.12.2027, Deutsch)". The brackets become the second line.
    func sourceTitle(of offer: CatalogItem) -> String {
        let source = offer.source.rawValue
        let name = String(localized: "mediathek_name \(ChannelTable.shared.mediatheken.first { $0.key == source }?.name ?? source)")
        let videos = united?.episodes(of: offer.source).map(\.item) ?? [offer]
        let end = videos.compactMap(\.availableUntil).min()
        let show = shows.first { CatalogItem.parse(libraryId: $0.id)?.source == offer.source }
        var languages: [String] = []
        for language in show?.versions.compactMap(\.language) ?? [] {
            let label = VideoLanguage.label(language)
            if !languages.contains(label) { languages.append(label) }
        }
        let facts = [
            item.kind == .series ? String(localized: "episodes_count \(videos.count)") : nil,
            end.map { String(localized: "available_until \($0.formatted(date: .numeric, time: .omitted))") }
        ].compactMap { $0 } + languages
        return facts.isEmpty ? name : "\(name) (\(facts.joined(separator: ", ")))"
    }
}
