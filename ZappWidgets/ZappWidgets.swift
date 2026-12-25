import SwiftUI
import WidgetKit

@main
struct ZappWidgets: WidgetBundle {
    var body: some Widget {
        ContinueWidget()
        LiveWidget()
    }
}

/// Goes on with the shows that were started last.
struct ContinueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "continue", provider: ContinueProvider()) { entry in
            ContinueWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("continue_watching")
        .description("widget_continue_text")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

/// What is on the first channels of the user.
struct LiveWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "live", provider: LiveProvider()) { entry in
            LiveWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("live_now")
        .description("widget_live_text")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct ContinueWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ContinueEntry

    var body: some View {
        ContinueWidgetView(shows: entry.shows, isWide: family == .systemMedium)
            .containerBackground(.black, for: .widget)
    }
}

private struct LiveWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LiveEntry

    var body: some View {
        LiveWidgetView(channels: entry.channels, date: entry.date, isWide: family == .systemMedium)
            .containerBackground(.black, for: .widget)
    }
}
