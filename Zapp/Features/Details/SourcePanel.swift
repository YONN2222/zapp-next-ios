import SwiftUI

/// Says where a series or film comes from. With several broadcasters it opens the choice.
struct SourceLine: View {
    @EnvironmentObject private var choices: SourceChoiceStore
    @EnvironmentObject private var channels: ChannelRepository
    @ObservedObject var model: DetailsModel
    /// Loads the video again after another choice.
    let onChange: () -> Void

    var body: some View {
        let names = model.channelNames
        if !names.isEmpty {
            if model.offers.count > 1 {
                Menu {
                    Picker("source_choice", selection: Binding(
                        get: { model.playingSource },
                        set: { source in
                            guard let source else { return }
                            choices.choose(source, for: model.item)
                            onChange()
                        }
                    )) {
                        ForEach(model.offers, id: \.source) { Text(model.sourceTitle(of: $0)).tag(Optional($0.source)) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        line(names)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("details-source")
            } else {
                line(names).padding(.top, 8)
            }
        }
    }

    private func line(_ names: [String]) -> some View {
        HStack(spacing: 8) {
            ForEach(names, id: \.self) { name in
                if let logo = logo(of: name) {
                    ChannelLogoView(channel: logo).frame(width: 34, height: 18).accessibilityHidden(true)
                }
            }
            Text(names.joined(separator: ", "))
                .font(.barlow(.subheadline))
                .foregroundStyle(Color.zappSecondaryText)
        }
    }

    private func logo(of name: String) -> Channel? {
        guard let key = ChannelTable.shared.find(name: name) else { return nil }
        return channels.all.first { $0.logo_name != nil && ChannelTable.shared.find(liveId: $0.id)?.channel == key.channel }
    }
}
