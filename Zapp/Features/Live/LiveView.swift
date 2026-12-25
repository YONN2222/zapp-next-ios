import Combine
import SwiftUI

/// All channels with the show that is on now.
struct LiveView: View {
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var repository: ChannelRepository
    @EnvironmentObject private var guide: ProgramGuide
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var navigator: Navigator
    @State private var now = Date()
    /// Nil until the user picks one on this page.
    @State private var pickedFilter: LiveFilter?
    @State private var width: CGFloat = 0
    @State private var openChannelId: String?
    @State private var isPanelOpen = false
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var filter: LiveFilter { pickedFilter ?? settings.liveFilter }

    var body: some View {
        let channels = repository.shown(by: filter)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                filters
                if channels.isEmpty {
                    emptyText
                } else if settings.liveView == .list {
                    list(channels)
                } else {
                    cards(channels)
                }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .refreshable {
            await repository.refresh()
            await guide.refresh(repository.ids)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.zappBackground)
        .navigationTitle("nav_live")
        .toolbar {
            Button("program", systemImage: "calendar") { navigator.open(.program) }
                .accessibilityIdentifier("open-program")
            if !settings.isKids {
                Button("customize_channels", systemImage: "slider.horizontal.3") { navigator.openSettings(.live) }
                    .accessibilityIdentifier("customize-channels")
            }
        }
        .onReceive(clock) { now = $0 }
        .channelSheet($openChannelId, isPresented: $isPanelOpen)
        .task(id: scenePhase) { await guide.keepFresh(repository.ids, while: scenePhase == .active) }
    }

    private func showPanel(_ channel: Channel) {
        openChannelId = channel.id
        isPanelOpen = true
    }

    private var filters: some View {
        Picker("mediathek_filter_title", selection: Binding(get: { filter }, set: { pickedFilter = $0 }).animation()) {
            ForEach(LiveFilter.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 480)
        .padding(.horizontal, pageMargin)
        .padding(.bottom, 16)
        .sensoryFeedback(.selection, trigger: filter)
        .accessibilityIdentifier("live-filter")
    }

    @ViewBuilder
    private func cards(_ channels: [Channel]) -> some View {
        let isWide = width > Layout.wideWidth
        VStack(spacing: 10) {
            if isWide {
                HStack(alignment: .top, spacing: 10) {
                    LiveCard(channel: channels[0], now: now, isLead: true, leadHeight: LiveCard.wideLeadHeight) { showPanel(channels[0]) }
                    grid(channels.dropFirst().prefix(4), columns: 2)
                }
                grid(channels.dropFirst(5), columns: width > 900 ? 4 : 3)
            } else {
                LiveCard(channel: channels[0], now: now, isLead: true) { showPanel(channels[0]) }
                grid(channels.dropFirst(), columns: 2)
            }
        }
        .padding(.horizontal, pageMargin)
    }

    private func grid(_ channels: ArraySlice<Channel>, columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(channels) { channel in
                LiveCard(channel: channel, now: now) { showPanel(channel) }
            }
        }
    }

    private func list(_ channels: [Channel]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320, maximum: 480), spacing: 24)], alignment: .leading, spacing: 24) {
            ForEach(channels) { channel in
                LiveRow(channel: channel, now: now) { showPanel(channel) }
            }
        }
        .padding(.horizontal, pageMargin)
    }

    private var emptyText: some View {
        let hasNoFavorites = filter == .favorites && settings.liveFavorites.keys.isEmpty
        return EmptyPage(hasNoFavorites ? "no_favorites" : "all_hidden", systemImage: hasNoFavorites ? "star" : "eye.slash") {
            if !hasNoFavorites {
                Button("customize_channels") { navigator.openSettings(.live) }.sideButton().fixedSize()
            }
        }
    }
}

/// A channel in the list view.
private struct LiveRow: View {
    @EnvironmentObject private var playback: PlaybackStarter
    @EnvironmentObject private var guide: ProgramGuide
    let channel: Channel
    let now: Date
    let onDetails: () -> Void

    var body: some View {
        let show = guide.current(channel.id, at: now)
        Button { playback.play(channel) } label: {
            ChannelRow(title: show?.title ?? channel.name, name: channel.isRegional ? channel.name : nil, endTime: show?.end, progress: show?.progress(at: now)) {
                ChannelLogoView(channel: channel)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { ChannelMenu(channel: channel, onDetails: onDetails) }
        .disabled(channel.streamUrl == nil)
    }
}

extension ProgramGuide {
    /// Looks every minute whether something new is on. Ends with the task of the view.
    func keepFresh(_ channelIds: [String], while isActive: Bool) async {
        guard isActive else { return }
        while !Task.isCancelled {
            await refresh(channelIds)
            try? await Task.sleep(for: .seconds(60))
        }
    }
}
