import SwiftUI
import WidgetKit

/// The widget "Jetzt live": the first channel, or three of them below each other. A tap opens the channel.
struct LiveWidgetView: View {
    let channels: [WidgetData.Channel]
    let date: Date
    let isWide: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle().fill(Color.zappSignal).frame(width: 8, height: 8)
                Text("live_now").font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText)
            }
            .widgetAccentable()
            if isWide {
                ForEach(channels) { channel in
                    if let link = AppTarget.link("channel", id: channel.id) { Link(destination: link) { row(channel) } }
                }
            } else if let channel = channels.first {
                Spacer(minLength: 0)
                single(channel)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .widgetURL(isWide ? nil : channels.first.flatMap { AppTarget.link("channel", id: $0.id) })
    }

    private func single(_ channel: WidgetData.Channel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            let show = channel.show(at: date)
            Text(channel.name).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText).lineLimit(1)
            Text(show?.title ?? channel.name).font(.barlow(.headline)).lineLimit(3)
            if let show { Text(end(of: show)).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText) }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ channel: WidgetData.Channel) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            let show = channel.show(at: date)
            Text(channel.name).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText).frame(width: 76, alignment: .leading)
            Text(show?.title ?? "").font(.barlow(.subheadline, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            if let show { Text(show.end, format: .dateTime.hour().minute()).font(.barlow(.footnote)).foregroundStyle(Color.zappSecondaryText) }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private func end(of show: Broadcast) -> String {
        String(localized: "until_time \(show.end.formatted(date: .omitted, time: .shortened))")
    }
}
