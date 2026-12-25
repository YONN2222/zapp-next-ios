import UIKit
import WidgetKit

nonisolated struct ContinueEntry: TimelineEntry {
    let date: Date
    let shows: [ContinueWidgetView.Show]
}

/// Only changes when the app writes something new.
nonisolated struct ContinueProvider: TimelineProvider {
    func placeholder(in context: Context) -> ContinueEntry {
        ContinueEntry(date: .now, shows: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (ContinueEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ContinueEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .never))
    }

    private func entry() -> ContinueEntry {
        let folder = WidgetData.sharedFolder
        let started = folder.flatMap { WidgetData.read(from: $0) }?.started ?? []
        let shows = started.map { show in
            let cover = show.cover.flatMap { name in folder.flatMap { UIImage(contentsOfFile: $0.appending(path: name).path) } }
            return ContinueWidgetView.Show(data: show, cover: cover)
        }
        return ContinueEntry(date: .now, shows: shows)
    }
}

nonisolated struct LiveEntry: TimelineEntry {
    let date: Date
    let channels: [WidgetData.Channel]
}

/// The app knows the programme of the day. If it was not opened for long the widget asks for it, four times a day.
nonisolated struct LiveProvider: TimelineProvider {
    private static let hoursAhead: TimeInterval = 6 * 3600

    func placeholder(in context: Context) -> LiveEntry {
        LiveEntry(date: .now, channels: WidgetData.standard.channels)
    }

    func getSnapshot(in context: Context, completion: @escaping (LiveEntry) -> Void) {
        completion(LiveEntry(date: .now, channels: known.channels))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LiveEntry>) -> Void) {
        // The system waits for exactly one call
        nonisolated(unsafe) let completion = completion
        Task {
            let now = Date.now
            let end = now.addingTimeInterval(Self.hoursAhead)
            let data = await completed(known, now: now, end: end)
            let entries = data.changes(from: now, until: end).map { LiveEntry(date: $0, channels: data.channels) }
            completion(Timeline(entries: entries, policy: .after(end)))
        }
    }

    private var known: WidgetData {
        guard let folder = WidgetData.sharedFolder, let data = WidgetData.read(from: folder), !data.channels.isEmpty else { return .standard }
        return data
    }

    /// Loads the programme if a channel that has one does not know it until the end.
    private func completed(_ data: WidgetData, now: Date, end: Date) async -> WidgetData {
        let isMissing = data.channels.contains { channel in
            ProgramChannel.byId[channel.id] != nil && !channel.shows.contains { $0.end >= end }
        }
        guard isMissing else { return data }
        let store = ProgramStore(client: .live, directory: .cachesDirectory.appending(path: "Program"))
        var days: [ProgramDay] = []
        for name in ProgramStore.days(around: now) {
            if let day = await store.day(name, now: now) { days.append(day) }
        }
        var data = data
        for index in data.channels.indices {
            let shows = ProgramChannel.byId[data.channels[index].id]?.broadcasts(in: days).filter { $0.end > now } ?? []
            if !shows.isEmpty { data.channels[index].shows = shows }
        }
        return data
    }
}
