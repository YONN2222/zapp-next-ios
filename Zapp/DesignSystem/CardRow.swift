import SwiftUI

/// A heading with cards that scroll sideways under the edge of the screen.
struct CardRow<Cards: View>: View {
    @Environment(\.pageMargin) private var pageMargin
    private let title: String
    private let onShowAll: (() -> Void)?
    private let cards: Cards

    /// The heading is only a button if there is more to show than fits.
    init(title: String, onShowAll: (() -> Void)? = nil, @ViewBuilder cards: () -> Cards) {
        self.title = title
        self.onShowAll = onShowAll
        self.cards = cards()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.rowTitleSpacing) {
            heading
                .foregroundStyle(.white)
                .padding(.horizontal, pageMargin)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Layout.itemSpacing) {
                    cards
                }
                .padding(.horizontal, pageMargin)
            }
        }
        .padding(.top, Layout.rowTopSpacing)
    }

    @ViewBuilder
    private var heading: some View {
        if let onShowAll {
            Button(action: onShowAll) {
                HStack(spacing: 4) {
                    Text(title).font(.barlow(.title3)).lineLimit(2).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right")
                }
                // The heading is lower than a finger needs
                .contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(title), \(String(localized: "show_all"))"))
        } else {
            Text(title).font(.barlow(.title3))
        }
    }
}

#Preview {
    ScrollView {
        CardRow(title: "Weiterschauen") {
            LandscapeCard(title: "Westend Girl", subtitle: "Folge 1, noch 16 Min.", imageURL: nil, progress: 0.62)
                .frame(width: LandscapeCardSize.width)
        }
        CardRow(title: "Serien", onShowAll: {}) {
            ForEach(0..<6) { _ in PosterCard(title: "Sherlock", imageURL: nil).frame(width: PosterCard.width) }
        }
    }
    .background(.black)
}
