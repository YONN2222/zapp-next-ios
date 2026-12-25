/// Origin of catalog items. The raw value is part of library ids and file names, so it must never change.
nonisolated enum Broadcaster: String, Codable, CaseIterable, Sendable {
    case ard, zdf, arte, srf, orf, phoenix, dw
}
