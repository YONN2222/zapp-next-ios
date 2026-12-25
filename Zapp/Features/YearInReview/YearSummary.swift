import SwiftUI

/// The last page, with the picture to share.
struct YearSummary: View {
    @Environment(\.pictureLoader) private var loader
    let review: YearInReview
    @State private var showsTitles = true
    @State private var picture: Image?

    var body: some View {
        // Scrolls only if it does not fit
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }.scrollIndicators(.hidden)
        }
        .task(id: showsTitles) {
            var cover: UIImage?
            if let url = review.coverUrl { cover = try? await loader.picture(.image(url), pixelWidth: 400) }
            if !Task.isCancelled { picture = Self.picture(of: review, showsTitles: showsTitles, cover: cover).map { Image(uiImage: $0) } }
        }
    }

    private var content: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Text(YearPage.summary.heading(of: review)).font(.barlow(.largeTitle))
                YearLines(review: review, showsTitles: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(YearPage.summary.sentence(of: review))
            Toggle("year_titles_on_picture", isOn: $showsTitles)
                .toggleStyle(.grey)
                .padding(16)
                .background(Color.zappSurface, in: .rect(cornerRadius: Layout.panelCornerRadius))
            if let picture {
                let name = YearPage.summary.heading(of: review)
                ShareLink(item: picture, preview: SharePreview(name, image: picture)) {
                    Label("share", systemImage: "square.and.arrow.up")
                }
                .mainButton()
                .accessibilityIdentifier("year-share")
            }
        }
        .padding(.vertical, 12)
    }

    /// 1080 x 1920 pixels.
    static func picture(of review: YearInReview, showsTitles: Bool, cover: UIImage?) -> UIImage? {
        let renderer = ImageRenderer(content: YearShareCard(review: review, showsTitles: showsTitles, cover: cover))
        renderer.scale = 3
        return renderer.uiImage
    }
}

private struct YearLines: View {
    let review: YearInReview
    let showsTitles: Bool

    var body: some View {
        VStack(spacing: 8) {
            ForEach(YearPage.summaryLines(of: review, showsTitles: showsTitles), id: \.heading) { line in
                VStack(spacing: 0) {
                    Text(line.heading).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText)
                    Text(line.value).font(.barlow(.headline)).lineLimit(4)
                }
            }
        }
    }
}

extension YearInReview {
    /// Gives the pages their colours.
    var coverUrl: URL? { (topSeries?.imageUrl ?? topShows.first?.imageUrl).flatMap { URL(string: $0) } }
}

extension View {
    /// Only the colours of a cover are left, behind dark frosted glass.
    func frostedCover() -> some View {
        saturation(1.3)
            .blur(radius: 60, opaque: true)
            // Dark enough for white text also behind a white cover
            .overlay(Color.black.opacity(0.7))
            .background(Color.zappBackground)
    }
}

/// The shared picture. Of the cover only the colours, it belongs to the broadcaster.
private struct YearShareCard: View {
    let review: YearInReview
    let showsTitles: Bool
    let cover: UIImage?

    var body: some View {
        VStack(spacing: 14) {
            Text(YearPage.summary.heading(of: review)).font(.barlow(.largeTitle)).lineLimit(1).minimumScaleFactor(0.7)
            YearLines(review: review, showsTitles: showsTitles)
                .frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                Image(.Icons.zapp).resizable().scaledToFit().frame(width: 24, height: 24)
                Text(verbatim: "Zapp Next").font(.barlow(.title3))
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(32)
        .frame(width: 360, height: 640)
        .background {
            if let cover { Image(uiImage: cover).resizable().scaledToFill().frame(width: 360, height: 640).clipped().frostedCover() }
        }
        .background(.black)
    }
}
