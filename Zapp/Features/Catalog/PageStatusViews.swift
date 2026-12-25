import SwiftUI

struct PageLoadingView: View {
    var body: some View {
        ProgressView().controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Calm shapes where the rows of a page will be.
struct PagePlaceholder: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.pageMargin) private var pageMargin
    var showsHero = false
    @State private var isBright = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHero {
                LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom).frame(height: HomeHero.height)
            }
            ForEach(0..<4, id: \.self) { _ in row }
        }
        .foregroundStyle(.white)
        .opacity(isBright || reducesMotion ? 0.11 : 0.06)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .onAppear {
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { isBright = true }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("player_loading"))
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: Layout.rowTitleSpacing) {
            Capsule().frame(width: 150, height: 18)
            HStack(spacing: Layout.itemSpacing) {
                ForEach(0..<10, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Layout.coverCornerRadius, style: .continuous)
                        .frame(width: PosterCard.width, height: PosterCard.width * 4 / 3)
                }
            }
        }
        .padding(.leading, pageMargin)
        .padding(.top, Layout.rowTopSpacing)
    }
}

struct PageErrorView: View {
    let onRetry: () -> Void

    var body: some View {
        EmptyPage("catalog_unavailable", systemImage: "wifi.exclamationmark") {
            Button("try_again", action: onRetry).sideButton().fixedSize()
        }
    }
}

/// Says in one sentence why there is nothing here.
struct EmptyPage<Actions: View>: View {
    private let text: LocalizedStringKey
    private let systemImage: String
    private let actions: Actions

    init(_ text: LocalizedStringKey, systemImage: String, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.text = text
        self.systemImage = systemImage
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Image(systemName: systemImage).font(.system(size: 40)).foregroundStyle(.secondary).accessibilityHidden(true)
        } description: {
            Text(text).font(.barlow(.body))
        } actions: {
            actions
        }
    }
}
