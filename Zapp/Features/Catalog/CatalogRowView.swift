import SwiftUI

struct CatalogRowView: View {
    @Environment(\.cardSize) private var cardSize
    let row: CatalogRow
    let nextRows: [CatalogRow]
    let onOpen: (CatalogItem) -> Void
    let onShowAll: (CatalogRow) -> Void
    @State private var width: CGFloat = 0

    /// The page behind "Alle anzeigen" has the rest.
    private var shownItems: [CatalogItem] { Array(row.items.prefix(HomeFilter.shared.rules.maximumTitles)) }

    private var hasMore: Bool {
        !row.nextPages.isEmpty || CGFloat(row.items.count) * (cardWidth(row) + Layout.itemSpacing) > width
    }

    var body: some View {
        let isPoster = row.showsPosters
        let cardWidth = cardWidth(row)

        CardRow(title: row.title, onShowAll: hasMore ? { onShowAll(row) } : nil) {
            ForEach(Array(shownItems.enumerated()), id: \.element.libraryId) { index, item in
                Button {
                    onOpen(item)
                } label: {
                    CatalogCard(item: item, isPoster: isPoster, showsExpiry: row.id == CatalogRow.expiringId)
                        .frame(width: cardWidth)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("card-\(item.kind.rawValue)")
                .loadsPicturesAhead(
                    shownItems[(index + 1)...].prefix(cardsOnScreen(row)).map { $0.coverUrl(isPoster: isPoster) },
                    width: cardWidth,
                    mobileDataLimit: 2
                )
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background {
            ForEach(nextRows) { next in
                Color.clear.loadsPicturesAhead(firstCovers(of: next), width: self.cardWidth(next))
            }
        }
    }

    /// Posters are narrower than landscape images.
    private func cardWidth(_ row: CatalogRow) -> CGFloat {
        (row.showsPosters ? PosterCard.width : LandscapeCardSize.width) * cardSize.scale
    }

    private func cardsOnScreen(_ row: CatalogRow) -> Int {
        Int((width / (cardWidth(row) + Layout.itemSpacing)).rounded(.up))
    }

    /// Those that are visible as soon as the row is.
    private func firstCovers(of row: CatalogRow) -> [URL?] {
        let isPoster = row.showsPosters
        return row.items.prefix(cardsOnScreen(row)).map { $0.coverUrl(isPoster: isPoster) }
    }
}
