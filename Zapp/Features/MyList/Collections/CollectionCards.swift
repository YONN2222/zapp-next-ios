import SwiftUI

/// The collections of Meine Liste, with a card for a new one.
struct CollectionsRow: View {
    @EnvironmentObject private var collections: CollectionStore
    @Environment(\.cardSize) private var cardSize
    let onNavigate: (CatalogRoute) -> Void
    @State private var isNaming = false

    var body: some View {
        CardRow(title: String(localized: "collections")) {
            ForEach(collections.collections) { collection in
                Button { onNavigate(.collection(collection.id)) } label: {
                    CollectionCard(collection: collection)
                }
                .buttonStyle(.plain)
                .frame(width: LandscapeCardSize.width * cardSize.scale)
                .accessibilityIdentifier("collection")
            }
            if !collections.isFull {
                Button { isNaming = true } label: {
                    LandscapeCard(title: String(localized: "new_collection"), subtitle: nil) {
                        Image(systemName: "plus").foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .frame(width: LandscapeCardSize.width * cardSize.scale)
                .accessibilityIdentifier("new-collection")
            }
        }
        .nameAlert("new_collection", placeholder: "collection_name", isPresented: $isNaming) { _ = collections.create(name: $0) }
    }
}

/// Up to 4 covers as a tile, the name and the number of shows.
struct CollectionCard: View {
    let collection: ShowCollection

    var body: some View {
        let shows = Array(collection.sortedShows.prefix(4))
        LandscapeCard(title: collection.name, subtitle: String(localized: "\(collection.shows.count) titles")) {
            VStack(spacing: 2) {
                ForEach(0..<2, id: \.self) { line in
                    HStack(spacing: 2) {
                        ForEach(0..<2, id: \.self) { column in
                            let index = line * 2 + column
                            if shows.indices.contains(index) {
                                cover(shows[index])
                            } else {
                                Color.zappSurface
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cover(_ title: SavedTitle) -> some View {
        switch title.content {
        case .item(let item): CatalogImage(url: item.landscapeImageUrl ?? item.portraitImageUrl)
        case .show(let show): ShowImage(show: PersistedMediathekShow(show: show))
        }
    }
}
