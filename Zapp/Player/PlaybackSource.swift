import Foundation

/// What the player plays.
enum PlaybackSource {
    case live(Channel)
    /// With a file if the show was downloaded.
    case show(MediathekShow, file: URL? = nil)

    var show: MediathekShow? {
        if case .show(let show, _) = self { show } else { nil }
    }

    var channel: Channel? {
        if case .live(let channel) = self { channel } else { nil }
    }

    var file: URL? {
        if case .show(_, let file) = self { file } else { nil }
    }

    var title: String {
        switch self {
        case .live(let channel): channel.name
        case .show(let show, _): show.topic.isEmpty ? show.title : show.topic
        }
    }

    /// "Folge 3, ARTE", or only the channel of a film.
    var subtitle: String? {
        switch self {
        case .live(let channel):
            return channel.subtitle
        case .show(let show, _):
            let channel = ChannelTable.shared.name(ofChannelNamed: show.channel)
            return title == show.title ? channel : "\(show.titleBesideSeries), \(channel)"
        }
    }
}
