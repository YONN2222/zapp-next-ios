import SwiftUI

/// Everything of a profile, as long as it is active. Every store of the user's data is created here.
@MainActor
final class ProfileSession {
    let profileId: String
    let isKids: Bool
    let defaults: UserDefaults
    let settings: AppSettings
    let library: MediathekRepository
    let savedItems: SavedItemStore
    let searches: SearchHistoryStore
    let history: HistoryStore
    let channels: ChannelRepository
    let sourceChoices: SourceChoiceStore
    let ownRows: OwnRowStore
    let collections: CollectionStore
    let following: FollowStore
    let reminders: ReminderStore
    let personalRows: PersonalRows
    let navigator: Navigator

    init(profile: Profile, device: UserDefaults = .standard, downloads: DownloadStore) {
        let storage = ProfileStorage(profileId: profile.id)
        profileId = profile.id
        isKids = profile.isKids
        defaults = storage.defaults
        settings = AppSettings(device: device, profile: storage.defaults, isKids: profile.isKids)
        // A backup could bring it
        if profile.isKids && settings.classicMode { settings.classicMode = false }
        navigator = Navigator(hasSettings: !profile.isKids)
        library = MediathekRepository(profileId: profile.id, storage: storage.lists, downloadStore: downloads)
        savedItems = SavedItemStore(storage: storage.lists)
        searches = SearchHistoryStore(storage: storage.lists)
        history = HistoryStore(settings: settings, storage: storage.lists, folder: storage.folder)
        channels = ChannelRepository(settings: settings)
        sourceChoices = SourceChoiceStore(defaults: storage.defaults)
        ownRows = OwnRowStore(defaults: storage.defaults, changesIn: storage.lists)
        collections = CollectionStore(storage: storage.lists, ownRows: ownRows)
        following = FollowStore(storage: storage.lists)
        reminders = ReminderStore(storage: storage.lists)
        personalRows = PersonalRows(settings: settings, history: history, savedItems: savedItems, library: library, collections: collections)
    }
}

extension View {
    /// Gives the screens the objects of the profile. Another profile starts with fresh screens.
    func session(_ session: ProfileSession) -> some View {
        id(session.profileId)
            .environmentObject(session.settings)
            .environmentObject(session.library)
            .environmentObject(session.savedItems)
            .environmentObject(session.searches)
            .environmentObject(session.history)
            .environmentObject(session.channels)
            .environmentObject(session.sourceChoices)
            .environmentObject(session.ownRows)
            .environmentObject(session.collections)
            .environmentObject(session.following)
            .environmentObject(session.reminders)
            .environmentObject(session.personalRows)
            .environmentObject(session.navigator)
    }
}
