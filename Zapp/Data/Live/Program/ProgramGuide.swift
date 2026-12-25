import Combine
import Foundation

/// What is on now and next, by the ids of our channels.
/// Comes from the ARD programme. Channels it does not know only get the show that is on, from the Zapp server.
@MainActor
final class ProgramGuide: ObservableObject {
    static let shared = ProgramGuide(
        store: .standard, server: ZappAPI(),
        loadZdfPicture: { await ZdfSource().livePictureUrl() },
        asksZdf: { AppSettings.shared.channelFilter.asks(.zdf) }
    )

    @Published private(set) var broadcasts: [String: [Broadcast]] = [:]

    private let store: ProgramStore
    private let server: ZappAPI
    private let loadZdfPicture: @Sendable () async -> URL?
    private let asksZdf: () -> Bool
    /// Shows of the Zapp server, for channels without a programme.
    private var fallbacks: [String: Broadcast] = [:]
    /// Start of the show whose picture ZDF was asked for. Once is enough, also if it had none.
    private var zdfPictureAskedFor: Date?

    init(
        store: ProgramStore, server: ZappAPI,
        loadZdfPicture: @escaping @Sendable () async -> URL?,
        asksZdf: @escaping () -> Bool
    ) {
        self.store = store
        self.server = server
        self.loadZdfPicture = loadZdfPicture
        self.asksZdf = asksZdf
    }

    func current(_ channelId: String, at date: Date) -> Broadcast? {
        // The times of the broadcasters overlap a little, the one that started last is on
        broadcasts[channelId]?.last { $0.isOn(at: date) }
    }

    func next(_ channelId: String, after date: Date) -> [Broadcast] {
        Array((broadcasts[channelId] ?? []).filter { $0.start > date }.prefix(5))
    }

    /// Cheap if everything is known, so the pages call it every minute.
    func refresh(_ channelIds: [String], now: Date = Date()) async {
        var found = await programme(of: channelIds, on: ProgramStore.days(around: now), now: now)

        let missing = channelIds.filter { id in
            let known = found[id] ?? []
            let isGap = known.contains { $0.end <= now } && known.contains { $0.start > now }
            return !isGap && !known.contains { $0.isOn(at: now) }
        }
        await loadFallbacks(for: missing.filter { fallbacks[$0]?.isOn(at: now) != true })
        for id in missing {
            if let fallback = fallbacks[id], fallback.isOn(at: now) { found[id, default: []].append(fallback) }
        }
        if !Task.isCancelled && found != broadcasts { broadcasts = found }
    }

    /// The programme of one calendar day, for the page with the whole programme.
    func programme(of channelIds: [String], on day: Date, now: Date = Date()) async -> [String: [Broadcast]] {
        await programme(of: channelIds, on: [ProgramStore.name(of: day)], now: now)
    }

    private func programme(of channelIds: [String], on names: [String], now: Date) async -> [String: [Broadcast]] {
        var days: [ProgramDay] = []
        for name in names {
            if let day = await store.day(name, now: now) { days.append(day) }
        }
        return Dictionary(uniqueKeysWithValues: channelIds.map { ($0, ProgramChannel.byId[$0]?.broadcasts(in: days) ?? []) })
    }

    private func loadFallbacks(for channelIds: [String]) async {
        if channelIds.isEmpty { return }
        let server = server
        await withTaskGroup(of: (String, Broadcast?).self) { group in
            for id in channelIds {
                group.addTask { (id, try? await server.currentShow(of: id)) }
            }
            for await (id, show) in group { fallbacks[id] = show }
        }
        if channelIds.contains("zdf"), asksZdf(), let show = fallbacks["zdf"], show.start != zdfPictureAskedFor {
            zdfPictureAskedFor = show.start
            fallbacks["zdf"]?.pictureUrl = await loadZdfPicture()
        }
    }
}
