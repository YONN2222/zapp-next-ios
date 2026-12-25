import SwiftUI

struct PlayerSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsPageView(page: .player) {
            Section {
                Picker("skip_length", selection: $settings.skipLength) {
                    ForEach(SkipLength.allCases, id: \.self) { length in
                        Text("skip_seconds \(length.rawValue)")
                    }
                }
                Toggle("next_episode_auto", isOn: $settings.playsNextEpisode)
                Picker("preferred_audio", selection: $settings.preferredAudio) {
                    ForEach(AudioPreference.allCases, id: \.self) { value in
                        switch value {
                        case .german: Text(VideoLanguage.label("de"))
                        case .original: Text("player_version_original")
                        }
                    }
                }
                Picker(selection: $settings.preferredSubtitles) {
                    ForEach(SubtitlePreference.allCases, id: \.self) { value in
                        switch value {
                        case .automatic: Text("subtitles_automatic")
                        case .always: Text("subtitles_always")
                        case .never: Text("subtitles_never")
                        }
                    }
                } label: {
                    described("player_languages_subtitles", "preferred_subtitles_description")
                }
            }
            Section {
                Picker(selection: $settings.mobileData) {
                    ForEach(MobileDataUse.allCases, id: \.self) { value in
                        switch value {
                        case .ask: Text("mobile_data_ask")
                        case .always: Text("mobile_data_allowed")
                        case .wifiOnly: Text("mobile_data_wifi_only")
                        }
                    }
                } label: {
                    described("mobile_data_setting", "mobile_data_setting_description")
                }
                qualityPicker("settings_stream_quality_wifi_title", selection: $settings.streamQualityWifi)
                qualityPicker("settings_stream_quality_cellular_title", selection: $settings.streamQualityCellular)
            } header: {
                Text("settings_streaming_quality").font(.barlow(.headline))
            }
        }
    }

    /// One view, so the value stays beside it. Two texts would push it below them.
    private func described(_ title: LocalizedStringKey, _ description: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(description).font(.barlow(.subheadline)).foregroundStyle(Color.zappSecondaryText)
        }
    }

    private func qualityPicker(_ title: LocalizedStringKey, selection: Binding<MediathekShow.Quality>) -> some View {
        Picker(title, selection: selection) {
            ForEach(MediathekShow.Quality.allCases, id: \.self) { Text($0.localizedName) }
        }
    }
}
