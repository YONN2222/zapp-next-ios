import SwiftUI

struct LiveSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var channels: ChannelRepository

    var body: some View {
        SettingsPageView(page: .live, arranges: true) {
            Section {
                Picker("live_view", selection: $settings.liveView) {
                    ForEach(LiveViewKind.allCases, id: \.self) { view in
                        Text(view == .cards ? "view_cards" : "view_list")
                    }
                }
                Picker("first_filter", selection: $settings.liveFilter) {
                    ForEach(LiveFilter.allCases, id: \.self) { Text($0.title) }
                }
            }
            ArrangeSection(
                heading: "customize_channels",
                keys: channels.ids,
                arrangement: $settings.liveChannels,
                title: { channels.channel($0)?.name ?? "" },
                label: { id in
                    if let channel = channels.channel(id) {
                        ChannelLogoView(channel: channel).frame(width: 56, height: 26).accessibilityHidden(true)
                    }
                }
            )
        }
    }
}
