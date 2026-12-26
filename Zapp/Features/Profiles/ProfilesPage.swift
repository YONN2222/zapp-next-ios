import SwiftUI

/// Create, change and delete profiles.
struct ProfilesPage: View {
    @EnvironmentObject private var profiles: ProfileStore
    @EnvironmentObject private var settings: AppSettings
    /// Nil for a new one.
    @State private var edited: Profile?
    @State private var isOpen = false
    /// The profile that is asked about.
    @State private var deletedId: String?
    @State private var changesPin = false
    @State private var pinFailed = false

    var body: some View {
        SettingsForm {
            Section {
                ForEach(profiles.profiles) { profile in
                    Button { open(profile) } label: { row(profile) }
                        .accessibilityIdentifier("edit-profile")
                        .swipeActions {
                            // Without the role the row would be gone before the answer
                            if profiles.canDelete(profile.id) { Button("delete") { deletedId = profile.id }.tint(.red) }
                        }
                        .deleteQuestion(profile, isPresented: Binding(get: { deletedId == profile.id }, set: { if !$0 { deletedId = nil } })) {
                            withAnimation { profiles.delete(profile.id) }
                        }
                }
                if profiles.profiles.count < ProfileStore.maximumCount {
                    Button { open(nil) } label: {
                        Label("add_profile", systemImage: "plus")
                    }
                    .accessibilityIdentifier("add-profile")
                }
            }
            if profiles.profiles.count > 1 {
                Section {
                    Toggle("ask_at_start", isOn: $settings.asksForProfile)
                }
            }
            if profiles.profiles.contains(where: \.isKids) {
                Section {
                    Button("pin_change") {
                        pinFailed = false
                        changesPin = true
                    }
                }
            }
        }
        .navigationTitle("profiles")
        .sheet(isPresented: $isOpen) { [edited] in ProfileForm(profile: edited) }
        .titledSheet("pin_change", isPresented: $changesPin) {
            if pinFailed {
                PanelText(String(localized: "pin_not_saved"))
            } else {
                PinCreation { pin in
                    if profiles.kidsPin.set(pin) { changesPin = false } else { pinFailed = true }
                }
            }
        }
    }

    private func row(_ profile: Profile) -> some View {
        let isActive = profile.id == profiles.active.id
        let facts = [isActive ? String(localized: "active_profile") : nil, profile.isKids ? String(localized: "kids_profile") : nil]
            .compactMap { $0 }
        return LabeledContent {
            Image(systemName: "chevron.right")
        } label: {
            HStack(spacing: 14) {
                ProfilePicture(name: profile.picture).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                    if !facts.isEmpty {
                        Text(facts.joined(separator: ", ")).font(.barlow(.subheadline)).foregroundStyle(Color.zappSecondaryText)
                    }
                }
            }
        }
    }

    private func open(_ profile: Profile?) {
        edited = profile
        isOpen = true
    }
}
