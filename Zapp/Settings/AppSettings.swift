import Combine
import SwiftUI

/// All settings of the app. Nothing else reads or writes their storage. An unknown stored value counts as the default.
/// Every profile has its own, except for those that belong to the device.
final class AppSettings: ObservableObject {
    /// The one of the active profile. Never keep it, the profile can change.
    static var shared: AppSettings { ProfileStore.shared.session.settings }

    /// A kids profile only has the start values, nobody can change them there.
    let isKids: Bool

    // MARK: For the device

    @AppStorage var hasCompletedOnboarding: Bool
    /// "Wer schaut?" at the start, if there is more than one profile.
    @AppStorage var asksForProfile: Bool
    @AppStorage var downloadOverWifiOnly: Bool
    @AppStorage var bottomBar: Arrangement
    @AppStorage var cardSize: CardSize
    @AppStorage var showsCardTitles: Bool
    /// Whether videos may be streamed without Wi-Fi.
    @AppStorage var mobileData: MobileDataUse
    @AppStorage var streamQualityWifi: MediathekShow.Quality
    @AppStorage var streamQualityCellular: MediathekShow.Quality

    /// Whether usage numbers may be sent. A backup does not carry it to another device.
    @AppStorage var usageConsent: UsageConsent

    // MARK: For the profile

    /// Only live and the search through the whole Mediathek, without the pages of the catalog.
    @AppStorage var classicMode: Bool

    @AppStorage var startPage: StartPage
    @AppStorage var lastDestination: MainDestination

    /// Order of the Mediatheken, hidden ones are switched off.
    @AppStorage var sources: Arrangement
    /// Single channels that are switched off everywhere.
    @AppStorage var channelsOff: KeySet

    @AppStorage var homeRows: Arrangement
    @AppStorage var showsHero: Bool
    @AppStorage var changesHero: Bool

    @AppStorage var liveChannels: Arrangement
    @AppStorage var liveView: LiveViewKind
    @AppStorage var liveFilter: LiveFilter
    @AppStorage var liveFavorites: KeySet
    /// One region per broadcaster, without a choice the first one counts.
    @AppStorage var liveRegions: KeySet
    @AppStorage var liveNames: TextTable

    @AppStorage var searchOrder: SortOrder
    @AppStorage var searchSections: Arrangement
    @AppStorage var searchSources: KeySet
    /// 0 means no limit, also below.
    @AppStorage var searchMinMinutes: Int
    @AppStorage var searchMaxMinutes: Int
    @AppStorage var remembersSearches: Bool

    @AppStorage var classicRowLook: ClassicRowLook
    @AppStorage var classicHiddenFacts: KeySet
    @AppStorage var classicOrder: SortOrder
    @AppStorage var classicChannels: KeySet
    @AppStorage var classicMinMinutes: Int
    @AppStorage var classicMaxMinutes: Int
    @AppStorage var classicTap: ClassicTap

    /// Off: nothing new gets into the history. The progress is still saved.
    @AppStorage var remembersHistory: Bool

    @AppStorage var skipLength: SkipLength
    @AppStorage var playsNextEpisode: Bool
    /// Language code, empty means as the broadcaster offers it.
    @AppStorage var preferredAudio: AudioPreference
    @AppStorage var preferredSubtitles: SubtitlePreference

