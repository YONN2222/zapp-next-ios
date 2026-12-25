import SwiftUI

/// The search of the classic mode: the whole Mediathek as one list.
struct MediathekView: View {
    @EnvironmentObject private var searches: SearchHistoryStore
    @EnvironmentObject private var networkMonitor: NetworkMonitor
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackStarter
    @EnvironmentObject private var savedItems: SavedItemStore
    @Environment(\.pageMargin) private var pageMargin
    @StateObject private var model = MediathekSearchModel()
    /// Opened from the search of the app, instead of being it.
    var isOwnPage = false
    let onOpen: (MediathekShow) -> Void

    var body: some View {
        List {
            if !networkMonitor.hasConnection || model.hasFailed {
                OfflineDownloads(query: model.request.query) {
                    networkMonitor.retryConnectionCheck()
                    Task { await model.search() }
                }
                .fullWidthRow()
            } else if model.hasNoChannels {
                AllChannelsOff()
            } else {
                if model.request.query.isEmpty { RecentSearches { model.query = $0 } }
                results
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.refresh() }
        .searchTools(
            prompt: "mediathek_search_prompt_online", query: $model.query, limits: $model.limits.current,
            sources: MediathekChannel.allCases.map(\.rawValue).filter(settings.channelFilter.shows(channelNamed:)),
            settingsPage: .classic, onSubmit: remember
        )
        .background(Color.zappBackground)
        .navigationTitle(isOwnPage ? "whole_mediathek" : "nav_search")
        .onChange(of: settings.classicStandard, initial: true) { _, standard in model.limits.follow(standard) }
        .onChange(of: settings.classicOrder, initial: true) { _, order in model.order = order }
        .onChange(of: settings.channelFilter, initial: true) { _, filter in model.channelFilter = filter }
        .task(id: model.request) { await model.search() }
    }

    private func remember() {
        if settings.remembersSearches {
            searches.record(model.request.query)
        }
    }

    @ViewBuilder
    private var results: some View {
        ActiveFilter(limits: $model.limits.current)
        if model.isLoading {
            PageLoadingView().padding(40).fullWidthRow()
        } else if let count = model.totalCount {
            // The server does not count further
            Text(count == 0 ? "no_results \(model.request.query)" : count >= 10_000 ? "result_count_more \(count)" : "result_count \(count)")
                .font(.barlow(.subheadline))
                .foregroundStyle(Color.zappSecondaryText)
                .pageRow(pageMargin)
                .listRowSeparator(.hidden)
        }
        // There is no home in the classic mode
        if !model.shows.isEmpty && !model.request.query.isEmpty && !settings.classicMode {
            SaveAsRowButton(search: model.ownRowSearch).fullWidthRow()
        }
        ForEach(model.shows) { show in
            MediathekShowRow(show: show) {
                remember()
                if settings.classicTap == .play { playback.play(show) } else { onOpen(show) }
            }
            .swipeActions { SaveSwipe(isSaved: savedItems.contains(show.id)) { savedItems.toggle(show) } }
            .pageRow(pageMargin)
        }
        if model.hasMoreFailed {
            Button("try_again") { Task { await model.loadMore() } }
                .sideButton()
                .pageRow(pageMargin)
        } else if let offset = model.nextOffset {
            ProgressView()
                .frame(maxWidth: .infinity)
                .fullWidthRow()
                // Again for every page whose end comes into view
                .id(offset)
                .task { await model.loadMore() }
        }
    }
}

/// Without internet only the downloads can be searched.
private struct OfflineDownloads: View {
    @EnvironmentObject private var library: MediathekRepository
    let query: String
    let onRetry: () -> Void

    private var downloads: [PersistedMediathekShow] {
        guard !query.isEmpty else { return library.downloads }
        return library.downloads.filter { download in
            let show = download.show
            return [show.title, show.topic, show.channel, show.description ?? ""]
                .contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        ContentUnavailableView {
            Label("mediathek_offline_title", systemImage: "wifi.slash")
        } description: {
            Text(BuildConfiguration.downloadsEnabled ? "mediathek_offline_message" : "mediathek_offline_message_without_downloads")
        } actions: {
            Button("try_again", action: onRetry).sideButton().fixedSize()
        }
        if !downloads.isEmpty {
            CardGrid(isPoster: false) {
                ForEach(downloads) { DownloadCard(download: $0) }
            }
        }
    }
}
