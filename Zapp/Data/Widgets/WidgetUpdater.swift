import Combine
import OSLog
import UIKit
import WidgetKit

/// Gives the widgets new data when the app is left and when the profile changes.
final class WidgetUpdater {
    static let shared = WidgetUpdater()

    private var subscriptions = Set<AnyCancellable>()

    /// Called once when the app starts.
    func start() {
        let isLeft = NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification).map { _ in }
        // A child must not see on the home screen what the profile before has watched
        let isChanged = ProfileStore.shared.$session.dropFirst().map { _ in }
        isLeft.merge(with: isChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { await self?.update() }
            }
            .store(in: &subscriptions)
    }

    private func update() async {
        guard let folder = WidgetData.sharedFolder else { return }
        do {
            try await Self.write(ProfileStore.shared.session, to: folder) { address in
                try? await PictureLoader.shared.picture(
                    .image(PictureSizes.address(address, pixelWidth: 500)), pixelWidth: 500
                ).jpegData(compressionQuality: 0.8)
            }
        } catch {
            Logger(subsystem: "com.yonn2222.Zapp", category: "WidgetUpdater")
                .error("Could not write the data of the widgets: \(String(describing: error))")
        }
    }

    /// Covers can take minutes while a server wants a break. Until then nothing of the profile before may stay.
    static func write(_ session: ProfileSession, to folder: URL, loadCover: (URL) async -> Data?) async throws {
        var data = Self.data(
            started: session.library.continueWatching, channels: session.channels.channels,
            shows: ProgramGuide.shared.broadcasts, isKids: session.isKids
        )
        if WidgetData.read(from: folder)?.started.map(\.id) != data.started.map(\.id) {
            try data.write(to: folder, covers: [:])
            WidgetCenter.shared.reloadAllTimelines()
        }

        var covers: [String: Data] = [:]
        for index in data.started.indices {
            let show = session.library.startedShows.first { $0.apiId == data.started[index].id }?.show
            guard let address = show?.imageUrl.flatMap({ URL(string: $0) }),
                  let cover = await loadCover(address) else { continue }
            data.started[index].cover = "cover\(index).jpg"
            covers["cover\(index).jpg"] = cover
        }
        // The profile has changed again while the covers were loading
        guard session === ProfileStore.shared.session else { return }
        try data.write(to: folder, covers: covers)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func data(
        started: [PersistedMediathekShow], channels: [Channel], shows: [String: [Broadcast]], isKids: Bool, now: Date = Date()
    ) -> WidgetData {
        // The library of a child can hold something for grown-ups after an import
        let allowed = started.filter { entry in !isKids || entry.show.catalogItem.map(KidsRule.isYoungEnough) == true }
        return WidgetData(
            started: allowed.prefix(WidgetData.startedCount).map { entry in
                WidgetData.Started(
                    id: entry.apiId,
                    title: entry.show.topic.isEmpty ? entry.show.title : entry.show.topic,
                    detail: String(localized: "remaining_minutes \(entry.remainingMinutes)"),
                    progress: entry.progress
                )
            },
            channels: channels.prefix(WidgetData.channelCount).map { channel in
                let coming = (shows[channel.id] ?? []).filter { $0.end > now }
                return WidgetData.Channel(id: channel.id, name: channel.name, shows: coming)
            }
        )
    }
}
