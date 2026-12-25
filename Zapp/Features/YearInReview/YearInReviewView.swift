import SwiftUI

/// The pages of one year like stories: tap right or left, hold to pause.
struct YearInReviewView: View {
    private static let secondsPerPage = 6.0
    private static let longestTap: TimeInterval = 0.3

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var usesVoiceOver
    let review: YearInReview
    @State private var index = 0
    /// Of the running page, from 0 to 1.
    @State private var progress = 0.0
    @State private var width: CGFloat = 0
    @State private var touchStart: Date?
    @GestureState private var isHeld = false

    private var pages: [YearPage] { YearPage.pages(of: review) }
    private var page: YearPage { pages[min(index, pages.count - 1)] }

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(.rect)
                .gesture(touch)
                .accessibilityHidden(true)
            YearPageView(review: review, page: page)
                // Only the last page has something to tap, on the others a tap turns the page
                .allowsHitTesting(page == .summary)
                .id(page)
                .transition(reducesMotion ? .identity : .opacity.combined(with: .offset(y: 24)))
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.5), value: index)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .safeAreaInset(edge: .top) { header }
        .safeAreaInset(edge: .bottom) {
            if usesVoiceOver { stepButtons }
        }
        .background { background }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .task(id: index) { await run() }
        .accessibilityAction(.escape) { dismiss() }
    }

    /// The colour comes from the covers behind strongly frosted glass.
    private var background: some View {
        let ofShows = review.topShows.first?.imageUrl.flatMap { URL(string: $0) }
        return CatalogImage(url: page == .shows ? ofShows : review.coverUrl)
            .frostedCover()
            .ignoresSafeArea()
    }

    private var header: some View {
        VStack(alignment: .trailing, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(pages.indices, id: \.self) { line in
                    WatchProgressBar(progress: line < index ? 1 : line == index ? progress : 0)
                }
            }
            .accessibilityHidden(true)
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .roundButton()
                .accessibilityLabel(Text("close"))
                .accessibilityIdentifier("year-close")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// With VoiceOver the pages do not move by themselves.
    private var stepButtons: some View {
        HStack(spacing: Layout.itemSpacing) {
            Button("year_previous") { turn(by: -1) }.disabled(index == 0)
            Button("year_next") { turn(by: 1) }.disabled(index == pages.count - 1)
        }
        .sideButton()
        .padding(16)
    }

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isHeld) { _, isHeld, _ in isHeld = true }
            .onChanged { value in touchStart = touchStart ?? value.time }
            .onEnded { value in
                if value.time.timeIntervalSince(touchStart ?? value.time) < Self.longestTap {
                    turn(by: value.location.x < width / 3 ? -1 : 1)
                }
                touchStart = nil
            }
    }

    private func turn(by step: Int) {
        let next = min(max(index + step, 0), pages.count - 1)
        if next == index { return }
        progress = 0
        index = next
    }

    private func run() async {
        let step = 0.05
        while progress < 1 {
            guard (try? await Task.sleep(for: .seconds(step))) != nil else { return }
            if !isHeld && !usesVoiceOver && !reducesMotion { progress += step / Self.secondsPerPage }
        }
        turn(by: 1)
    }
}
