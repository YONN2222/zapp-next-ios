import SwiftUI

extension View {
    /// What is on now and next, and everything that can be done with a channel.
    func channelSheet(_ channelId: Binding<String?>, isPresented: Binding<Bool>) -> some View {
        modifier(ChannelSheetModifier(channelId: channelId, isPresented: isPresented))
    }
}

private struct ChannelSheetModifier: ViewModifier {
    @EnvironmentObject private var channels: ChannelRepository
    @Binding var channelId: String?
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        let channel = channelId.flatMap(channels.channel)
        content.sheet(isPresented: $isPresented) {
            if let channel { ChannelSheet(channel: channel) { channelId = $0 } }
        }
    }
}

private struct ChannelSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var channels: ChannelRepository
    @EnvironmentObject private var guide: ProgramGuide
    let channel: Channel
    /// The sheet goes on with another region of the same channel.
    let onChoose: (_ channelId: String) -> Void
    @State private var isRenaming = false
    private let now = Date()

    var body: some View {
        let isFavorite = settings.liveFavorites.keys.contains(channel.id)
        let next = guide.next(channel.id, after: now)
        let variants = channels.channels.filter { LiveChannels.variants(of: channel.id).contains($0.id) }

        FormSheet(title: LocalizedStringKey(channel.name)) {
            if let show = guide.current(channel.id, at: now) { current(show) }
            if !next.isEmpty {
                Section {
                    ForEach(next) { show in
                        LabeledContent(show.title) { Text(show.start, format: .dateTime.hour().minute()) }
                    }
                } header: {
                    Text("live_next").font(.barlow(.headline))
                }
            }
            Section {
                Button(isFavorite ? "remove_favorite" : "add_favorite", systemImage: isFavorite ? "star.slash" : "star") {
                    settings.liveFavorites.keys.formSymmetricDifference([channel.id])
                }
                .sensoryFeedback(.selection, trigger: isFavorite)
                .accessibilityIdentifier("channel-favorite")
                Button("rename", systemImage: "pencil") { isRenaming = true }
                    .nameAlert("rename", placeholder: "channel_name", isPresented: $isRenaming, name: channel.name) {
                        channels.rename(channel.id, to: $0)
                    }
                if variants.count > 1 {
                    Picker("live_region", selection: Binding(get: { channel.id }, set: choose)) {
                        ForEach(variants) { Text($0.name).tag($0.id) }
                    }
                }
            }
        } action: {}
    }

    private func current(_ show: Broadcast) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(show.title).font(.barlow(.headline))
                Text(verbatim: (show.start..<show.end).formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
                if let description = show.description, !description.isEmpty { Text(description).foregroundStyle(.secondary) }
            }
        }
    }

    private func choose(_ id: String) {
        settings.liveRegions.keys.subtract(LiveChannels.variants(of: id))
        settings.liveRegions.keys.insert(id)
        onChoose(id)
    }
}
