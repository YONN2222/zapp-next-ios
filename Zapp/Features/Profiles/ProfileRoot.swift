import SwiftUI

/// The app, and above it the choice of the profile at a cold start. Also asks for the PIN when a link or
/// a notification wants to leave a kids profile.
struct ProfileRoot<AppContent: View>: View {
    @EnvironmentObject private var profiles: ProfileStore
    @ViewBuilder let content: AppContent
    @State private var showsChoice = ProfileStore.shared.isChoosing

    var body: some View {
        ZStack {
            if !profiles.isChoosing { content }
            if showsChoice {
                ProfileChoicePage { showsChoice = false }.zIndex(1)
            }
        }
        // The main view is not there yet while somebody chooses a profile
        .onOpenURL { url in
            if let target = AppTarget(url: url) { profiles.open(target) }
        }
        .titledSheet("pin_enter", isPresented: Binding(
            get: { profiles.requested != nil },
            set: { if !$0 { profiles.cancelRequest() } }
        ), onDismiss: profiles.openRequestedTarget) {
            if let requested = profiles.requested { ProfilePin(profile: requested) }
        }
    }
}

/// "Wer schaut?" on the whole screen. The picture of the chosen profile flies to its place in the header of home.
struct ProfileChoicePage: View {
    private static let pictureSize: CGFloat = 116

    @EnvironmentObject private var profiles: ProfileStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Namespace private var pictures
    @State private var isGrowing = false
    @State private var isLeaving = false
    @State private var width: CGFloat = 0
    let onFinished: () -> Void

    private var isChosen: Bool { !profiles.isChoosing }

    /// Only home has the header with the picture.
    private var fliesToHeader: Bool {
        let settings = profiles.session.settings
        return !reducesMotion && settings.startPage == .home && !settings.classicMode
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.zappBackground.ignoresSafeArea().opacity(isLeaving ? 0 : 1)
            choice.opacity(isLeaving ? 0 : 1)
            if isLeaving && fliesToHeader {
                ProfilePicture(name: profiles.active.picture)
                    .matchedGeometryEffect(id: profiles.active.id, in: pictures)
                    .frame(width: ProfileButton.size, height: ProfileButton.size)
                    // The button around the picture in the header is 5 larger on every side
                    .padding(.trailing, Layout.pageMargin(width) + 5)
                    .padding(.top, 7)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .allowsHitTesting(!isChosen)
        .accessibilityAddTraits(.isModal)
        .onChange(of: isChosen) { if isChosen { leave() } }
    }

    private var choice: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 36) {
                    Text("who_is_watching").font(.barlow(.largeTitle)).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.pictureSize, maximum: 160), spacing: 24)], spacing: 28) {
                        ForEach(profiles.profiles) { card($0) }
                    }
                    .frame(maxWidth: 560)
                }
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func card(_ profile: Profile) -> some View {
        let isPicked = isChosen && profile.id == profiles.active.id
        return Button { profiles.request(profile.id) } label: {
            ProfileCard(profile: profile) {
                ZStack {
                    if !(isPicked && isLeaving && fliesToHeader) {
                        ProfilePicture(name: profile.picture).matchedGeometryEffect(id: profile.id, in: pictures)
                    }
                }
                .frame(width: Self.pictureSize, height: Self.pictureSize)
                .scaleEffect(isPicked && isGrowing ? 1.1 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile")
    }

    private func leave() {
        guard !reducesMotion else {
            withAnimation(.easeOut(duration: 0.2)) { isLeaving = true } completion: { onFinished() }
            return
        }
        withAnimation(.easeOut(duration: 0.18)) { isGrowing = true } completion: {
            withAnimation(.easeInOut(duration: 0.35)) { isLeaving = true } completion: { onFinished() }
        }
    }
}
