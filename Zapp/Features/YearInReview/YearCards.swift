import SwiftUI

/// Opens the pages of one year, on home and in Statistik.
struct YearCard: View {
    @Environment(\.pageMargin) private var pageMargin
    let review: YearInReview
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("year_title").font(.barlow(.largeTitle))
                    Text("year_card_text \(String(review.year))").font(.barlow(.subheadline)).foregroundStyle(Color.zappSecondaryText)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
            }
            .padding(20)
            .background(Color.zappSurface, in: .rect(cornerRadius: Layout.panelCornerRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, pageMargin)
        .padding(.top, Layout.rowTopSpacing)
        .accessibilityIdentifier("year-\(String(review.year))")
        .fullScreenCover(isPresented: $isOpen) { YearInReviewView(review: review) }
    }
}

/// The years on the page "Statistik", or one sentence if the running season has too little.
struct YearSection: View {
    @Environment(\.pageMargin) private var pageMargin
    let entries: [HistoryEntry]

    var body: some View {
        let years = YearInReview.offered(entries: entries)
        ForEach(years) { YearCard(review: $0) }
        if let year = YearInReview.cardYear(), !years.contains(where: { $0.year == year }) {
            Text("year_too_little")
                .font(.barlow(.body))
                .foregroundStyle(Color.zappSecondaryText)
                .padding(.horizontal, pageMargin)
                .padding(.top, Layout.rowTopSpacing)
        }
    }
}
