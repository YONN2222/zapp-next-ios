import SwiftUI
import UniformTypeIdentifiers

/// Saves everything of the profiles in one file and reads such a file again.
struct BackupPage: View {
    @EnvironmentObject private var profiles: ProfileStore
    /// Nil for all profiles.
    @State private var exportedProfile: String?
    @State private var document: BackupDocument?
    @State private var picksFile = false
    @State private var file: BackupFile?
    @State private var asksForImport = false
    @State private var message = ""
    @State private var showsMessage = false

    var body: some View {
        SettingsForm {
            Section {
                if profiles.profiles.count > 1 {
                    Picker("profiles", selection: $exportedProfile) {
                        Text("all_profiles").tag(String?.none)
                        ForEach(profiles.profiles) { Text($0.name).tag(String?.some($0.id)) }
                    }
                }
                Button("backup_save") { document = BackupDocument(file: profiles.makeBackup(of: exportedProfile)) }
                    .accessibilityIdentifier("backup-save")
                Button("backup_load") { picksFile = true }
                    .accessibilityIdentifier("backup-load")
            } footer: {
                Text("backup_description").font(.barlow(.footnote))
            }
            SyncSection()
        }
        .navigationTitle("backup_and_sync")
        .fileExporter(
            isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } }),
            document: document, contentType: .json, defaultFilename: fileName
        ) { result in
            if case .failure = result { show("backup_not_saved") }
        }
        .fileImporter(isPresented: $picksFile, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            Task {
                // The dialog of the system has to be gone before a sheet can open
                try? await Task.sleep(for: .milliseconds(600))
                read(url)
            }
        }
        .sheet(isPresented: $asksForImport) { [file] in
            if let file { BackupImportSheet(file: file) }
        }
        .alert("backup", isPresented: $showsMessage) {} message: { Text(message) }
    }

    private var fileName: String {
        "Zapp-" + Date().formatted(.iso8601.year().month().day())
    }

    private func show(_ text: String.LocalizationValue) {
        message = String(localized: text)
        showsMessage = true
    }

    private func read(_ url: URL) {
        // Files of other apps need this permission for a moment
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            file = try BackupImport.read(url)
            asksForImport = true
        } catch BackupFile.ReadError.newer {
            show("backup_newer")
        } catch {
            show("backup_broken")
        }
    }
}

/// One import of a file. It adds only once, however often the button is tapped.
@MainActor
@Observable
final class BackupImport {
    /// The same limit as on Android.
    nonisolated static let maximumBytes = 100_000_000

    private(set) var result: LocalizedStringResource?

    /// Looks at the size before the file is in memory.
    static func read(_ url: URL) throws -> BackupFile {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= maximumBytes else { throw BackupFile.ReadError.broken }
        return try BackupFile(data: Data(contentsOf: url))
    }

    func load(_ file: BackupFile, into profiles: ProfileStore) {
        guard result == nil else { return }
        do {
            try profiles.apply(profiles.changes(by: file), of: file)
            result = "backup_loaded"
        } catch {
            result = "backup_too_many_profiles"
        }
    }
}

/// What the file would add, before anything happens.
private struct BackupImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var profiles: ProfileStore
    let file: BackupFile
    @State private var backupImport = BackupImport()
    @State private var asksForPin = false
    @State private var pinFailed = false

    var body: some View {
        let changes = profiles.changes(by: file)
        FormSheet(title: "backup_load") {
            if let result = backupImport.result {
                Text(result)
            } else if asksForPin {
                if pinFailed { Text("pin_not_saved") }
                PinCreation { pin in
                    pinFailed = !profiles.kidsPin.set(pin)
                    if !pinFailed { backupImport.load(file, into: profiles) }
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(changes) { change in
                    Section {
                        Text(change.target == nil ? "backup_new_profile" : "backup_known_profile")
                        Text("backup_numbers \(change.newSaved) \(change.newProgress) \(change.newHistory)")
                    } header: {
                        Text(change.profile.name).font(.barlow(.headline))
                    }
                }
            }
        } action: {
            if backupImport.result != nil {
                Button("done") { dismiss() }
            } else if !asksForPin {
                Button("backup_add") {
                    // Nobody gets a kids profile that can be left without a PIN
                    if !profiles.kidsPin.isSet && changes.contains(where: { $0.target == nil && $0.profile.isKids }) {
                        asksForPin = true
                    } else {
                        backupImport.load(file, into: profiles)
                    }
                }
                .accessibilityIdentifier("backup-add")
            }
        }
    }
}

private struct BackupDocument: FileDocument {
    static let readableContentTypes = [UTType.json]

    let file: BackupFile

    init(file: BackupFile) {
        self.file = file
    }

    /// Only needed by the protocol, files are read with the importer.
    init(configuration: ReadConfiguration) throws {
        file = try BackupFile(data: configuration.file.regularFileContents ?? Data())
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try file.data())
    }
}
