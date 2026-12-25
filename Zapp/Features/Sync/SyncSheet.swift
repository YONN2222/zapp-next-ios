import SafariServices
import SwiftUI

/// The steps of connecting, and the question before disconnecting.
struct SyncSheet: View {
    @ObservedObject var model: SyncModel

    var body: some View {
        FormSheet(title: isDisconnecting ? "sync_disconnect" : "sync") {
            switch model.panel {
            case .nextcloudForm: nextcloudForm
            case .webDavForm: webDavForm
            case .connecting:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("sync_connecting")
                }
            case .signIn(let page): signIn(page)
            case .profiles(_, let firstTime): FirstTimeForm(model: model, firstTime: firstTime)
            case .disconnect: disconnectQuestion
            case .failure(let problem): Text(problem.text)
            }
        } action: {
            switch model.panel {
            case .nextcloudForm:
                connectButton(isEnabled: !model.address.isBlank, action: model.connectNextcloud)
            case .webDavForm:
                connectButton(
                    isEnabled: ![model.address, model.name, model.password].contains(where: \.isBlank), action: model.connectWebDav
                )
            case .profiles(let account, let firstTime):
                Button("sync_start") { model.confirm(account, firstTime) }.accessibilityIdentifier("sync-start")
            default:
                EmptyView()
            }
        }
    }

    private var isDisconnecting: Bool {
        if case .disconnect = model.panel { true } else { false }
    }

    private func connectButton(isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button("sync_connect", action: action).disabled(!isEnabled).accessibilityIdentifier("sync-connect")
    }

    private var nextcloudForm: some View {
        Section {
            TextField("sync_address", text: $model.address)
                .keyboardType(.URL)
                .submitLabel(.go)
                .onSubmit { if !model.address.isBlank { model.connectNextcloud() } }
                .typedExactly()
                .accessibilityIdentifier("sync-address")
        } footer: {
            Text("sync_nextcloud_description").font(.barlow(.footnote))
        }
    }

    private var webDavForm: some View {
        Section {
            TextField("sync_folder_address", text: $model.address)
                .keyboardType(.URL)
                .typedExactly()
                .accessibilityIdentifier("sync-address")
            TextField("sync_user", text: $model.name)
                .textContentType(.username)
                .typedExactly()
                .accessibilityIdentifier("sync-user")
            SecureField("sync_password", text: $model.password)
                .textContentType(.password)
                .accessibilityIdentifier("sync-password")
        } footer: {
            Text("sync_webdav_description").font(.barlow(.footnote))
        }
    }

    private func signIn(_ page: URL) -> some View {
        Section {
            Button("sync_open_page", systemImage: "arrow.up.right") { model.showsLoginPage = true }
                .accessibilityIdentifier("sync-open-page")
                // Closes by itself as soon as the user has signed in
                .sheet(isPresented: $model.showsLoginPage) { SafariPage(address: page).ignoresSafeArea() }
        } footer: {
            Text("sync_sign_in").font(.barlow(.footnote))
        }
    }

    private var disconnectQuestion: some View {
        Section {
            Button("sync_keep_file") { model.disconnect(deletesFile: false) }.accessibilityIdentifier("sync-keep-file")
            Button("sync_delete_file", role: .destructive) { model.disconnect(deletesFile: true) }
        } footer: {
            Text("sync_disconnect_question").font(.barlow(.footnote))
        }
    }
}

/// Shows the profiles of this device and of the cloud before they come together.
private struct FirstTimeForm: View {
    @ObservedObject var model: SyncModel
    let firstTime: FirstTime

    /// The first sync adds these to the device.
    private var addedIds: [String] {
        let known = Set(firstTime.links.values).union(firstTime.choices)
        return firstTime.file.profiles.keys.filter { !known.contains($0) && !nameInFile($0).isEmpty }.sorted()
    }

    var body: some View {
        if !firstTime.choices.isEmpty {
            Section {
                Picker("profiles", selection: $model.chosenId) {
                    ForEach(firstTime.choices, id: \.self) { Text(nameInFile($0)).tag(String?.some($0)) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } footer: {
                Text("sync_choose_profile").font(.barlow(.footnote))
            }
        }
        if !firstTime.localProfiles.isEmpty || !addedIds.isEmpty {
            Section {
                ForEach(firstTime.localProfiles) { profile in
                    Toggle(isOn: isSynced(profile.id)) {
                        Text(profile.name)
                        Text(detail(of: profile))
                    }
                }
                ForEach(addedIds, id: \.self) { id in
                    LabeledContent {} label: {
                        Text(nameInFile(id))
                        Text("sync_profile_added")
                    }
                }
            } footer: {
                Text("sync_first_time").font(.barlow(.footnote))
            }
        }
    }

    private func isSynced(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !model.onlyHere.contains(id) },
            set: { isSynced in
                if isSynced { model.onlyHere.remove(id) } else { model.onlyHere.insert(id) }
            }
        )
    }

    private func detail(of profile: LocalProfile) -> String {
        if model.onlyHere.contains(profile.id) { return String(localized: "sync_profile_off") }
        if firstTime.links[profile.id] != nil { return String(localized: "sync_profile_joined") }
        return profile.isEmpty ? String(localized: "sync_profile_empty") : String(localized: "sync_profile_new")
    }

    /// Empty if the profile was deleted.
    private func nameInFile(_ id: String) -> String {
        firstTime.file.profiles[id]?.profileEntry?.value?["name"]?.asText ?? ""
    }
}

private extension View {
    /// For addresses and names.
    func typedExactly() -> some View {
        textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}

/// The browser of the system, so the app never sees what is typed in there.
private struct SafariPage: UIViewControllerRepresentable {
    let address: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: address)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
