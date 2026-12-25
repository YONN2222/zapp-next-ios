import SwiftUI

struct SearchResultRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: CatalogItem

    var body: some View {
        // With large text the picture stands above, so the words get the whole width
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))

        layout {
            CatalogImage(url: item.landscapeImageUrl ?? item.portraitImageUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(width: 130)
                .cover()
                .zoomSource(item.libraryId)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.titleBesideSeries).font(.barlow(.headline)).lineLimit(isLarge ? nil : 2)
                Text(item.facts)
                    .font(.barlow(.subheadline))
                    .lineLimit(isLarge ? nil : 2)
                    .foregroundStyle(Color.zappSecondaryText)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
