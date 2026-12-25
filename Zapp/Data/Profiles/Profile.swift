import Foundation

/// One of the people who use the app on this device.
nonisolated struct Profile: Identifiable, Codable, Equatable, Sendable {
    static let maximumNameLength = 20
    /// File names of all pictures, in the order they are offered.
    static let pictures = [
        "blue", "red", "green", "yellow", "turquoise", "orange", "white", "black",
        "king", "dj", "detective", "astronaut", "monster", "night_owl", "popcorn", "pirate", "elf", "gamer", "summer", "in_love"
    ]

    let id: String
    var name: String
    var picture = Profile.pictures[0]
    var isKids = false
    /// Of the name and the picture. Nil if they never were changed.
    var change: EntryChange?
}
