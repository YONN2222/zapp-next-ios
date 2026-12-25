import Foundation
import Testing
@testable import Zapp

@MainActor
struct ChannelFilterTests {
    private func item(_ channel: String?, _ source: Broadcaster = .ard) -> CatalogItem {
        CatalogItem(id: channel ?? "none", source: source, kind: .video, title: "Film", channel: channel)
    }

    /// Spellings that the sources really delivered on 24 December 2026.
    @Test(arguments: [
        ("WDR Düsseldorf", "wdr"), ("SWR RLP", "swr"), ("MDR SACHSEN-ANHALT", "mdr"), ("BR Fernsehen Süd", "br"),
        ("ARD alpha", "ard_alpha"), ("ARD-alpha", "ard_alpha"), ("ARD", "das_erste"), ("Das Erste", "das_erste"),
        ("rbtv", "rb"), ("Funk.net", "funk"), ("3Sat", "dreisat"), ("ZDF-tivi", "zdf"),
        ("ARTE.DE", "arte"), ("PHOENIX", "phoenix"), (" KiKA ", "kika"), ("KI.KA", "kika")
    ])
    func knowsTheNamesOfTheSources(name: String, channel: String) {
        #expect(ChannelTable.shared.find(name: name)?.channel == channel)
    }

    @Test func everyNameAndKeyOfTheTableIsUnique() {
        let channels = ChannelTable.shared.mediatheken.flatMap(\.channels)
        let names = channels.flatMap(\.names)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { $0 == $0.lowercased() })
        #expect(Set(channels.map(\.key)).count == channels.count)
    }

    @Test func everyLiveChannelAndEveryBroadcasterIsInTheTable() throws {
        let url = try #require(Bundle.main.url(forResource: "channels", withExtension: "json"))
        for channel in try JSONDecoder().decode([Channel].self, from: Data(contentsOf: url)) {
            #expect(ChannelTable.shared.find(liveId: channel.id) != nil, "\(channel.id)")
        }
        let keys = ChannelTable.shared.mediatheken.map(\.key)
        for broadcaster in [Broadcaster.ard, .zdf, .arte, .srf, .orf, .phoenix, .dw] {
            #expect(keys.contains(broadcaster.rawValue))
        }
    }

    @Test func switchedOffChannelIsGoneInEverySource() {
        let filter = ChannelFilter(channelsOff: ["dreisat"])

        #expect(!filter.shows(item("3Sat", .zdf)))
        #expect(!filter.shows(item("3Sat", .ard)))
        #expect(!filter.shows(liveId: "dreisat"))
        #expect(!filter.shows(channelNamed: "3Sat"))
        #expect(filter.shows(item("ZDF", .zdf)))
        #expect(filter.asks(.zdf))
    }

    @Test func switchedOffMediathekTakesItsChannelsWithIt() {
        let filter = ChannelFilter(mediathekenOff: ["zdf"])

        #expect(!filter.asks(.zdf))
        #expect(!filter.shows(item("ZDFneo", .ard)))
        #expect(!filter.shows(item("Neuer Sender", .zdf)))
        #expect(!filter.shows(liveId: "kika"))
        #expect(filter.shows(item("ARD", .ard)))
    }

    @Test func unknownAndMissingNamesStayVisible() {
        let filter = ChannelFilter(mediathekenOff: ["zdf"], channelsOff: ["wdr"])

        #expect(filter.shows(item("Sportschau")))
        #expect(filter.shows(item(nil)))
    }

    @Test func rowsLoseItemsAndPagesOfSwitchedOffSources() {
        let row = CatalogRow(
            id: "crime", title: "Krimi", items: [item("ARD"), item("ZDF", .zdf), item("WDR")],
            nextPages: [CatalogRowPage(source: .ard, address: "a"), CatalogRowPage(source: .zdf, address: "z")]
        )

        let visible = ChannelFilter(mediathekenOff: ["zdf"], channelsOff: ["wdr"]).visible([row])

        #expect(visible.first?.items.map(\.channel) == ["ARD"])
        #expect(visible.first?.nextPages.map(\.source) == [.ard])
    }

    @Test func theLastMediathekStaysOn() {
        let filter = ChannelFilter(mediathekenOff: ["zdf", "arte"])

        #expect(!filter.canSwitchOff("ard", available: [.ard, .zdf, .arte]))
        #expect(filter.canSwitchOff("bundestag", available: [.ard, .zdf, .arte]))
        #expect(ChannelFilter(mediathekenOff: ["zdf"]).canSwitchOff("ard", available: [.ard, .zdf, .arte]))
    }
}
