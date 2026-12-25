import SwiftUI

/// Everything the profile has watched, by day.
struct HistoryView: View {
    @Environment(\.pageMargin) private var pageMargin
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var playback: PlaybackStarter

    var body: some View {
        List {
            ForEach(HistoryDay.days(of: history.entries)) { day in
                Section {
                    ForEach(day.entries) { row($0) }
                        .onDelete { places in places.map { day.entries[$0] }.forEach(remove) }
                        .pageRow(pageMargin)
                } header: {
                    Text(day.id, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.barlow(.title3))
                        .foregroundStyle(.white)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if history.entries.isEmpty { EmptyPage("history_empty", systemImage: "clock.arrow.circlepath") }
        }
        .background(Color.zappBackground)
        .navigationTitle("history")
    }

    private func remove(_ entry: HistoryEntry) {
        history.remove(HistoryDay.ids(removing: entry, from: history.entries))
    }

    private func row(_ entry: HistoryEntry) -> some View {
        let time = entry.start.formatted(date: .omitted, time: .shortened)
        return Button { playback.play(entry.show) } label: {
            HStack(spacing: 14) {
                ShowImage(show: PersistedMediathekShow(show: entry.show))
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(width: 130)
                    .overlay(alignment: .bottom) { WatchProgressBar(progress: entry.share).padding(7) }
                    .cover()
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title.withoutSeries(entry.seriesTitle)).font(.barlow(.headline)).lineLimit(2)
                    Text([entry.seriesTitle, time].compactMap { $0 }.joined(separator: ", "))
                        .font(.barlow(.subheadline))
                        .lineLimit(2)
                        .foregroundStyle(Color.zappSecondaryText)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                withAnimation { remove(entry) }
            } label: {
                Label("remove_from_history", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("history-entry")
    }
}
