import AVFoundation
import Combine
import MediaAccessibility
import OSLog

/// Audio languages and subtitles of the current video, from the stream itself or from separate files.
final class PlayerLanguages: ObservableObject {
    private enum SubtitlePick {
        case none, off
        case label(String)
    }

    @Published private(set) var isLoading = false
    /// Versions with separate files, at least two if the viewer can choose.
    @Published private(set) var versions: [VideoVersion] = []
    /// Plays instead of the version the show was opened with.
    @Published private(set) var pickedVersion: VideoVersion?
    @Published private(set) var selectedSubtitle: SubtitleOption?
    /// Text to show above the video, from a file or from the stream.
    @Published private(set) var subtitleText: AttributedString?
    let streamSubtitles = StreamSubtitles()
    @Published private var audioGroup: AVMediaSelectionGroup?
    @Published private var subtitleGroup: AVMediaSelectionGroup?
    /// Name of the sound the viewer picked from the stream.
    @Published private var audioPick: String?
    private var subtitlePick = SubtitlePick.none
    /// Name of the version the viewer picked.
    private var versionPick: String?
    /// The video all of this was picked for.
    private var pickedFor: String?
    private var subtitleFiles: [VideoSubtitle] = []
    private var loadedSubtitles: WebVTT?

    /// Has to load the video again, with the files of `pickedVersion`.
    var onPickVersion: () -> Void = {}
    private let settings: AppSettings
    private let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "PlayerLanguages")
    private var show: MediathekShow?
    private var subscriptions = Set<AnyCancellable>()
    private weak var item: AVPlayerItem?
    private var versionTask: Task<Void, Never>?
    private var trackTask: Task<Void, Never>?
    private var subtitleTask: Task<Void, Never>?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        streamSubtitles.$text
            .sink { [weak self] text in
                if let self, loadedSubtitles == nil { subtitleText = text }
            }
            .store(in: &subscriptions)
    }

    /// A choice stays with its video, also when it is closed and opened again. Another one starts with the settings.
    func forgetChoice(unlessFor id: String) {
        guard id != pickedFor else { return }
        pickedFor = id
        audioPick = nil
        subtitlePick = .none
        versionPick = nil
    }

    /// Forgets the old video. Of a download there is only one version.
    func reset(for show: MediathekShow?, isDownloaded: Bool = false) {
        [versionTask, trackTask, subtitleTask].forEach { $0?.cancel() }
        self.show = show
        item = nil
        audioGroup = nil
        subtitleGroup = nil
        selectedSubtitle = nil
        subtitleText = nil
        loadedSubtitles = nil
        versions = isDownloaded ? [] : show?.versions ?? []
        subtitleFiles = isDownloaded ? [] : show?.subtitles ?? []
        pickedVersion = version(named: versionPick) ?? preferredVersion
        isLoading = false
        if let show, !isDownloaded, show.catalogItem == nil { findVersions(of: show) }
    }

    /// Finds the languages of the stream and selects the ones to start with.
    func prepare(_ item: AVPlayerItem) {
        self.item = item
        streamSubtitles.attach(to: item)
        // Those of the old video are no choices of the new one
        audioGroup = nil
        subtitleGroup = nil
        trackTask?.cancel()
        trackTask = Task { [weak self] in
            let audio = try? await item.asset.loadMediaSelectionGroup(for: .audible)
            let text = try? await item.asset.loadMediaSelectionGroup(for: .legible)
            guard !Task.isCancelled, let self else { return }
            audioGroup = audio
            subtitleGroup = text
            selectStartTrack()
            applySubtitles()
        }
    }

    /// Shows the text for this time, if subtitles from a file are on.
    func timeChanged(_ time: TimeInterval) {
        guard let loadedSubtitles else { return }
        let text = loadedSubtitles.text(at: time).map { AttributedString($0) }
        if text != subtitleText { subtitleText = text }
    }

    // MARK: Audio

    var audioOptions: [AudioOption] {
        if versions.count > 1 { return versions.map(AudioOption.version) }

        // Some streams list the same language once per quality
        var labels = Set<String>()
        let tracks = available(in: audioGroup).filter { labels.insert($0.displayName).inserted }
        return tracks.map(AudioOption.track)
    }

    var selectedAudio: AudioOption? {
        if versions.count > 1 { return currentVersion.map(AudioOption.version) }
        return audioOptions.first { $0.label == selectedTrack?.displayName }
    }

    func select(_ audio: AudioOption) {
        switch audio {
        case .track(let track):
            guard let audioGroup else { return }
            item?.select(track, in: audioGroup)
            audioPick = track.displayName
            applySubtitles()
        case .version(let version):
            versionPick = version.label
            pickedVersion = version
            onPickVersion()
        }
    }

    private func version(named label: String?) -> VideoVersion? {
        versions.first { $0.label == label }
    }

    private var currentVersion: VideoVersion? {
        pickedVersion ?? show?.currentVersion(of: versions)
    }

    private var preferredVersion: VideoVersion? {
        settings.preferredAudio == .original ? versions.first(where: \.isOriginal) : nil
    }

    private var selectedTrack: AVMediaSelectionOption? {
        audioGroup.flatMap { item?.currentMediaSelection.selectedMediaOption(in: $0) }
    }

    /// Of a downloaded stream only what was stored with it.
    private func available(in group: AVMediaSelectionGroup?) -> [AVMediaSelectionOption] {
        guard let group else { return [] }
        // From iOS 27 on a stream has a cache too, but an empty one
        guard let asset = item?.asset as? AVURLAsset, asset.url.isFileURL, let cache = asset.assetCache else { return group.options }
        return cache.mediaSelectionOptions(in: group)
    }

    private func selectStartTrack() {
        guard let audioGroup else { return }
        let options = available(in: audioGroup)
        let tracks = options.filter { !$0.hasMediaCharacteristic(.describesVideoForAccessibility) }
        let german = tracks.first { VideoLanguage.isSame($0.extendedLanguageTag, currentVersion?.language ?? "de") }
        // Every version has its own sound, there is nothing left to prefer
        let original = settings.preferredAudio == .original && versions.count < 2
            ? tracks.first { VideoLanguage.isForeign($0.extendedLanguageTag) }
            : nil
        let picked = options.first { $0.displayName == audioPick }
        if let track = picked ?? original ?? german {
            item?.select(track, in: audioGroup)
        }
    }

    /// Shows of the classic search only know one version.
    private func findVersions(of show: MediathekShow) {
        isLoading = true
        versionTask = Task { [weak self] in
            let found = await VideoVersionFinder().find(for: show)
            guard !Task.isCancelled, let self else { return }
            isLoading = false
            guard let found else { return }
            versions = found.versions
            subtitleFiles = found.subtitles
            if let better = version(named: versionPick) ?? found.fullStream ?? preferredVersion, better != currentVersion {
                pickedVersion = better
                onPickVersion()
            } else {
                applySubtitles()
            }
        }
    }

    // MARK: Subtitles

    var subtitleOptions: [SubtitleOption] {
        let tracks = available(in: subtitleGroup).filter { option in
            option.mediaType != .closedCaption && !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles)
        }
        return tracks.map(SubtitleOption.track) + subtitleFiles.map(SubtitleOption.file)
    }

    /// Nil turns the subtitles off.
    func select(_ subtitle: SubtitleOption?) {
        subtitlePick = subtitle.map { .label($0.label) } ?? .off
        turnOn(subtitle)
    }

    private func applySubtitles() {
        let options = subtitleOptions
        switch subtitlePick {
        case .off:
            turnOn(nil)
        case .label(let label):
            turnOn(options.first { $0.label == label } ?? options.first)
        case .none:
            let german = options.first(where: \.isGerman)
            let systemWantsSubtitles = MACaptionAppearanceGetDisplayType(.user) == .alwaysOn
            switch settings.preferredSubtitles {
            case .never:
                turnOn(nil)
            case .always:
                turnOn(german ?? options.first)
            case .automatic where systemWantsSubtitles:
                turnOn(german ?? options.first)
            case .automatic where currentVersion?.startsWithSubtitles == true || playsForeignLanguage:
                turnOn(german)
            case .automatic:
                turnOn(nil)
                selectForcedSubtitles()
            }
        }
    }

    /// Live streams label their sound too differently to rely on it.
    private var playsForeignLanguage: Bool {
        show != nil && VideoLanguage.isForeign(currentVersion?.language ?? selectedTrack?.extendedLanguageTag)
    }

    private func turnOn(_ subtitle: SubtitleOption?) {
        subtitleTask?.cancel()
        selectedSubtitle = subtitle
        loadedSubtitles = nil
        subtitleText = nil

        if let subtitleGroup {
            var track: AVMediaSelectionOption?
            if case .track(let option) = subtitle { track = option }
            item?.select(track, in: subtitleGroup)
        }
        if case .file(let file) = subtitle { load(file) }
    }

    private func load(_ subtitle: VideoSubtitle) {
        subtitleTask = Task { [weak self] in
            do {
                let file = try await WebVTT.load(from: subtitle.url)
                if !Task.isCancelled { self?.loadedSubtitles = file }
            } catch {
                guard !Task.isCancelled else { return }
                self?.logger.error("Could not load subtitles: \(String(describing: error))")
                self?.selectedSubtitle = nil
            }
        }
    }

    /// Broadcasters mark translations of single foreign sentences this way.
    private func selectForcedSubtitles() {
        guard let subtitleGroup else { return }
        let forced = subtitleGroup.options.first { option in
            option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) && VideoLanguage.isGerman(option.extendedLanguageTag)
        }
        if let forced { item?.select(forced, in: subtitleGroup) }
    }
}

/// An audio language the viewer can choose.
enum AudioOption: Hashable {
    /// Part of the current stream.
    case track(AVMediaSelectionOption)
    /// Has its own files.
    case version(VideoVersion)

    var label: String {
        switch self {
        case .track(let option): option.displayName
        case .version(let version): version.label
        }
    }
}

enum SubtitleOption: Hashable {
    case track(AVMediaSelectionOption)
    case file(VideoSubtitle)

    var label: String {
        switch self {
        case .track(let option): option.displayName
        case .file(let subtitle): subtitle.label
        }
    }

    var isGerman: Bool {
        switch self {
        case .track(let track): VideoLanguage.isGerman(track.extendedLanguageTag)
        // No broadcaster has files in other languages
        case .file: true
        }
    }
}
