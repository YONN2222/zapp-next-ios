import Foundation

/// One show in the programme of a channel.
nonisolated struct Broadcast: Codable, Identifiable, Equatable, Sendable {
    let title: String
    let start: Date
    let end: Date
    var description: String?
    var pictureUrl: URL?
    /// The regional window it belongs to, for example "ndrhh" within "ndr".
    var window: String?

    var id: Date { start }

    func isOn(at date: Date) -> Bool {
        start <= date && date < end
    }

    /// Elapsed share from 0 to 1.
    func progress(at date: Date) -> Double {
        min(max(date.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
    }

    func remainingMinutes(at date: Date) -> Int {
        max(1, Int((end.timeIntervalSince(date) / 60).rounded(.up)))
    }
}

/// The programme of one broadcast day, by the channel ids of the ARD.
nonisolated struct ProgramDay: Codable, Sendable {
    let loadedAt: Date
    let channels: [String: [Broadcast]]
}

/// The answer of the ARD programme, only with the fields we need.
nonisolated struct ArdProgram: Decodable, Sendable {
    nonisolated struct Channel: Decodable, Sendable {
        let id: String
        let timeSlots: [[Slot]]
    }

    nonisolated struct Slot: Decodable, Sendable {
        nonisolated struct Window: Decodable, Sendable { let id: String? }
        nonisolated struct Images: Decodable, Sendable { let aspect16x9: Image? }
        nonisolated struct Image: Decodable, Sendable { let src: String? }

        let coreTitle: String?
        let title: String?
        let synopsis: String?
        let broadcastedOn: String?
        let broadcastEnd: String?
        let channel: Window?
        let images: Images?

        /// Nil without a title or a time.
        var broadcast: Broadcast? {
            let name = [coreTitle, title].compactMap { $0 }.first { !$0.isEmpty }
            guard let name, let start = Date(iso: broadcastedOn), let end = Date(iso: broadcastEnd), start < end else { return nil }
            let picture = images?.aspect16x9?.src?.replacing("{width}", with: "900")
            return Broadcast(
                title: name, start: start, end: end, description: synopsis,
                pictureUrl: picture.flatMap(URL.init).flatMap { $0.scheme == "https" ? $0 : nil }, window: channel?.id
            )
        }
    }

    let channels: [Channel]

    func day(loadedAt: Date) -> ProgramDay {
        let pairs = channels.map { ($0.id, $0.timeSlots.flatMap { $0 }.compactMap(\.broadcast)) }
        return ProgramDay(loadedAt: loadedAt, channels: Dictionary(pairs) { first, _ in first })
    }
}
