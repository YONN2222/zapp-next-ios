import Foundation

/// The settings that belong into a backup, as they are stored. Nothing else of the storage gets in or out.
enum StoredSettings {
    static let ofDevice = [
        "general_bottomBar", "appearance_cardSize", "appearance_cardTitles", "appearance_glass",
        "mobileDataUse", "streamQualityWifi", "streamQualityCellular", "downloadOverWifiOnly", "profiles_askAtStart"
    ]

    private static let pagesOfProfile = ["sources_", "home_", "live_", "search_", "classic_", "player_", "history_"]

    static func belongsToProfile(_ key: String) -> Bool {
        ["classicMode", "general_startPage"].contains(key) || pagesOfProfile.contains(where: key.hasPrefix)
    }

    /// Only what the user has changed, everything else keeps the default of the app.
    static func values(in defaults: UserDefaults, where isWanted: (String) -> Bool) -> [String: SettingValue] {
        defaults.dictionaryRepresentation().filter { isWanted($0.key) }.compactMapValues(value)
    }

    /// What the user has set on this device stays.
    static func addMissing(_ values: [String: SettingValue], to defaults: UserDefaults, where isWanted: (String) -> Bool) {
        for (key, value) in values where isWanted(key) && defaults.object(forKey: key) == nil {
            switch value {
            case .flag(let flag): defaults.set(flag, forKey: key)
            case .number(let number): defaults.set(number, forKey: key)
            case .text(let text): defaults.set(text, forKey: key)
            }
        }
    }

    private nonisolated static func value(_ stored: Any) -> SettingValue? {
        if let text = stored as? String { return .text(text) }
        guard let number = stored as? NSNumber else { return nil }
        // 0 and 1 could be both, only the type of the stored object tells
        return CFGetTypeID(number) == CFBooleanGetTypeID() ? .flag(number.boolValue) : .number(number.intValue)
    }
}
