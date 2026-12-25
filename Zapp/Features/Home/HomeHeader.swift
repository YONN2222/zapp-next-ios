import SwiftUI

/// Mark, title and profile in the navigation bar of home.
struct HomeToolbar: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: .topBarLeading) { title }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { title }
        }
        ToolbarItem(placement: .topBarTrailing) { ProfileButton() }
    }

    private var title: some View {
        HStack(spacing: 10) {
            ZappMark(size: 30)
            Text("nav_home").font(.barlow(.title3))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct CategoryChips: View {
    @Environment(\.pageMargin) private var pageMargin
    let onOpen: (CatalogPage) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassGroup { HStack(spacing: 8) {
                Button("category_series") { onOpen(.series) }
                    .accessibilityIdentifier("category-series")
                Button("category_films") { onOpen(.films) }
                    .accessibilityIdentifier("category-films")
                Button("category_documentaries") { onOpen(.documentaries) }
                    .accessibilityIdentifier("category-documentaries")
            } }
            .chipButton()
            .padding(.horizontal, pageMargin)
        }
    }
}
