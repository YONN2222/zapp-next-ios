import SwiftUI

/// The content of one page. VoiceOver reads it as one sentence.
struct YearPageView: View {
    let review: YearInReview
    let page: YearPage

    var body: some View {
        Group {
            if page == .summary {
                YearSummary(review: review)
            } else {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(page.sentence(of: review))
            }
        }
        .multilineTextAlignment(.center)
        // A page does not scroll, so the texts stop growing early
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: 440)
        .padding(.horizontal, 28)
    }

    private var content: some View {
        VStack(spacing: 18) {
            Text(page.heading(of: review)).font(.barlow(.title3)).foregroundStyle(Color.zappSecondaryText)
            if page == .shows {
                ranking
            } else {
                if page == .series, let address = review.topSeries?.imageUrl {
                    CatalogImage(url: URL(string: address))
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .cover()
                }
                Group {
                    if page == .hours {
                        CountingNumber(value: review.seconds / 3600)
                    } else {
                        Text(page.value(of: review))
                    }
                }
                .font(.barlowHero)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
                Text(page.detail(of: review)).font(.barlow(.body))
            }
        }
    }

    private var ranking: some View {
        ForEach(Array(review.topShows.enumerated()), id: \.offset) { place, show in
            HStack(spacing: 12) {
                Text(String(place + 1)).font(.barlow(.largeTitle)).frame(width: 36)
                Text(show.title).font(.barlow(.headline)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(show.seconds.watchedTime).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText)
            }
            .multilineTextAlignment(.leading)
        }
    }
}

/// Counts up to the value. With reduced motion it simply stands there.
private struct CountingNumber: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let value: Int
    @State private var shown = 0

    var body: some View {
        Text(String(reducesMotion ? value : shown))
            .monospacedDigit()
            .task {
                let steps = 30
                for step in 1...steps {
                    guard (try? await Task.sleep(for: .milliseconds(30))) != nil else { return }
                    shown = value * step / steps
                }
            }
    }
}
