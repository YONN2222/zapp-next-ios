import SwiftUI

/// Which question about a download is open.
struct DownloadDialog {
    enum Page {
        /// Gets the show with its current addresses.
        case quality(MediathekShow)
        case manage
    }

    fileprivate(set) var isOpen = false
    fileprivate(set) var hasFailed = false
    fileprivate(set) var page = Page.manage
    fileprivate(set) var error = ""

    mutating func open(_ page: Page) {
        self.page = page
        isOpen = true
    }

    mutating func fail(_ text: String) {
        error = text
        hasFailed = true
    }
}

extension View {
    func downloadDialog(_ dialog: Binding<DownloadDialog>, for download: PersistedMediathekShow?) -> some View {
        modifier(DownloadDialogs(dialog: dialog, download: download))
    }
}

private struct DownloadDialogs: ViewModifier {
    @EnvironmentObject private var library: MediathekRepository
    @Binding var dialog: DownloadDialog
    let download: PersistedMediathekShow?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(title, isPresented: $dialog.isOpen, titleVisibility: .visible) {
                switch dialog.page {
                case .quality(let show):
                    ForEach(show.downloadQualities, id: \.self) { quality in
                        Button(quality.localizedName) { library.startDownload(show: show, quality: quality) }
                    }
                case .manage:
                    if let download { actions(for: download) }
                }
            } message: {
                if case .manage = dialog.page, let download, let error = download.downloadError, download.downloadStatus == .failed {
                    Text(error.text)
                }
            }
            .alert("download_error_title", isPresented: $dialog.hasFailed) {} message: { Text(dialog.error) }
    }

    private var title: String {
        if case .manage = dialog.page, let download { return download.downloadText }
        return String(localized: "download_choose_quality")
    }

    /// Everything that can be done in the current state.
    @ViewBuilder
    private func actions(for download: PersistedMediathekShow) -> some View {
        switch download.downloadStatus {
        case .queued, .waitingForWifi, .waitingForInternet, .waitingForSpace, .downloading:
            Button("download_pause") { DownloadManager.shared.pause(download.apiId) }
            deleteButton("download_cancel", download)
        case .paused:
            resumeButton("download_resume", download)
            deleteButton("download_cancel", download)
        case .failed:
            resumeButton("try_again", download)
            deleteButton("download_cancel", download)
        case .fileMissing:
            resumeButton("download_again", download)
            deleteButton("download_remove", download)
        case .completed, .none:
            deleteButton("download_delete", download)
        }
    }

    @ViewBuilder
    private func resumeButton(_ title: LocalizedStringKey, _ download: PersistedMediathekShow) -> some View {
        if BuildConfiguration.downloadsEnabled {
            Button(title) { DownloadManager.shared.resume(download.apiId) }
        }
    }

    private func deleteButton(_ title: LocalizedStringKey, _ download: PersistedMediathekShow) -> some View {
        Button(title, role: .destructive) { library.deleteDownload(apiId: download.apiId) }
    }
}

extension PersistedMediathekShow {
    /// The state of the download in a few words, the same everywhere.
    var downloadText: String {
        switch downloadStatus {
        case .none: ""
        case .queued, .downloading: String(localized: "download_percent \(downloadProgress)")
        case .waitingForWifi: String(localized: "download_waiting_wifi")
        case .waitingForInternet: String(localized: "download_waiting_internet")
        case .waitingForSpace: String(localized: "download_waiting_space")
        case .paused: String(localized: "download_paused \(downloadProgress)")
        case .completed: String(localized: "downloaded")
        case .failed: String(localized: "download_failed")
        case .fileMissing: String(localized: "download_file_missing")
        }
    }
}

private extension DownloadError {
    var text: String {
        switch self {
        case .blocked: String(localized: "download_error_blocked")
        case .gone: String(localized: "download_error_gone")
        case .storage: String(localized: "download_error_storage")
        case .connection: String(localized: "download_error_connection")
        case .other: String(localized: "download_not_started")
        }
    }
}
