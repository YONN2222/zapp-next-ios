import SwiftUI

/// What a channel shows right now, on its picture. A tap plays, on the live page a long press opens the menu of the channel.
struct LiveCard: View {
    static let height: CGFloat = 122
    /// Beside it on wide screens are two lines of small cards.
    static let leadHeight: CGFloat = 214
    static let wideLeadHeight = 2 * height + 10

    @EnvironmentObject private var playback: PlaybackStarter
    @EnvironmentObject private var guide: ProgramGuide
    let channel: Channel
    let now: Date
    /// The large one at the top.
    var isLead = false
    var leadHeight = leadHeight
    /// Opens the sheet of the channel, nil where there is none.
    var onDetails: (() -> Void)?

    private var show: Broadcast? { guide.current(channel.id, at: now) }

    var body: some View {
        Button { playback.play(channel) } label: { card }
            .buttonStyle(CardButtonStyle())
            .contextMenu {
                if let onDetails { ChannelMenu(channel: channel, onDetails: onDetails) }
            }
        .disabled(channel.streamUrl == nil)
        .opacity(channel.streamUrl == nil ? 0.45 : 1)
        .overlay(alignment: .bottomTrailing) {
            if isLead, let onDetails { moreButton(onDetails) }
        }
    }

    private var card: some View {
        picture
            .overlay(alignment: .topLeading) { logo }
            .overlay(alignment: .topTrailing) { if isLead { liveMark } }
            .overlay(alignment: .bottomLeading) { texts }
            .cover(cornerRadius: isLead ? 24 : 18)
            .contentShape(.rect)
            // The card has a fixed height, so its texts stop growing early
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement()
            .accessibilityLabel([channel.name, show?.title, details].compactMap { $0 }.joined(separator: ", "))
            .accessibilityIdentifier("live-\(channel.id)")
    }

    @ViewBuilder
    private var picture: some View {
        Group {
            if let url = show?.pictureUrl {
                CatalogImage(url: url)
            } else {
                (Color(hex: channel.color ?? "") ?? .zappSurface)
                    .overlay { Color.black.opacity(0.3) }
                    // At the top, where no title can reach it
                    .overlay(alignment: .top) {
                        ChannelLogoView(channel: channel)
                            .frame(height: isLead ? 62 : 26)
                            .padding(.top, isLead ? 34 : 13)
                            .padding(.horizontal, 24)
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isLead ? leadHeight : Self.height)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom).frame(height: 40)
        }
    }

    @ViewBuilder
    private var logo: some View {
        // Without a picture the logo is already there
        if show?.pictureUrl != nil {
            ChannelLogoView(channel: channel)
                .padding(.horizontal, isLead ? 13 : 9)
                .padding(.vertical, isLead ? 8 : 6)
                .frame(width: isLead ? 68 : 50, height: isLead ? 38 : 28)
                .glassSurface(in: .capsule)
                .padding(isLead ? 14 : 9)
        }
    }

    private var liveMark: some View {
        HStack(spacing: 7) {
            Circle().fill(Color.zappSignal).frame(width: 8, height: 8)
            Text("nav_live").font(.barlow(.subheadline, .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 38)
        .glassSurface(in: .capsule)
        .padding(14)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(show?.title ?? channel.name)
                .font(isLead ? .barlow(.title3) : .barlow(.subheadline, .semibold))
                .lineLimit(2)
            if let details {
                Text(details)
                    .font(.barlow(isLead ? .subheadline : .footnote))
                    .lineLimit(1)
                    .foregroundStyle(.white.opacity(0.8))
            }
            if let show {
                WatchProgressBar(progress: show.progress(at: now)).padding(.top, 4)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .padding(.horizontal, isLead ? 18 : 12)
        .padding(.trailing, isLead ? 56 : 0)
        .padding(.bottom, isLead ? 16 : 11)
        .padding(.top, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        // As high as the texts, because many pictures have texts of their own
        .background {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.78), location: 0.32),
                .init(color: .black.opacity(0.92), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    /// "bis 22:15 Uhr", on the large card also what comes next.
    private var details: String? {
        guard let show else { return nil }
        guard isLead else {
            let end = String(localized: "until_time \(show.end.formatted(date: .omitted, time: .shortened))")
            return channel.isRegional ? "\(channel.name), \(end)" : end
        }
        let remaining = String(localized: "live_remaining \(show.remainingMinutes(at: now))")
        guard let next = guide.next(channel.id, after: now).first else { return remaining }
        return String(localized: "live_then \(remaining) \(next.title)")
    }

    private func moreButton(_ onDetails: @escaping () -> Void) -> some View {
        Button("more", systemImage: "ellipsis", action: onDetails)
            .roundButton()
            .padding(12)
            .accessibilityHidden(true)
    }
}

/// The menu of a long press.
struct ChannelMenu: View {
    @EnvironmentObject private var settings: AppSettings
    let channel: Channel
    let onDetails: () -> Void

    var body: some View {
        let isFavorite = settings.liveFavorites.keys.contains(channel.id)
        Button(isFavorite ? "remove_favorite" : "add_favorite", systemImage: isFavorite ? "star.slash" : "star") {
            settings.liveFavorites.keys.formSymmetricDifference([channel.id])
        }
        Button("channel_details", systemImage: "info.circle", action: onDetails)
    }
}

/// Cards get a little smaller under the finger.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
