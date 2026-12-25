import SwiftUI

/// Page of a series with its episodes or of a single video.
struct DetailsView: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sourceChoices: SourceChoiceStore
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.cardSize) private var cardSize
    @StateObject private var model: DetailsModel
    @State private var width: CGFloat = 0
    @State private var topInset: CGFloat = 0
    private let onOpen: (CatalogItem) -> Void

    init(item: CatalogItem, catalog: CatalogRepository, onOpen: @escaping (CatalogItem) -> Void) {
        _model = StateObject(wrappedValue: DetailsModel(item: item, catalog: catalog))
        self.onOpen = onOpen
    }

    private var startedShows: [String: PersistedMediathekShow] {
        Dictionary(library.startedShows.map { ($0.apiId, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var choice: SourceChoice { settings.sourceChoice(for: model.item, choices: sourceChoices) }

    /// Changes when an episode of this series is started or finished.
    private var watchState: String? {
        let seriesIds = model.offers.map(\.libraryId)
        return library.startedShows
            .filter { $0.show.seriesId.map(seriesIds.contains) == true }
            .max { ($0.lastPlayedBackAt ?? .distantPast) < ($1.lastPlayedBackAt ?? .distantPast) }
            .map { "\($0.apiId) \($0.isFinished)" }
    }

    var body: some View {
        let startedShows = startedShows

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                image
                DetailsHeader(model: model, startedShows: startedShows, choice: choice) {
                    Task { await model.load(startedShows: library.startedShows, choice: choice) }
                }
                if model.item.kind == .series {
                    seriesContent(startedShows: startedShows)
                }
                if !model.related.isEmpty { moreLikeThis }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
            // The picture reaches up to the edge of the screen, like the large one on home
            .padding(.top, -topInset)
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .foregroundStyle(.white)
        .background(Color.zappBackground)
        .pictureUnderBar()
        .navigationTitle(model.item.title)
        .navigationBarTitleDisplayMode(.inline)
        // The title stands in the page
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SaveButton(isSaved: savedItems.contains(model.item), title: savedTitle) { savedItems.toggle(model.item) }
                    .accessibilityIdentifier("details-save")
            }
            ToolbarItem(placement: .primaryAction) {
                DetailsMenu(
                    title: savedTitle, series: model.item.kind == .series ? model.item : nil,
                    watched: watched(startedShows), address: model.video?.websiteUrl
                )
            }
        }
        .task(id: watchState) { await model.load(startedShows: library.startedShows, choice: choice) }
    }

    private func savedTitle() -> SavedTitle { SavedTitle(item: model.item) }

    /// By hand, for the film or for all episodes on the page.
    private func watched(_ startedShows: [String: PersistedMediathekShow]) -> DetailsMenu.Watched? {
        if model.item.kind == .series {
            guard let episodes = model.season?.episodes, !episodes.isEmpty else { return nil }
            return .init(title: "mark_season_watched", symbol: "checkmark.circle") { library.markWatched(episodes.map(\.shown.item)) }
        }
        let playIds = model.playOffers.map(\.libraryId)
        if playIds.contains(where: { startedShows[$0]?.isFinished == true }) {
            return .init(title: "mark_unwatched", symbol: "eye.slash") { library.markUnwatched(model.playOffers) }
        }
        return .init(title: "mark_watched", symbol: "checkmark.circle") { library.markWatched([model.item]) }
    }

    @ViewBuilder
    private var image: some View {
        let picture = CatalogImage(url: model.item.landscapeImageUrl ?? model.item.portraitImageUrl, isMainPicture: true)
            .overlay {
                LinearGradient(stops: [
                    // The buttons above it stay readable on bright pictures
                    .init(color: .black.opacity(0.4), location: 0),
                    .init(color: .clear, location: 0.5),
                    .init(color: .clear, location: 0.75),
                    .init(color: .black, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
        if width > Layout.wideWidth {
            picture.frame(height: 460)
        } else {
            // Never cut at the sides, broadcasters print the title into the image
            picture.aspectRatio(16 / 9, contentMode: .fit)
        }
    }

    @ViewBuilder
    private func seriesContent(startedShows: [String: PersistedMediathekShow]) -> some View {
        if let season = model.season, let seasonIndex = model.seasonIndex, let united = model.united {
            episodesTitle
            SeasonPicker(seasons: united.seasons, selectedIndex: seasonIndex, onPick: model.pickSeason)
                .padding(.horizontal, pageMargin)
            EpisodeList(model: model, season: season, startedShows: startedShows, choice: choice)
        } else if model.isLoading {
            PageLoadingView().padding(32)
        } else if model.error != nil {
            downloadedEpisodes(startedShows: startedShows)
        } else {
            episodesTitle
            Text("no_episodes")
                .font(.barlow(.body))
                .foregroundStyle(Color.zappSecondaryText)
                .padding(.horizontal, pageMargin)
                .padding(.top, Layout.rowTitleSpacing)
        }
    }

    private var episodesTitle: some View {
        Text("episodes")
            .font(.barlow(.title3))
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, pageMargin)
            .padding(.top, Layout.rowTopSpacing)
    }

    private var moreLikeThis: some View {
        let isPoster = model.related.showsPosters
        return CardRow(title: String(localized: "more_like_this")) {
            ForEach(model.related, id: \.libraryId) { item in
                Button {
                    onOpen(item)
                } label: {
                    CatalogCard(item: item, isPoster: isPoster)
                        .frame(width: (isPoster ? PosterCard.width : LandscapeCardSize.width) * cardSize.scale)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Without internet these can still be played.
    private func downloadedEpisodes(startedShows: [String: PersistedMediathekShow]) -> some View {
        let downloads = library.downloads.filter { $0.show.seriesId == model.item.libraryId && $0.downloadStatus == .completed }
        return ForEach(downloads) { download in
            if let item = download.show.catalogItem {
                EpisodeRow(united: UnitedEpisode(offers: [Episode(item: item)]), progress: startedShows[item.libraryId]?.progress)
            }
        }
    }
}

private struct EpisodeList: View {
    @Environment(\.pageMargin) private var pageMargin
    @ObservedObject var model: DetailsModel
    let season: UnitedSeason
    let startedShows: [String: PersistedMediathekShow]
    let choice: SourceChoice

    var body: some View {
        // Only says something if not all episodes come from the same ones
        let showsChannel = Set(season.episodes.map { $0.offers.map(\.item.source) }).count > 1
        ForEach(season.episodes, id: \.shown.item.libraryId) { episode in
            let progress = lastPlayed(of: episode.libraryIds, in: episode.libraryIds.compactMap { startedShows[$0] })?.progress
            EpisodeRow(united: episode, progress: progress, season: season.episodes, showsChannel: showsChannel, choice: choice)
                .onAppear {
                    if episode == season.episodes.loadingPoint { Task { await model.loadMoreEpisodes() } }
                }
        }
        if model.episodesFailed {
            Button("try_again") { Task { await model.loadMoreEpisodes() } }
                .sideButton()
                .padding(pageMargin)
        } else if !season.nextPages.isEmpty {
            // Usually out of view, the next page is there before
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(24)
                .id(season.title + season.nextPages.map(\.address).joined())
                .task { await model.loadMoreEpisodes() }
        }
    }
}