    init(device: UserDefaults = .standard, profile: UserDefaults, isKids: Bool = false) {
        self.isKids = isKids
        _hasCompletedOnboarding = AppStorage(wrappedValue: false, "hasCompletedOnboarding", store: device)
        _asksForProfile = AppStorage(wrappedValue: true, "profiles_askAtStart", store: device)
        _downloadOverWifiOnly = AppStorage(wrappedValue: false, "downloadOverWifiOnly", store: device)
        _bottomBar = AppStorage(wrappedValue: Arrangement(), "general_bottomBar", store: device)
        _cardSize = AppStorage(wrappedValue: CardSize.normal, "appearance_cardSize", store: device)
        _showsCardTitles = AppStorage(wrappedValue: true, "appearance_cardTitles", store: device)
        _mobileData = AppStorage(wrappedValue: MobileDataUse.ask, "mobileDataUse", store: device)
        _streamQualityWifi = AppStorage(wrappedValue: MediathekShow.Quality.high, "streamQualityWifi", store: device)
        _streamQualityCellular = AppStorage(wrappedValue: MediathekShow.Quality.medium, "streamQualityCellular", store: device)
        _usageConsent = AppStorage(wrappedValue: UsageConsent.unasked, "usage_consent", store: device)
        _classicMode = AppStorage(wrappedValue: false, "classicMode", store: profile)
        _startPage = AppStorage(wrappedValue: StartPage.home, "general_startPage", store: profile)
        _lastDestination = AppStorage(wrappedValue: MainDestination.home, "lastDestination", store: profile)
        _sources = AppStorage(wrappedValue: Arrangement(), "sources_order", store: profile)
        _channelsOff = AppStorage(wrappedValue: KeySet(), "sources_channelsOff", store: profile)
        _homeRows = AppStorage(wrappedValue: Arrangement(), "home_rows", store: profile)
        _showsHero = AppStorage(wrappedValue: true, "home_hero", store: profile)
        _changesHero = AppStorage(wrappedValue: true, "home_heroAuto", store: profile)
        _liveChannels = AppStorage(wrappedValue: Arrangement(), "live_channels", store: profile)
        _liveView = AppStorage(wrappedValue: LiveViewKind.cards, "live_view", store: profile)
        _liveFilter = AppStorage(wrappedValue: LiveFilter.all, "live_filter", store: profile)
        _liveFavorites = AppStorage(wrappedValue: KeySet(), "live_favorites", store: profile)
        _liveRegions = AppStorage(wrappedValue: KeySet(), "live_regions", store: profile)
        _liveNames = AppStorage(wrappedValue: TextTable(), "live_names", store: profile)
        _searchOrder = AppStorage(wrappedValue: SortOrder.relevance, "search_order", store: profile)
        _searchSections = AppStorage(wrappedValue: Arrangement(), "search_sections", store: profile)
        _searchSources = AppStorage(wrappedValue: KeySet(), "search_sources", store: profile)
        _searchMinMinutes = AppStorage(wrappedValue: 0, "search_minMinutes", store: profile)
        _searchMaxMinutes = AppStorage(wrappedValue: 0, "search_maxMinutes", store: profile)
        _remembersSearches = AppStorage(wrappedValue: true, "search_remember", store: profile)
        _classicRowLook = AppStorage(wrappedValue: ClassicRowLook.normal, "classic_rows", store: profile)
        _classicHiddenFacts = AppStorage(wrappedValue: KeySet(), "classic_hiddenFacts", store: profile)
        _classicOrder = AppStorage(wrappedValue: SortOrder.newest, "classic_order", store: profile)
        _classicChannels = AppStorage(wrappedValue: KeySet(), "classic_channels", store: profile)
        _classicMinMinutes = AppStorage(wrappedValue: 0, "classic_minMinutes", store: profile)
        _classicMaxMinutes = AppStorage(wrappedValue: 0, "classic_maxMinutes", store: profile)
        _classicTap = AppStorage(wrappedValue: ClassicTap.details, "classic_tap", store: profile)
        _remembersHistory = AppStorage(wrappedValue: true, "history_remember", store: profile)
        _skipLength = AppStorage(wrappedValue: SkipLength.ten, "player_skip", store: profile)
        _playsNextEpisode = AppStorage(wrappedValue: true, "player_autoNext", store: profile)
        _preferredAudio = AppStorage(wrappedValue: .german, "player_audio", store: profile)
        _preferredSubtitles = AppStorage(wrappedValue: .automatic, "player_subtitles", store: profile)
    }

    func reset(_ page: SettingsPage) {
        switch page {
        // Has no button for it
        case .profiles, .downloads, .backup, .more, .about, .homeRows, .history:
            break
        case .general:
            startPage = .home
            bottomBar = Arrangement()
        case .sources:
            sources = Arrangement()
            channelsOff = KeySet()
        case .appearance:
            cardSize = .normal
            showsCardTitles = true
        case .home:
            homeRows = Arrangement()
            showsHero = true
            changesHero = true
        case .live:
            liveChannels = Arrangement()
            liveView = .cards
            liveFilter = .all
            liveNames = TextTable()
        case .search:
            searchOrder = .relevance
            searchSections = Arrangement()
            searchSources = KeySet()
            searchMinMinutes = 0
            searchMaxMinutes = 0
            remembersSearches = true
        case .classic:
            classicRowLook = .normal
            classicHiddenFacts = KeySet()
            classicOrder = .newest
            classicChannels = KeySet()
            classicMinMinutes = 0
            classicMaxMinutes = 0
            classicTap = .details
        case .player:
            skipLength = .ten
            playsNextEpisode = true
            preferredAudio = .german
            preferredSubtitles = .automatic
            mobileData = .ask
            streamQualityWifi = .high
            streamQualityCellular = .medium
        }
    }

    func preferredQuality(available qualities: [MediathekShow.Quality]) -> MediathekShow.Quality {
        let supported = qualities.isEmpty ? MediathekShow.Quality.allCases : qualities
        let isOnWifi = NetworkMonitor.shared.isOnWiFi
        let wanted = isOnWifi ? streamQualityWifi : streamQualityCellular
        if supported.contains(wanted) { return wanted }
        return (isOnWifi ? supported.last : supported.first) ?? wanted
    }
}
