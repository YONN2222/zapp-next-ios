import Combine
import Foundation

/// All profiles of the device. The only place that knows which one is active.
@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore(
        device: .standard, downloads: .shared, oldFolder: .applicationSupportDirectory,
        kidsPin: KidsPin(storage: .keychain("kidsPin"), defaults: .standard)
    )
    static let maximumCount = 6

    /// Never empty.
    @Published private(set) var profiles: [Profile]
    /// Another object after every change of the profile.
    @Published private(set) var session: ProfileSession
    /// At a cold start with several profiles, until somebody has said who is watching.
    @Published private(set) var isChoosing: Bool
    /// Waits for the PIN, or for a new one.
    @Published private(set) var requested: Profile?

    let device: UserDefaults
    let kidsPin: KidsPin
    /// Ends everything that plays or loads, while the old profile is still the active one.
    var onLeave: () -> Void = {}
    /// Called with the id before a profile disappears.
    var onDelete: (String) -> Void = { _ in }
    /// Opens as soon as the requested profile is there.
    private var requestedTarget: AppTarget?
    private let downloads: DownloadStore
    /// As long as somebody works with them. A second one of the same profile would write over the first.
    private let closedSessions = NSMapTable<NSString, ProfileSession>.strongToWeakObjects()
    private let profilesKey = "profiles"
    private let activeKey = "activeProfile"

    var active: Profile {
        profiles.first { $0.id == session.profileId } ?? profiles[0]
    }

    /// The first profile takes over what was stored before there were profiles.
    init(device: UserDefaults, downloads: DownloadStore, firstId: String = "first", oldFolder: URL, kidsPin: KidsPin) {
        self.device = device
        self.kidsPin = kidsPin
        self.downloads = downloads

        let isFirstStart = device.data(forKey: profilesKey) == nil
        if isFirstStart {
            ProfileStorage(profileId: firstId).adoptOldData(from: device, oldFolder: oldFolder)
            downloads.adoptOldDownloads(for: firstId)
            // The keychain survives when the app is deleted, and that is the way out of a forgotten PIN
            kidsPin.remove()
        }
        let stored: [Profile] = device.loadJSON(forKey: profilesKey) ?? []
        let profiles = stored.isEmpty ? [Profile(id: firstId, name: String(localized: "my_profile"))] : stored
        let activeId = device.string(forKey: activeKey)
        let active = profiles.first { $0.id == activeId } ?? profiles[0]

        self.profiles = profiles
        let session = ProfileSession(profile: active, device: device, downloads: downloads)
        self.session = session
        isChoosing = profiles.count > 1 && session.settings.asksForProfile
        if isFirstStart { save() }
    }

    /// The first picture nobody has.
    var nextPicture: String {
        Profile.pictures.first { picture in !profiles.contains { $0.picture == picture } } ?? Profile.pictures[0]
    }

    /// Nil if there is no room for another one, the name is empty, or a kids profile could be left without a PIN.
    @discardableResult
    func create(name: String, picture: String, isKids: Bool = false) -> Profile? {
        guard !isKids || kidsPin.isSet else { return nil }
        return add(name: name, picture: picture, isKids: isKids, change: EntryChange(changedAt: 0).next())
    }

    /// A kids profile of another device stays locked until there is a PIN, see `needsNewPin`.
    func createSynced(name: String, picture: String, isKids: Bool, change: EntryChange) -> Profile? {
        add(name: name, picture: picture, isKids: isKids, change: change)
    }

    private func add(name: String, picture: String, isKids: Bool, change: EntryChange) -> Profile? {
        guard profiles.count < Self.maximumCount, let name = validName(name) else { return nil }
        let profile = Profile(id: UUID().uuidString, name: name, picture: picture, isKids: isKids, change: change)
        profiles.append(profile)
        save()
        return profile
    }

    /// An empty name keeps the old one.
    func update(_ id: String, name: String, picture: String) {
        guard let old = profiles.first(where: { $0.id == id }) else { return }
        if (validName(name) ?? old.name, picture) != (old.name, old.picture) {
            updateSynced(id, name: name, picture: picture, change: (old.change ?? EntryChange(changedAt: 0)).next())
        }
    }

    /// The same with the time at which another device has done it.
    func updateSynced(_ id: String, name: String, picture: String, change: EntryChange) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = validName(name) ?? profiles[index].name
        profiles[index].picture = picture
        profiles[index].change = change
        save()
    }

    /// Leaving a kids profile needs the PIN, also if it is lost. Then nothing leads out.
    func needsPin(toOpen id: String) -> Bool {
        active.isKids && id != session.profileId
    }

    /// Without a PIN a kids profile only opens after a new one was chosen.
    func needsNewPin(toOpen id: String) -> Bool {
        !active.isKids && !kidsPin.isSet && profiles.contains { $0.id == id && $0.isKids }
    }

    /// Opens a profile, for links and notifications too. If it needs the PIN, our panel asks for it.
    func request(_ id: String, target: AppTarget? = nil) {
        requestedTarget = target ?? requestedTarget
        if needsPin(toOpen: id) || needsNewPin(toOpen: id) {
            requested = profiles.first { $0.id == id }
        } else if activate(id) {
            openRequestedTarget()
        }
    }

    /// The link of a widget. At a cold start it waits until somebody has said who is watching.
    func open(_ target: AppTarget) {
        if isChoosing {
            requestedTarget = target
        } else {
            session.navigator.target = target
        }
    }

    func cancelRequest() {
        requested = nil
        if !isChoosing { requestedTarget = nil }
    }

    /// Called when the panel of the PIN is gone, because a player above it would close with it.
    func openRequestedTarget() {
        guard let requestedTarget else { return }
        session.navigator.target = requestedTarget
        self.requestedTarget = nil
    }

    /// Returns false if the PIN is missing or wrong. There is no other way to change the profile.
    @discardableResult
    func activate(_ id: String, pin: String? = nil) -> Bool {
        guard profiles.contains(where: { $0.id == id }), !needsNewPin(toOpen: id) else { return false }
        if needsPin(toOpen: id) {
            guard let pin, kidsPin.check(pin) else { return false }
        }
        requested = nil
        isChoosing = false
        if id != session.profileId { open(id) }
        return true
    }

    /// Swaps the data of the whole app. A playing video ends first, so its position still goes to the old profile.
    private func open(_ id: String) {
        guard let profile = profiles.first(where: { $0.id == id }) else { return }
        onLeave()
        device.set(id, forKey: activeKey)
        let old = session
        session = self.session(of: profile)
        closedSessions.setObject(old, forKey: old.profileId as NSString)
    }

    /// The data of any profile, for example to put it into a backup.
    func session(of profile: Profile) -> ProfileSession {
        if profile.id == session.profileId { return session }
        if let known = closedSessions.object(forKey: profile.id as NSString) { return known }
        let new = ProfileSession(profile: profile, device: device, downloads: downloads)
        closedSessions.setObject(new, forKey: profile.id as NSString)
        return new
    }

    /// The last one that is not a kids profile stays, because a kids profile has no settings.
    /// And nobody deletes his way out of a kids profile.
    func canDelete(_ id: String) -> Bool {
        profiles.contains { $0.id != id && !$0.isKids } && !active.isKids
    }

    /// Deletes the profile with all its data.
    func delete(_ id: String) {
        if canDelete(id) { remove(id) }
    }

    /// Another device has deleted it. Nobody loses the profile that is open or the last one for adults.
    /// Returns false if it stays.
    @discardableResult
    func deleteSynced(_ id: String) -> Bool {
        guard id != session.profileId, profiles.contains(where: { $0.id != id && !$0.isKids }) else { return false }
        remove(id)
        return true
    }

    private func remove(_ id: String) {
        guard let profile = profiles.first(where: { $0.id == id }),
              let next = profiles.first(where: { $0.id != id && !$0.isKids }) else { return }
        onDelete(id)
        if id == session.profileId { open(next.id) }
        session(of: profile).library.deleteAllDownloads()
        profiles.removeAll { $0.id == id }
        save()
        if !profiles.contains(where: \.isKids) { kidsPin.remove() }
        ProfileStorage(profileId: id).delete()
        try? FileManager.default.removeItem(at: OwnRowContents.file(ofProfile: id))
    }

    private func validName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Profile.maximumNameLength)
        return trimmed.isEmpty ? nil : String(trimmed)
    }

    private func save() {
        device.saveJSON(profiles, forKey: profilesKey)
    }
}
