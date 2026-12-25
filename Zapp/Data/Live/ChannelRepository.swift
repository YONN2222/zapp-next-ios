import Combine
import Foundation
import OSLog

/// The live channels with the order and the names of the profile.
@MainActor
final class ChannelRepository: ObservableObject {
    @Published private var known: [Channel]
    private let settings: AppSettings
    private var subscription: AnyCancellable?

    init(settings: AppSettings) {
        self.settings = settings
        guard let url = Bundle.main.url(forResource: "channels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let channels = try? JSONDecoder().decode([Channel].self, from: data) else {
            fatalError("channels.json is missing or broken")
        }
        known = channels
        subscription = settings.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    /// In the default order.
    var ids: [String] { known.map(\.id) }

    /// Also those that are hidden or switched off.
    var all: [Channel] {
        settings.liveChannels.ordered(ids).compactMap(channel)
    }

    var channels: [Channel] {
        let filter = settings.channelFilter
        return settings.liveChannels.visible(ids).filter { filter.shows(liveId: $0) }.compactMap(channel)
    }

    /// What the live page shows with this filter.
    func shown(by filter: LiveFilter) -> [Channel] {
        let channels = channels
        let ids = LiveChannels.filtered(
            channels.map(\.id), by: filter, favorites: settings.liveFavorites.keys, chosen: settings.liveRegions.keys
        )
        return channels.filter { ids.contains($0.id) }
    }

    func channel(_ id: String) -> Channel? {
        guard var channel = known.first(where: { $0.id == id }) else { return nil }
        channel.name = settings.liveNames.texts[id] ?? channel.defaultName
        return channel
    }

    /// An empty name gives the channel its own one back.
    func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOwnName = name.isEmpty || name == known.first { $0.id == id }?.defaultName
        settings.liveNames.texts[id] = isOwnName ? nil : name
    }

    /// The addresses of the streams change from time to time.
    func refresh() async {
        do {
            let addresses = try await ZappAPI().streamAddresses()
            for index in known.indices {
                if let address = addresses[known[index].id] { known[index].stream_url = address }
            }
        } catch {
            Logger(subsystem: "com.yonn2222.Zapp", category: "ChannelRepository")
                .error("Could not load the stream addresses: \(String(describing: error))")
        }
    }
}
