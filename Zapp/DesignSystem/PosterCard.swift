import SwiftUI

/// A portrait poster. The title is part of most posters, then it is only read out.
struct PosterCard: View {
    /// In rows. Grids give their own width.
    static let width: CGFloat = 118

    let title: String
    let imageURL: URL?
    var showsTitle = false

    var body: some View {
        CatalogImage(url: imageURL, title: showsTitle ? nil : title)
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay(alignment: .bottom) {
                if showsTitle {
                    Text(title)
                        .font(.barlow(.subheadline, .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(EdgeInsets(top: 28, leading: 10, bottom: 10, trailing: 10))
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                }
            }
            .cover()
            .accessibilityElement()
            .accessibilityLabel(title)
    }
}
