import SwiftUI

/// Page of a video that is only known from the classic search.
struct MediathekDetailView: View {
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var playback: PlaybackStarter
    @Environment(\.pageMargin) private var pageMargin
    let show: MediathekShow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CatalogImage(frameOfVideo: show.preferredThumbnailURL)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .cover()
                VStack(alignment: .leading, spacing: 6) {
                    Text(show.title).font(.barlow(.largeTitle)).accessibilityAddTraits(.isHeader)
                    if show.topic != show.title { Text(show.topic).font(.barlow(.title3)) }
                    Text(show.facts()).font(.barlow(.callout)).foregroundStyle(Color.zappSecondaryText)
                }
                Button { playback.play(show) } label: {
                    Label("play", systemImage: "play.fill")
                }
                .mainButton()
                DownloadButton(showIds: [show.id]) { show }
                if let description = show.description {
                    Text(description).font(.barlow(.body))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, pageMargin)
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .background(Color.zappBackground)
        .navigationTitle(show.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SaveButton(isSaved: savedItems.contains(show.id), title: { SavedTitle(show: show) }) { savedItems.toggle(show) }
            }
            ToolbarItem(placement: .primaryAction) {
                DetailsMenu(title: { SavedTitle(show: show) }, address: show.websiteUrl)
            }
        }
    }
}
