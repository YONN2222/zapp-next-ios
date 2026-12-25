import SwiftUI

/// Sound and subtitles. Only built again when a choice changes, otherwise an open menu would start anew all the time.
struct LanguageMenu: View, Equatable {
    let languages: PlayerLanguages
    private let isLoading: Bool
    private let audio: [AudioOption]
    private let subtitles: [SubtitleOption]
    private let selectedAudio: AudioOption?
    private let selectedSubtitle: SubtitleOption?

    init(languages: PlayerLanguages) {
        self.languages = languages
        isLoading = languages.isLoading
        audio = languages.audioOptions
        subtitles = languages.subtitleOptions
        selectedAudio = languages.selectedAudio
        selectedSubtitle = languages.selectedSubtitle
    }

    nonisolated static func == (one: Self, other: Self) -> Bool {
        MainActor.assumeIsolated {
            one.isLoading == other.isLoading && one.audio == other.audio && one.subtitles == other.subtitles
                && one.selectedAudio == other.selectedAudio && one.selectedSubtitle == other.selectedSubtitle
        }
    }

    var body: some View {
        Menu("player_languages", systemImage: "captions.bubble") {
            if isLoading {
                Text("player_loading")
            } else if audio.count < 2 && subtitles.isEmpty {
                Text("player_languages_none")
            } else {
                // A Picker would hide the titles, and "Deutsch" can be in both
                if !audio.isEmpty {
                    Section("player_languages_audio") {
                        ForEach(audio, id: \.self) { option in
                            choice(option.label, isOn: option == selectedAudio) { languages.select(option) }
                        }
                    }
                }
                if !subtitles.isEmpty {
                    Section("player_languages_subtitles") {
                        choice(String(localized: "player_languages_subtitles_off"), isOn: selectedSubtitle == nil) { languages.select(nil) }
                        ForEach(subtitles, id: \.self) { option in
                            choice(option.label, isOn: option == selectedSubtitle) { languages.select(option) }
                        }
                    }
                }
            }
        }
        // Otherwise the menu turns around when it opens upwards
        .menuOrder(.fixed)
        .menuStyle(.button)
        .roundButton()
        .accessibilityIdentifier("player-languages")
    }

    private func choice(_ label: String, isOn: Bool, select: @escaping () -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { isOn }, set: { _ in select() }))
    }
}

/// Quality and the sleep timer, which also counts down here.
struct PlayerMenu: View, Equatable {
    let manager: VideoPlayerManager
    private let qualities: [MediathekShow.Quality]
    private let quality: MediathekShow.Quality
    private let sleepTimerEnd: Date?

    init(manager: VideoPlayerManager) {
        self.manager = manager
        qualities = manager.availableQualities
        quality = manager.quality
        sleepTimerEnd = manager.sleepTimerEnd
    }

    nonisolated static func == (one: Self, other: Self) -> Bool {
        MainActor.assumeIsolated {
            one.qualities == other.qualities && one.quality == other.quality
                && one.sleepTimerEnd == other.sleepTimerEnd
        }
    }

    var body: some View {
        Menu {
            if qualities.count > 1 {
                Picker("player_quality_picker_title", systemImage: "slider.horizontal.3", selection: Binding(
                    get: { quality }, set: manager.changeQuality
                )) {
                    ForEach(qualities, id: \.self) { Text($0.localizedName).tag($0) }
                }
            }
            Menu("sleep_timer", systemImage: "timer") {
                if sleepTimerEnd == nil {
                    minutes([15, 30, 60], prefix: "", action: manager.startSleepTimer)
                } else {
                    minutes([5, 10, 20], prefix: "+", action: manager.extendSleepTimer)
                    Button("sleep_timer_stop", role: .destructive, action: manager.cancelSleepTimer)
                }
            }
        } label: {
            if let end = sleepTimerEnd {
                Label { Countdown(end: end) } icon: { Image(systemName: "timer") }.labelStyle(.titleAndIcon)
            } else {
                Label("more", systemImage: "ellipsis")
            }
        }
        .pickerStyle(.menu)
        .menuStyle(.button)
        .modifier(MenuShape(isWide: sleepTimerEnd != nil))
        .accessibilityIdentifier("player-more")
    }

    private func minutes(_ choices: [Int], prefix: String, action: @escaping (Int) -> Void) -> some View {
        ForEach(choices, id: \.self) { value in
            Button("sleep_timer_minutes \(prefix + String(value))") { action(value) }
        }
    }
}

/// Round for the symbol, a capsule for the time of the sleep timer.
private struct MenuShape: ViewModifier {
    let isWide: Bool

    func body(content: Content) -> some View {
        if isWide { content.chipButton().controlSize(.large) } else { content.roundButton() }
    }
}

extension View {
    /// Asks before a stream uses mobile data for the first time.
    func mobileDataQuestion(_ manager: VideoPlayerManager, onClose: @escaping () -> Void) -> some View {
        modifier(MobileDataQuestion(manager: manager, onClose: onClose))
    }
}

private struct MobileDataQuestion: ViewModifier {
    @ObservedObject var manager: VideoPlayerManager
    let onClose: () -> Void

    func body(content: Content) -> some View {
        content.alert("mobile_data_title", isPresented: $manager.asksForMobileData) {
            Button("mobile_data_once") { manager.allowMobileData(always: false) }
            // The rest are settings of the device, those are not up to a child
            if AppSettings.shared.isKids {
                EmptyView()
            } else if AppSettings.shared.mobileData == .wifiOnly {
                Button("settings_title") {
                    PlayerPresenter.shared.onClosed = { NotificationCenter.default.post(name: .openSettings, object: nil) }
                    onClose()
                }
            } else {
                Button("mobile_data_always") { manager.allowMobileData(always: true) }
                Button("mobile_data_wifi_only") {
                    AppSettings.shared.mobileData = .wifiOnly
                    onClose()
                }
            }
            // Without a decision there is nothing to watch
            Button("cancel", role: .cancel, action: onClose)
        } message: {
            Text("mobile_data_message")
        }
    }
}

extension Notification.Name {
    static let openSettings = Notification.Name("PlayerPanels.openSettings")
}
