import SwiftUI

enum LandscapeCardSize {
    /// In rows. Grids give their own width.
    static let width: CGFloat = 210
}

struct LandscapeCard<Picture: View>: View {
    @Environment(\.showsCardTitles) private var showsTitles
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let subtitle: String?
    var progress: Double?
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.zappSurface
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay { picture.allowsHitTesting(false).environment(\.isTitleBelow, showsTitles) }
                .overlay(alignment: .bottom) {
                    if let progress {
                        WatchProgressBar(progress: progress).padding(8)
                    }
                }
                .cover()
                .padding(.bottom, 8)
            if showsTitles {
                // Cards are narrow, so their texts stop growing early and get a second line instead
                Group {
                    Text(title)
                        .font(.barlow(.subheadline, .semibold))
                        .foregroundStyle(.white)
                    // Always takes its line, all cards of a row have to be equally high
                    Text(subtitle ?? " ")
                        .font(.barlow(.footnote))
                        .foregroundStyle(Color.zappSecondaryText)
                }
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel([title, subtitle].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(progress.map { Text($0, format: .percent.precision(.fractionLength(0))) } ?? Text(verbatim: ""))
    }
}

extension LandscapeCard where Picture == CatalogImage {
    init(title: String, subtitle: String?, imageURL: URL?, progress: Double? = nil) {
        self.init(title: title, subtitle: subtitle, progress: progress) {
            CatalogImage(url: imageURL, title: title)
        }
    }
}
