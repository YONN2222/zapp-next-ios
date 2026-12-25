import Combine
import Foundation

/// Decides which broadcaster plays a video that several offer.
nonisolated struct SourceChoice: Sendable {
    /// What the user chose for this series, wins over everything else.
    var chosen: Broadcaster?
    var preferredAudio = AudioPreference.german
    /// Order of the user.
    var order: [Broadcaster] = []

    /// The best one first. `shows` are the answers that could be loaded.
    func sorted(_ shows: [MediathekShow]) -> [MediathekShow] {
        shows.enumerated()
            .sorted { first, second in
                (rank(first.element) + [first.offset]).lexicographicallyPrecedes(rank(second.element) + [second.offset])
            }
            .map(\.element)
    }

    /// Small numbers are better.
    private func rank(_ show: MediathekShow) -> [Int] {
        let source = CatalogItem.parse(libraryId: show.id)?.source
        let isChosen = chosen != nil && source == chosen
        let hasLanguage = switch preferredAudio {
        // Most German videos do not name their only version
        case .german: show.versions.isEmpty || show.versions.contains { VideoLanguage.isGerman($0.language) }
        case .original: show.versions.contains { !VideoLanguage.isGerman($0.language) }
        }
        let hasHighQuality = show.url_hls != nil || show.url_video_hd != nil
        return [
            isChosen ? 0 : 1,
            hasLanguage ? 0 : 1,
            // Who made it knows more about it and may allow the download that the other one forbids
            source.map { ChannelTable.shared.isOwnChannel(show.channel, of: $0) } ?? true ? 0 : 1,
            hasHighQuality ? 0 : 1,
            source.flatMap(order.firstIndex) ?? order.count
        ]
    }
}

extension AppSettings {
    func sourceChoice(for item: CatalogItem, choices: SourceChoiceStore) -> SourceChoice {
        SourceChoice(
            chosen: choices.choice(for: item),
            preferredAudio: preferredAudio,
            order: sources.ordered(ChannelTable.shared.mediatheken.map(\.key)).compactMap(Broadcaster.init)
        )
    }
}

/// Remembers the broadcaster the user chose for a series. The storage belongs to the profile and comes from outside.
final class SourceChoiceStore: ObservableObject {
    @Published private var choices: [String: String]

    private let defaults: UserDefaults
    private let key = "sourceChoices"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        choices = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    /// By title, because the same series has another id at every broadcaster.
    func choice(for item: CatalogItem) -> Broadcaster? {
        choices[item.comparedTitle].flatMap(Broadcaster.init)
    }

    func choose(_ broadcaster: Broadcaster, for item: CatalogItem) {
        choices[item.comparedTitle] = broadcaster.rawValue
        defaults.set(choices, forKey: key)
    }
}
