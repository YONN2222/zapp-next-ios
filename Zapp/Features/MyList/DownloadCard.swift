import SwiftUI

/// Plays the finished download when tapped. All others show their state and what can be done with them.
struct DownloadCard: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var playback: PlaybackStarter
    let download: PersistedMediathekShow
    @State private var dialog = DownloadDialog()

    var body: some View {
        Button(action: open) {
            LandscapeCard(
                title: download.show.titleBesideSeries,
                subtitle: subtitle,
                progress: showsProgress ? Double(download.downloadProgress) / 100 : nil
            ) {
                ShowImage(show: download)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                library.deleteDownload(apiId: download.apiId)
            } label: {
                Label("download_delete", systemImage: "trash")
            }
        }
        .downloadDialog($dialog, for: download)
        .accessibilityIdentifier("download")
    }

    /// Size or state, then the series.
    private var subtitle: String {
        let size = download.downloadedBytes > 0 ? download.downloadedBytes.formatted(.byteCount(style: .file)) : nil
        let topic = download.show.topic
        return [
            download.downloadStatus == .completed ? size : download.downloadText,
            topic.isEmpty || topic == download.show.title ? download.show.channel : topic
        ].compactMap { $0 }.joined(separator: ", ")
    }

    private var showsProgress: Bool {
        download.downloadStatus.isUnfinished || download.downloadStatus == .paused
    }

    private func open() {
        // The file can have been deleted since the list was opened
        DownloadManager.shared.checkFiles()
        if library.download(of: [download.apiId])?.isPlayable == true {
            playback.play(download.show)
        } else {
            dialog.open(.manage)
        }
    }
}
