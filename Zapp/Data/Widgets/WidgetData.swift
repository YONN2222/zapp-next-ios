import Foundation

/// What the app writes for its widgets. They run on their own and only see this folder.
nonisolated struct WidgetData: Codable, Equatable, Sendable {
    nonisolated struct Started: Codable, Equatable, Identifiable, Sendable {
        /// Library id, for the link.
        let id: String
        let title: String
        let detail: String
        /// From 0 to 1.
        let progress: Double
        /// Name of a file in the folder.
        var cover: String?
    }

    nonisolated struct Channel: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        var shows: [Broadcast] = []

        func show(at date: Date) -> Broadcast? { shows.last { $0.isOn(at: date) } }
    }

    static let startedCount = 2
    static let channelCount = 3
    private static let fileName = "widgets.json"

    var started: [Started] = []
    var channels: [Channel] = []

    /// Without data of the app, for example before its first start.
    static let standard = WidgetData(channels: [
        Channel(id: "das_erste", name: "Das Erste"), Channel(id: "arte", name: "ARTE"), Channel(id: "dreisat", name: "3sat")
    ])

    /// Nil if the app was signed without a shared folder. AltStore gives the group another name.
    static var sharedFolder: URL? {
        let renamed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        return (renamed + ["group.com.yonn2222.Zapp"]).lazy
            .compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
            .first?.appending(path: "Widgets")
    }

    static func read(from folder: URL) -> WidgetData? {
        guard let data = try? Data(contentsOf: folder.appending(path: fileName)) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }

    /// Also removes covers nobody needs any more.
    func write(to folder: URL, covers: [String: Data]) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, data) in covers { try data.write(to: folder.appending(path: name), options: .atomic) }
        try JSONEncoder().encode(self).write(to: folder.appending(path: Self.fileName), options: .atomic)
        let needed = started.compactMap(\.cover) + [Self.fileName]
        for name in try manager.contentsOfDirectory(atPath: folder.path) where !needed.contains(name) {
            try manager.removeItem(at: folder.appending(path: name))
        }
    }

    /// Now and whenever another show starts, so the widget changes without waking anybody.
    func changes(from now: Date, until end: Date) -> [Date] {
        let dates = channels.flatMap(\.shows).flatMap { [$0.start, $0.end] }.filter { $0 > now && $0 < end }
        return [now] + Set(dates).sorted()
    }
}
