import Foundation

// A damaged backup can hold any number, and those that are too large for `Int` would end the app at every start.

nonisolated extension Double {
    /// Seconds that a video can have. Also false for infinity and everything that is no number.
    var isPlausibleLength: Bool { (0...7 * 24 * 3600).contains(self) }
}

nonisolated extension BackupProgress {
    var isPlausible: Bool { position.isPlausibleLength && duration.isPlausibleLength }
}

extension PersistedMediathekShow {
    var isPlausible: Bool { playbackPosition.isPlausibleLength && videoDuration.isPlausibleLength }
}

nonisolated extension HistoryEntry {
    var isPlausible: Bool { playedSeconds.isPlausibleLength && length.isPlausibleLength && (0...1).contains(share) }
}
