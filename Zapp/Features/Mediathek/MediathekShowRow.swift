import SwiftUI

/// What a row of the classic search can show besides the title.
enum ClassicFact: String, CaseIterable {
    case channel, topic, date, duration, description

    var title: LocalizedStringResource {
        switch self {
        case .channel: "fact_channel"
        case .topic: "fact_topic"
        case .date: "fact_date"
        case .duration: "fact_duration"
        case .description: "fact_description"
        }
    }
}

/// One video of the classic search, in the look and with the facts chosen in the settings.
struct MediathekShowRow: View {
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dynamicTypeSize) private var typeSize
    let show: MediathekShow
    let onOpen: () -> Void

    private var isSaved: Bool { savedItems.contains(show.id) }

    var body: some View {
        let look = settings.classicRowLook
        let hidden = Set(settings.classicHiddenFacts.keys.compactMap(ClassicFact.init))
        let topic = hidden.contains(.topic) || show.topic == show.title ? nil : show.topic
        let facts = show.facts(hiding: hidden)

        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))

        HStack(alignment: .top, spacing: 14) {
            Button(action: onOpen) {
                layout {
                    if look == .withPicture {
                        CatalogImage(frameOfVideo: show.preferredThumbnailURL)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .frame(width: 130)
                            .cover()
                            .zoomSource(show.id)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(show.title.withoutSeries(topic)).font(.barlow(.headline)).lineLimit(isLarge ? nil : look == .compact ? 1 : 2)
                        Group {
                            Text([topic, facts].compactMap { $0 }.joined(separator: ", ")).lineLimit(isLarge ? nil : look == .withPicture ? 2 : 1)
                            if look == .withPicture, !hidden.contains(.description), let description = show.description {
                                Text(description.withoutEmptyLines).lineLimit(2)
                            }
                        }
                        .font(.barlow(.subheadline))
                        .foregroundStyle(Color.zappSecondaryText)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search-result")
            SaveButton(isSaved: isSaved, title: { SavedTitle(show: show) }) { savedItems.toggle(show) }
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(isSaved ? "remove_from_list" : "add_to_list") + Text(verbatim: ", \(show.title)"))
        }
        .foregroundStyle(.white)
    }
}

extension MediathekShow {
    /// For example "ZDF, 88 Min., vor 2 Tagen".
    func facts(hiding hidden: Set<ClassicFact> = []) -> String {
        let channelName = hidden.contains(.channel) ? nil : channel
        let length = hidden.contains(.duration) ? nil : duration.flatMap { $0 >= 60 ? String(localized: "\($0 / 60) minutes") : nil }
        let date = hidden.contains(.date) || timestamp <= 0
            ? nil
            : Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(.relative(presentation: .named))
        return [channelName, length, date].compactMap { $0 }.joined(separator: ", ")
    }
}
