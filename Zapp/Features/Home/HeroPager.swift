import SwiftUI

/// The large images of home. They change by themselves until somebody looks at one more closely.
struct HeroPager: View {
    private struct Turn: Equatable {
        let id: String?
        let isRunning: Bool
    }

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var usesVoiceOver
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var playback: PlaybackStarter
    let items: [CatalogItem]
    let changesByItself: Bool
    let onOpen: (CatalogItem) -> Void
    @State private var visibleId: String?
    @State private var width: CGFloat = 0
    @State private var isTouched = false

    private var turnsPages: Bool {
        changesByItself && items.count > 1 && !isTouched && !reducesMotion && !usesVoiceOver && scenePhase == .active
    }

    /// The images left and right of the visible one.
    private var neighbours: [URL?] {
        let index = items.firstIndex { $0.libraryId == visibleId } ?? 0
        return [index + 1, index - 1].filter(items.indices.contains).map { HomeHero.imageUrl(of: items[$0], width: width) }
    }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(items, id: \.libraryId) { item in
                        HomeHero(
                            item: item,
                            isSaved: savedItems.contains(item),
                            onOpen: { onOpen(item) },
                            onPlay: { playback.play(item) },
                            onToggleSaved: { savedItems.toggle(item) }
                        )
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $visibleId)
            .onScrollPhaseChange { _, phase in isTouched = phase == .interacting }
            // The title that is visible first stays when more broadcasters answer
            .onChange(of: items.map(\.libraryId), initial: true) { _, ids in
                if !ids.contains(where: { $0 == visibleId }) { visibleId = ids.first }
            }
            .task(id: Turn(id: visibleId, isRunning: turnsPages)) { await turnPage() }
            .frame(height: HomeHero.height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .loadsPicturesAhead(neighbours, width: width)

            if items.count > 1 {
                dots
            }
        }
    }

    private func turnPage() async {
        guard turnsPages else { return }
        repeat {
            guard (try? await Task.sleep(for: .seconds(8))) != nil else { return }
        } while UIApplication.shared.isPageCovered
        let index = items.firstIndex { $0.libraryId == visibleId } ?? 0
        withAnimation(.easeInOut(duration: 0.6)) { visibleId = items[(index + 1) % items.count].libraryId }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.libraryId) { item in
                let isVisible = item.libraryId == (visibleId ?? items.first?.libraryId)
                Circle()
                    .fill(isVisible ? Color.white : Color.white.opacity(0.35))
                    .frame(width: 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
