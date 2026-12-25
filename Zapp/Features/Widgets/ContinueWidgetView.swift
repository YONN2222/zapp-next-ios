import SwiftUI
import WidgetKit

/// The widget "Weiterschauen": one started show, or two next to each other. A tap goes on playing.
struct ContinueWidgetView: View {
    nonisolated struct Show {
        let data: WidgetData.Started
        let cover: UIImage?
    }

    let shows: [Show]
    let isWide: Bool

    var body: some View {
        if shows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("continue_watching").font(.barlow(.subheadline, .semibold))
                Text("widget_nothing_started").font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if isWide {
            HStack(spacing: 2) {
                ForEach(shows, id: \.data.id) { show in
                    if let link = AppTarget.link("started", id: show.data.id) { Link(destination: link) { card(show) } }
                }
            }
        } else {
            // A small widget has only one link
            card(shows[0]).widgetURL(AppTarget.link("started", id: shows[0].data.id))
        }
    }

    private func card(_ show: Show) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(show.data.title).font(.barlow(.subheadline, .semibold)).lineLimit(2).multilineTextAlignment(.leading)
            Text(show.data.detail).font(.barlow(.footnote)).lineLimit(1).foregroundStyle(.white.opacity(0.8))
            WatchProgressBar(progress: show.data.progress).padding(.top, 5).widgetAccentable()
        }
        .foregroundStyle(.white)
        .padding(14)
        .padding(.top, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background {
            Color.zappSurface.overlay {
                if let cover = show.cover {
                    Image(uiImage: cover).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                }
            }
        }
        .clipped()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }
}
