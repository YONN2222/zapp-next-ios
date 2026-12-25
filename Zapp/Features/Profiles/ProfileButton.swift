import SwiftUI

/// The picture of the active profile in the header of home. Opens the choice, and is not there with only one profile.
struct ProfileButton: View {
    static let size: CGFloat = 34

    @EnvironmentObject private var profiles: ProfileStore
    @State private var isOpen = false
    /// Needs the PIN first.
    @State private var wanted: Profile?

    var body: some View {
        if profiles.profiles.count > 1 {
            Button {
                wanted = nil
                isOpen = true
            } label: {
                ProfilePicture(name: profiles.active.picture)
                    .frame(width: Self.size, height: Self.size)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("who_is_watching"))
            .accessibilityValue(Text(profiles.active.name))
            .accessibilityIdentifier("open-profiles")
            .titledSheet(wanted == nil ? "who_is_watching" : "pin_enter", isPresented: $isOpen) {
                if let wanted {
                    ProfilePin(profile: wanted)
                } else {
                    choice
                }
            }
        }
    }

    private var choice: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 14)], spacing: 18) {
            ForEach(profiles.profiles) { profile in
                let isActive = profile.id == profiles.active.id
                Button { pick(profile) } label: {
                    ProfileCard(profile: profile) {
                        ProfilePicture(name: profile.picture)
                            .frame(width: 76, height: 76)
                            .overlay { if isActive { Circle().strokeBorder(.white, lineWidth: 3) } }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isActive ? .isSelected : [])
                .accessibilityIdentifier("profile")
            }
        }
    }

    private func pick(_ profile: Profile) {
        if profiles.needsPin(toOpen: profile.id) || profiles.needsNewPin(toOpen: profile.id) {
            wanted = profile
        } else {
            isOpen = false
            profiles.activate(profile.id)
        }
    }
}
