import Combine
import CryptoKit
import Foundation

/// The PIN that guards the way out of a kids profile. One for the whole device.
@MainActor
final class KidsPin: ObservableObject {
    static let length = 4
    private static let freeTries = 5
    private static let firstWait: TimeInterval = 30
    private static let longestWait: TimeInterval = 60 * 60

    private struct Secret: Codable {
        let salt: Data
        let hash: Data
    }

    /// Always asks the storage, because it can not be read before the device was unlocked for the first time.
    var isSet: Bool { storage.load() != nil }
    /// After too many wrong tries.
    private var blockedUntil: Date?

    private let storage: SecretStorage
    private let defaults: UserDefaults
    private let failuresKey = "kidsPin_failures"
    private let blockedKey = "kidsPin_blockedUntil"

    init(storage: SecretStorage, defaults: UserDefaults) {
        self.storage = storage
        self.defaults = defaults
        blockedUntil = defaults.object(forKey: blockedKey) as? Date
    }

    /// Returns false if the system refused to store it.
    func set(_ pin: String) -> Bool {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        guard pin.count == Self.length, let data = try? JSONEncoder().encode(Secret(salt: salt, hash: hash(pin, salt))),
              storage.save(data) else { return false }
        forgetFailures()
        return true
    }

    /// Counts wrong tries, also over a restart of the app. Always wrong while it is blocked.
    func check(_ pin: String, now: Date = Date()) -> Bool {
        guard secondsBlocked(now: now) == nil,
              let data = storage.load(), let secret = try? JSONDecoder().decode(Secret.self, from: data) else { return false }
        if hash(pin, secret.salt) == secret.hash {
            forgetFailures()
            return true
        }
        let failures = defaults.integer(forKey: failuresKey) + 1
        defaults.set(failures, forKey: failuresKey)
        if failures >= Self.freeTries {
            // 30 seconds, then twice as long after every further one
            let wait = Self.firstWait * pow(2, Double(min(failures - Self.freeTries, 10)))
            blockedUntil = now.addingTimeInterval(min(wait, Self.longestWait))
            defaults.set(blockedUntil, forKey: blockedKey)
        }
        return false
    }

    /// Nil if the PIN can be entered. A clock that was wrong never makes it longer than the longest time.
    func secondsBlocked(now: Date = Date()) -> Int? {
        guard let blockedUntil, blockedUntil > now else { return nil }
        let end = min(blockedUntil, now.addingTimeInterval(Self.longestWait))
        if end != blockedUntil {
            self.blockedUntil = end
            defaults.set(end, forKey: blockedKey)
        }
        return Int(end.timeIntervalSince(now).rounded(.up))
    }

    func remove() {
        storage.delete()
        forgetFailures()
    }

    private func forgetFailures() {
        blockedUntil = nil
        defaults.removeObject(forKey: failuresKey)
        defaults.removeObject(forKey: blockedKey)
    }

    private func hash(_ pin: String, _ salt: Data) -> Data {
        Data(SHA256.hash(data: salt + Data(pin.utf8)))
    }
}
