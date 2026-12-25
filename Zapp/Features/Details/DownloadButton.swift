import SwiftUI

/// Starts the download of a video, afterwards shows its state and what can be done with it.
struct DownloadButton: View {
    @EnvironmentObject private var library: MediathekRepository
    /// The video at every broadcaster that offers it, so none of them offers it again.
    let showIds: [String]
    /// Title of the video for lists, where the button is only an icon.
    var compactFor: String?
    /// Gives the show with its current addresses.
    let loadShow: () async throws -> MediathekShow
    @State private var isLoading = false
    @State private var dialog = DownloadDialog()

    private var download: PersistedMediathekShow? { library.download(of: showIds) }

    private var title: String { download?.downloadText ?? String(localized: "show_download") }

    var body: some View {
        content
            .accessibilityIdentifier("download-button")
            .downloadDialog($dialog, for: download)
            .onChange(of: [download?.apiId ?? ""] + showIds, initial: true) { library.rememberOffers(showIds) }
    }

    @ViewBuilder
    private var content: some View {
        if download == nil && !BuildConfiguration.downloadsEnabled {
            EmptyView()
        } else if let compactFor {
            Button(action: open) {
                Group { if isLoading { ProgressView() } else { Image(systemName: icon) } }
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .overlay { if let progress { ring(progress) } }
            .accessibilityLabel(Text(verbatim: "\(title), \(compactFor)"))
            .disabled(isLoading)
        } else {
            Button(action: open) {
                Label(title, systemImage: icon)
            }
            .sideButton()
            .disabled(isLoading)
        }
    }

    private var icon: String {
        switch download?.downloadStatus {
        case .completed: "checkmark"
        case .paused: "pause.fill"
        case .failed, .fileMissing: "arrow.clockwise"
        default: "arrow.down.to.line"
        }
    }

    /// From 0 to 1 while it loads or waits.
    private var progress: Double? {
        guard let download, download.downloadStatus.isUnfinished else { return nil }
        return Double(download.downloadProgress) / 100
    }

    private func ring(_ progress: Double) -> some View {
        Circle()
            .trim(from: 0, to: progress)
            .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func open() {
        if download != nil {
            dialog.open(.manage)
            return
        }
        isLoading = true
        Task {
            do {
                let show = try await loadShow()
                if show.downloadQualities.isEmpty { dialog.fail(String(localized: "download_not_offered")) } else { dialog.open(.quality(show)) }
            } catch {
                dialog.fail(playbackErrorText(error))
            }
            isLoading = false
        }
    }
}
