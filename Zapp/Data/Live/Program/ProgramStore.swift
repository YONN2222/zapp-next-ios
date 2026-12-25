import Foundation
import OSLog

/// Loads the programme of single days: from memory, from disk or from the ARD. An answer counts for an hour.
actor ProgramStore {
    static let standard = ProgramStore(client: .live, directory: .cachesDirectory.appending(path: "Program"))

    private static let lifetime: TimeInterval = 60 * 60
    private static let pauseAfterFailure: TimeInterval = 60

    nonisolated let directory: URL
    private let client: HTTPClient
    private var days: [String: ProgramDay] = [:]
    private var failures: [String: Date] = [:]
    private var running: [String: Task<ProgramDay?, Never>] = [:]

    init(client: HTTPClient, directory: URL) {
        self.client = client
        self.directory = directory
    }

    /// A broadcast day starts at about 5:30. Around that time two days are needed, and also late in the
    /// evening to know what comes next.
    static func days(around date: Date) -> [String] {
        let hours = [-7.5, -2.5, 2]
        return hours.map { name(of: date.addingTimeInterval($0 * 3600)) }.reduce(into: []) { names, name in
            if !names.contains(name) { names.append(name) }
        }
    }

    /// For example "2026-12-24", as the programme is asked for.
    static func name(of date: Date) -> String {
        var style = Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: "Europe/Berlin") ?? .current)
        style = style.year().month().day()
        return date.formatted(style)
    }

    /// The last known state if the server can not be reached, nil if there is none. `name` is like "2026-12-24".
    func day(_ name: String, now: Date) async -> ProgramDay? {
        if let task = running[name] { return await task.value }
        let task = Task { await load(name, now: now) }
        running[name] = task
        let day = await task.value
        running[name] = nil
        return day
    }

    private func load(_ name: String, now: Date) async -> ProgramDay? {
        let known = days[name] ?? read(name)
        days[name] = known
        if let known, now.timeIntervalSince(known.loadedAt) < Self.lifetime { return known }
        if let failure = failures[name], now.timeIntervalSince(failure) < Self.pauseAfterFailure { return known }
        do {
            let answer: ArdProgram = try await client.decoded(from: "https://programm-api.ard.de/program/api/program?day=\(name)")
            // There is always something on, so this is a fault that must not replace a good day
            guard !answer.channels.isEmpty else { throw URLError(.zeroByteResource) }
            let day = answer.day(loadedAt: now)
            days[name] = day
            try save(day, name)
            return day
        } catch {
            failures[name] = now
            Logger(subsystem: "com.yonn2222.Zapp", category: "ProgramStore")
                .error("Could not load the programme of \(name): \(String(describing: error))")
            return known
        }
    }

    private func file(_ name: String) -> URL {
        directory.appending(path: "\(name).json")
    }

    private func read(_ name: String) -> ProgramDay? {
        guard let data = try? Data(contentsOf: file(name)) else { return nil }
        return try? JSONDecoder().decode(ProgramDay.self, from: data)
    }

    private func save(_ day: ProgramDay, _ name: String) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(day).write(to: file(name), options: .atomic)
        // The names are dates, so the oldest come first. A week and yesterday are enough
        let names = try manager.contentsOfDirectory(atPath: directory.path).sorted()
        for old in names.dropLast(9) { try manager.removeItem(at: directory.appending(path: old)) }
    }

    func totalBytes() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }.reduce(0, +)
    }

    func removeAll() throws {
        days = [:]
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }
}
