import SwiftUI

/// Instead of results when the user has switched off every channel.
struct AllChannelsOff: View {
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        EmptyPage("all_channels_off", systemImage: "eye.slash") {
            Button("broadcasters") { navigator.openSettings(.sources) }.sideButton().fixedSize()
        }
        .fullWidthRow()
    }
}

extension ChannelFilter {
    /// Nothing is left to show of the Mediatheken the app asks.
    var showsNothing: Bool {
        ChannelTable.shared.mediatheken
            .filter { mediathek in Broadcaster.allCases.contains { $0.rawValue == mediathek.key } }
            .allSatisfy { mediathek in
                mediathekenOff.contains(mediathek.key) || mediathek.channels.allSatisfy { channelsOff.contains($0.key) }
            }
    }
}
