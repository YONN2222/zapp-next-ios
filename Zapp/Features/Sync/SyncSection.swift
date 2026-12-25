import SwiftUI

/// Part of the page "Sicherung": connects the app with the cloud of the user.
struct SyncSection: View {
    @EnvironmentObject private var profiles: ProfileStore
    @ObservedObject private var state = SyncState.shared
    @StateObject private var model = SyncModel()

    var body: some View {
        Section {
            // This row is always there, so the sheet stays open while the others change
            Text("sync_description")
                .foregroundStyle(Color.zappSecondaryText)
                .sheet(isPresented: $model.isPanelOpen) { SyncSheet(model: model) }
                .onChange(of: state.isRunning) { _, isRunning in
                    if let status, !isRunning { AccessibilityNotification.Announcement(status).post() }
                }
            if let account = state.account {
                connection(account)
            } else {
                row("sync_nextcloud", opens: .nextcloudForm).accessibilityIdentifier("sync-nextcloud")
                row("sync_webdav", opens: .webDavForm).accessibilityIdentifier("sync-webdav")
            }
        } header: {
            Text("sync").font(.barlow(.headline))
        } footer: {
            Text("sync_not_encrypted").font(.barlow(.footnote))
        }
        // With a single one it is the same as not to connect at all, unless it is already switched off
        if state.account != nil && (profiles.profiles.count > 1 || !state.onlyHere.isEmpty) { profileSwitches }
    }

    private func row(_ title: LocalizedStringKey, opens panel: SyncPanel) -> some View {
        Button { model.open(panel) } label: {
            LabeledContent {
                Image(systemName: "chevron.right")
            } label: {
                Text(title)
            }
        }
    }

    /// Whether it works, or why not.
    private var status: String? {
        if state.isRunning { return String(localized: "sync_running") }
        if let problem = state.problem { return problem.text }
        return lastSync
    }

    private var lastSync: String? {
        state.lastSyncAt.map { String(localized: "sync_last \($0.formatted(.relative(presentation: .named)))") }
    }

    @ViewBuilder
    private func connection(_ account: SyncState.Account) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("sync_connected \(account.name) \(account.folderUrl.host() ?? "")").font(.barlow(.headline))
            if let status { PanelText(status) }
            if state.problem != nil, !state.isRunning, let lastSync { PanelText(lastSync) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sync-status")

        Button("sync_now", action: model.syncNow)
            .disabled(state.isRunning)
            .accessibilityIdentifier("sync-now")
        if state.problem == .signIn || state.problem == .keyStore {
            Button("sync_sign_in_again") { model.open(account.nextcloudUrl == nil ? .webDavForm : .nextcloudForm) }
        }
        Button("sync_disconnect") { model.open(.disconnect) }
            .accessibilityIdentifier("sync-disconnect")
    }

    private var profileSwitches: some View {
        Section {
            ForEach(profiles.profiles) { profile in
                let isSynced = !state.onlyHere.contains(profile.id)
                Toggle(isOn: Binding(get: { isSynced }, set: { model.setSynced(profile.id, $0) })) {
                    Text(profile.name)
                    Text(isSynced ? "sync_profile_on" : "sync_profile_off")
                }
            }
        }
    }
}

extension SyncProblem {
    var text: String {
        switch self {
        case .offline: String(localized: "sync_offline")
        case .certificate: String(localized: "sync_certificate")
        case .signIn: String(localized: "sync_refused")
        case .address: String(localized: "sync_wrong_address")
        case .broken: String(localized: "sync_broken")
        case .newer: String(localized: "sync_newer")
        case .tooLarge: String(localized: "sync_too_large")
        case .almostTooLarge: String(localized: "sync_almost_too_large")
        case .noVersions: String(localized: "sync_no_versions")
        case .busy: String(localized: "sync_busy")
        case .full: String(localized: "sync_full")
        case .tooManyProfiles: String(localized: "sync_too_many_profiles")
        case .keyStore: String(localized: "sync_no_key")
        case .server: String(localized: "sync_server")
        }
    }
}
