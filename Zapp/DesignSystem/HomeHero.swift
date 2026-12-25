import SwiftUI

/// Large image of one title at the top of the home page.
struct HomeHero: View {
    static let height: CGFloat = 630

    @Environment(\.pageMargin) private var pageMargin
    let item: CatalogItem
    let isSaved: Bool
    let onOpen: () -> Void
    let onPlay: () -> Void
    let onToggleSaved: () -> Void
    @State private var width: CGFloat = 0

    // A portrait image would be cut off too much on wide screens
    private var isWide: Bool { width > Layout.wideWidth }
    private var hasTitleInPicture: Bool { item.hasTitleInPoster && !isWide }

    static func imageUrl(of item: CatalogItem, width: CGFloat) -> URL? {
        width > Layout.wideWidth ? item.landscapeImageUrl : item.portraitImageUrl ?? item.landscapeImageUrl
    }

    var body: some View {
        ZStack(alignment: .top) {
            image
            LinearGradient(stops: [
                .init(color: .black.opacity(0.75), location: 0),
                // Header and chips end here and must stay readable on bright images
                .init(color: .black.opacity(0.4), location: 0.26),
                .init(color: .clear, location: 0.4),
                .init(color: .clear, location: 0.62),
                .init(color: .black, location: 0.82)
            ], startPoint: .top, endPoint: .bottom)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height, alignment: .top)
        .clipped()
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .overlay(alignment: isWide ? .bottomLeading : .bottom) {
            if isWide { wideContent } else { narrowContent }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder
    private var image: some View {
        if isWide {
            CatalogImage(url: Self.imageUrl(of: item, width: width))
        } else {
            // Of a 16:9 picture only the middle is visible in 3:4
            CatalogImage(url: Self.imageUrl(of: item, width: width), alignment: .top, visibleShare: item.portraitImageUrl == nil ? 27 / 64 : 1)
                .aspectRatio(3 / 4, contentMode: .fit)
                // Keeps the full width even where the image is taller than the hero
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var narrowContent: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                if !hasTitleInPicture {
                    Text(item.title).font(.barlowHero).lineLimit(3).minimumScaleFactor(0.6)
                }
                Text(item.facts).font(.barlow(.callout))
            }
            .multilineTextAlignment(.center)
            .modifier(openAction)

            // Below each other where large text would be cut off
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Layout.itemSpacing) { buttons }
                VStack(spacing: Layout.itemSpacing) { buttons }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, pageMargin)
    }

    private var wideContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.barlow(.largeTitle)).lineLimit(2)
                Text(item.facts).font(.barlow(.callout))
                if let description = item.description {
                    Text(description.withoutEmptyLines)
                        .font(.barlow(.body))
                        .lineLimit(2)
                        .foregroundStyle(Color.zappSecondaryText)
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .modifier(openAction)

            HStack(spacing: Layout.itemSpacing) { buttons }
                .frame(maxWidth: 400)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, pageMargin)
    }

    /// The image itself is no button, so VoiceOver opens the page from the texts.
    private var openAction: some ViewModifier {
        HeroAccessibility(label: "\(item.title), \(item.facts)", onOpen: onOpen)
    }

    @ViewBuilder
    private var buttons: some View {
        Button(action: onPlay) {
            Label("play", systemImage: "play.fill")
        }
        .mainButton()
        .accessibilityIdentifier("hero-play")
        SaveButton(isSaved: isSaved, title: { SavedTitle(item: item) }, action: onToggleSaved)
            .sideButton()
            .accessibilityIdentifier("hero-save")
    }
}

private struct HeroAccessibility: ViewModifier {
    let label: String
    let onOpen: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onOpen)
            .accessibilityIdentifier("hero-open")
    }
}

#Preview {
    ScrollView {
        HomeHero(
            item: CatalogItem(id: "1", source: .ard, kind: .series, title: "Westend Girl", subtitle: "Thriller-Serie", channel: "WDR"),
            isSaved: false, onOpen: {}, onPlay: {}, onToggleSaved: {}
        )
    }
    .background(.black)
    .ignoresSafeArea()
    .environmentObject(CollectionStore(storage: UserDefaults.standard, ownRows: OwnRowStore(defaults: .standard)))
}
