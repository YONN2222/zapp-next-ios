import SwiftUI

/// Creates or changes a profile, on a sheet.
struct ProfileForm: View {
    private enum Step {
        case form, pin, pinFailed
    }

    private static let simplePictures = 8

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var profiles: ProfileStore
    private let profile: Profile?
    @State private var name: String
    @State private var picture: String
    @State private var isKids = false
    @State private var step = Step.form
    @State private var asksToDelete = false

    /// Without a profile it creates a new one.
    init(profile: Profile?) {
        self.profile = profile
        _name = State(initialValue: profile?.name ?? "")
        _picture = State(initialValue: profile?.picture ?? ProfileStore.shared.nextPicture)
    }

    var body: some View {
        FormSheet(title: profile == nil ? "add_profile" : "edit_profile") {
            switch step {
            case .form:
                form
            case .pin:
                PinCreation { pin in
                    guard profiles.kidsPin.set(pin) else { return step = .pinFailed }
                    if let profile { open(profile) } else { create() }
                }
                .listRowBackground(Color.clear)
            case .pinFailed:
                Text("pin_not_saved")
            }
        } action: {
            if step == .form {
                Button("save", action: save)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("profile-save")
            }
        }
    }

    @ViewBuilder
    private var form: some View {
        Section {
            HStack(spacing: 14) {
                ProfilePicture(name: picture).frame(width: 56, height: 56)
                TextField("profile_name", text: $name)
                    .submitLabel(.done)
                    .onChange(of: name) { name = String(name.prefix(Profile.maximumNameLength)) }
                    .accessibilityIdentifier("profile-name")
            }
        }
        if profile == nil {
            Section {
                Toggle("kids_profile", isOn: $isKids)
            } footer: {
                Text("kids_profile_description").font(.barlow(.footnote))
            }
        }
        pictures("avatar_simple", Array(Profile.pictures.prefix(Self.simplePictures)))
        pictures("avatar_characters", Array(Profile.pictures.dropFirst(Self.simplePictures)))
        if let profile {
            Section {
                if profile.id != profiles.active.id {
                    Button("switch_to_profile") {
                        if profiles.needsNewPin(toOpen: profile.id) { step = .pin } else { open(profile) }
                    }
                }
                if profiles.canDelete(profile.id) {
                    Button("delete", role: .destructive) { asksToDelete = true }
                        .accessibilityIdentifier("profile-delete")
                        .deleteQuestion(profile, isPresented: $asksToDelete) {
                            dismiss()
                            profiles.delete(profile.id)
                        }
                }
            }
        }
    }

    private func pictures(_ title: LocalizedStringKey, _ names: [String]) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 10)], spacing: 10) {
                ForEach(names, id: \.self) { name in
                    Button { picture = name } label: {
                        ProfilePicture(name: name)
                            .frame(width: 52, height: 52)
                            .overlay { if name == picture { Circle().strokeBorder(.white, lineWidth: 3) } }
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(ProfilePicture.label(name)))
                    .accessibilityAddTraits(name == picture ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text(title).font(.barlow(.headline))
        }
    }

    private func save() {
        if let profile {
            profiles.update(profile.id, name: name, picture: picture)
            dismiss()
        } else if isKids && !profiles.kidsPin.isSet {
            step = .pin
        } else {
            create()
        }
    }

    private func open(_ profile: Profile) {
        dismiss()
        profiles.activate(profile.id)
    }

    private func create() {
        profiles.create(name: name, picture: picture, isKids: isKids)
        dismiss()
    }
}

extension View {
    /// Asks before a profile goes with everything in it.
    func deleteQuestion(_ profile: Profile, isPresented: Binding<Bool>, onDelete: @escaping () -> Void) -> some View {
        confirmationDialog(
            String(localized: "delete_profile_question \(profile.name)"), isPresented: isPresented, titleVisibility: .visible
        ) {
            Button("delete", role: .destructive, action: onDelete)
        } message: {
            if SyncState.shared.isSynced(profile.id) { Text("sync_deleted_everywhere") }
        }
    }
}
