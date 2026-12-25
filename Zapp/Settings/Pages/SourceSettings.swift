import SwiftUI

/// The Mediatheken and below each one its channels.
struct SourceSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var channels: ChannelRepository
    private let table = ChannelTable.shared

    var body: some View {
        // Mediatheken that are not asked yet only matter if they have live channels
        let mediatheken = table.mediatheken.filter { mediathek in
            Broadcaster.allCases.contains { $0.rawValue == mediathek.key } || mediathek.channels.contains { !$0.live.isEmpty }
        }
        let keys = mediatheken.map(\.key)

        SettingsPageView(page: .sources, arranges: true) {
            ArrangeSection(
                footer: "channel_off_everywhere",
                keys: keys,
                arrangement: $settings.sources,
                canHide: { settings.channelFilter.canSwitchOff($0, available: Broadcaster.allCases) },
                title: { key in mediatheken.first { $0.key == key }?.name ?? key }
            )
            ForEach(settings.sources.ordered(keys), id: \.self) { key in
                if let mediathek = mediatheken.first(where: { $0.key == key }) { section(of: mediathek) }
            }
        }
    }

    private func section(of mediathek: ChannelTable.Mediathek) -> some View {
        let isOff = settings.sources.hidden.contains(mediathek.key)
        return Section {
            ForEach(mediathek.channels, id: \.key) { channel in
                Toggle(isOn: isOn(channel)) { label(of: channel) }
                    .accessibilityIdentifier("channel-\(channel.key)")
            }
        } header: {
            Text(mediathek.name).font(.barlow(.headline))
        }
        .disabled(isOff)
        .opacity(isOff ? 0.45 : 1)
        .sensoryFeedback(.selection, trigger: settings.channelsOff)
    }

    private func label(of channel: ChannelTable.Entry) -> some View {
        HStack(spacing: 14) {
            Group {
                if let live = channels.all.first(where: { channel.live.contains($0.id) }) {
                    ChannelLogoView(channel: live)
                } else {
                    Color.clear
                }
            }
            .frame(width: 56, height: 26)
            .accessibilityHidden(true)
            Text(channel.name)
        }
    }

    private func isOn(_ channel: ChannelTable.Entry) -> Binding<Bool> {
        Binding(
            get: { !settings.channelsOff.keys.contains(channel.key) },
            set: { isOn in
                if isOn {
                    settings.channelsOff.keys.remove(channel.key)
                } else {
                    settings.channelsOff.keys.insert(channel.key)
                }
            }
        )
    }
}
