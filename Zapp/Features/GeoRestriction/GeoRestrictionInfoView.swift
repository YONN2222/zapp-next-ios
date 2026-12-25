import SwiftUI

/// Tells viewers outside of Germany that not everything can be played there.
struct GeoRestrictionInfoView: View {
    let regionDescription: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelText(String.localizedStringWithFormat(String(localized: "geo_restriction_message_region"), regionDescription))
            Button("geo_restriction_cta", action: onDismiss)
                .mainButton()
        }
    }
}
