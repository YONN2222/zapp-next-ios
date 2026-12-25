import SwiftUI

/// What one should know before the first video.
struct OnboardingView: View {
    @Binding var isPresented: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZappMark(size: 120)
                VStack(spacing: 8) {
                    Text("onboarding_welcome_title")
                        .font(.barlow(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text("onboarding_welcome_subtitle")
                        .font(.barlow(.body))
                        .foregroundStyle(Color.zappSecondaryText)
                }
                .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 16) {
                    note("globe", "onboarding_geo_message")
                    note("info.circle", "onboarding_disclaimer_message")
                }
                .padding(20)
                .background(Color.zappSurface, in: .rect(cornerRadius: Layout.panelCornerRadius))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .padding(32)
        }
        // In the middle as long as it fits
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("onboarding_get_started") { isPresented = false }
                .mainButton()
                .frame(maxWidth: 480)
                .padding(.horizontal, 32)
                .padding(.bottom, 16)
                .accessibilityIdentifier("onboarding-done")
        }
        .background(Color.zappBackground)
    }

    private func note(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
            Text(text)
                .font(.barlow(.body))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    OnboardingView(isPresented: .constant(true))
}
