import SVGView
import SwiftUI

/// Logo of a channel for dark backgrounds, or its name if there is no logo.
struct ChannelLogoView: View {
    let channel: Channel

    // These channels have no logo of their own for dark backgrounds
    private static let invertedLogoChannelIds: Set<String> = ["parlamentsfernsehen_1", "parlamentsfernsehen_2"]
    private static let lightLogoChannelIds = invertedLogoChannelIds.union(["kika"])

    var body: some View {
        Group {
            if let logoURL {
                let logo = SVGView(contentsOf: logoURL).aspectRatio(contentMode: .fit)
                if Self.invertedLogoChannelIds.contains(channel.id) {
                    logo.colorInvert()
                } else {
                    logo
                }
            } else {
                Text(channel.name)
                    .font(.barlow(.footnote))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(channel.name)
    }

    private var logoURL: URL? {
        guard let name = channel.logo_name else { return nil }
        let light = Bundle.main.url(forResource: name, withExtension: "svg")
        if Self.lightLogoChannelIds.contains(channel.id) {
            return light
        }
        return Bundle.main.url(forResource: "\(name)_dark", withExtension: "svg") ?? light
    }
}

#Preview {
    HStack {
        ChannelLogoView(channel: Channel(id: "zdf", name: "ZDF", logo_name: "channel_logo_zdf"))
        ChannelLogoView(channel: Channel(id: "x", name: "Test Channel"))
    }
    .frame(height: 40)
    .padding()
    .background(.black)
}
