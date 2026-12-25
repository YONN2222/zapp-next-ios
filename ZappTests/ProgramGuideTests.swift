import Foundation
import Testing
@testable import Zapp

@MainActor
struct ProgramGuideTests {
    private func date(_ text: String) -> Date { Date(iso: "2026-12-\(text):00+01:00") ?? .distantPast }

    private func slot(_ title: String, _ start: String, _ end: String, window: String = "ndr") -> String {
        """
        {"coreTitle": "\(title)", "broadcastedOn": "2026-12-\(start):00+01:00", "broadcastEnd": "2026-12-\(end):00+01:00",
         "channel": {"id": "\(window)"}, "images": {"aspect16x9": {"src": "https://a.test/{width}"}}}
        """
    }

    /// Answers with these slots of the NDR for every day, and with one show for every other channel.
    private func guide(_ slots: [String], requests: Requests = Requests(), pictures: Requests = Requests(), asksZdf: Bool = true) -> ProgramGuide {
        let program = Data(#"{"channels": [{"id": "ndr", "timeSlots": [[\#(slots.joined(separator: ","))]]}]}"#.utf8)
        let show = Data(#"{"shows": [{"title": "Vom Server", "startTime": "2026-12-24T19:00:00.000Z", "endTime": "2026-12-24T20:00:00.000Z"}]}"#.utf8)
        let client = HTTPClient { request in
            let address = request.url?.absoluteString ?? ""
            await requests.add(address)
            return address.contains("programm-api") ? program : show
        }
        let store = ProgramStore(client: client, directory: .temporaryDirectory.appending(path: UUID().uuidString))
        return ProgramGuide(store: store, server: ZappAPI(client: client), loadZdfPicture: {
            await pictures.add("zdf")
            return URL(string: "https://a.test/zdf")
        }, asksZdf: { asksZdf })
    }

    private actor Requests {
        private(set) var addresses: [String] = []
        func add(_ address: String) { addresses.append(address) }
    }

    @Test func zdfIsNotAskedForAPictureWhenItIsSwitchedOff() async {
        let pictures = Requests()
        let guide = guide([], pictures: pictures, asksZdf: false)
        await guide.refresh(["zdf"], now: date("24T20:10"))
        #expect(guide.current("zdf", at: date("24T20:10"))?.title == "Vom Server")
        #expect(await pictures.addresses.isEmpty)
    }

    @Test func broadcastDayStartsInTheMorning() {
        #expect(ProgramStore.days(around: date("24T20:00")) == ["2026-12-24"])
        #expect(ProgramStore.days(around: date("24T03:00")) == ["2026-12-23", "2026-12-24"])
        #expect(ProgramStore.days(around: date("24T05:45")) == ["2026-12-23", "2026-12-24"])
        #expect(ProgramStore.days(around: date("24T23:00")) == ["2026-12-24", "2026-12-25"])
    }

    @Test func nightBelongsToTheDayBefore() {
        func days(_ text: String) -> [String] {
            ProgramDays.next(from: date(text)).map { ProgramStore.name(of: $0) }
        }
        #expect(days("24T05:29").first == "2026-12-23")
        #expect(days("24T05:30").first == "2026-12-24")
        #expect(days("24T23:30").prefix(2) == ["2026-12-24", "2026-12-25"])
        #expect(days("24T12:00").count == 7)
    }

    @Test func overlappingShowsAndWhatComesNext() async {
        let guide = guide([slot("Alt", "24T20:00", "24T20:20"), slot("Neu", "24T20:15", "24T21:00"), slot("Danach", "24T21:00", "24T22:00")])
        let now = date("24T20:16")

        await guide.refresh(["ndr_hh"], now: now)

        #expect(guide.current("ndr_hh", at: now)?.title == "Neu")
        #expect(guide.current("ndr_hh", at: now)?.pictureUrl?.absoluteString == "https://a.test/900")
        #expect(guide.next("ndr_hh", after: now).map(\.title) == ["Danach"])
    }

    @Test func regionalWindowReplacesTheSharedShow() async {
        let guide = guide([
            slot("Alle", "24T19:00", "24T19:30"), slot("Hamburg Journal", "24T19:30", "24T20:00", window: "ndrhh"),
            slot("Nordmagazin", "24T19:30", "24T20:00", window: "ndrmvp"), slot("Ersatz", "24T19:30", "24T20:00")
        ])
        await guide.refresh(["ndr_hh", "ndr_mv", "ndr_sh"], now: date("24T19:40"))

        #expect(guide.current("ndr_hh", at: date("24T19:40"))?.title == "Hamburg Journal")
        #expect(guide.current("ndr_mv", at: date("24T19:40"))?.title == "Nordmagazin")
        #expect(guide.current("ndr_sh", at: date("24T19:40"))?.title == "Ersatz")
        #expect(guide.current("ndr_sh", at: date("24T19:10"))?.title == "Alle")
    }

    /// The server names the same show again and again, also when it is over.
    @Test func zdfIsAskedForItsPictureOncePerShow() async {
        let pictures = Requests()
        let guide = guide([], pictures: pictures)

        for time in ["24T20:30", "24T20:31", "24T21:10", "24T21:11", "24T21:12"] { await guide.refresh(["zdf"], now: date(time)) }

        #expect(await pictures.addresses.count == 1)
    }

    @Test func aFailedOrEmptyAnswerKeepsTheStoredDay() async throws {
        let good = Data(#"{"channels": [{"id": "ndr", "timeSlots": [[\#(slot("Abends", "24T20:00", "24T22:00"))]]}]}"#.utf8)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let day = "2026-12-24"
        func title(_ client: HTTPClient, after hours: Double) async -> String? {
            // A new store, like after a restart
            await ProgramStore(client: client, directory: folder).day(day, now: date("24T12:00").addingTimeInterval(hours * 3600))?.channels["ndr"]?.first?.title
        }

        #expect(await title(HTTPClient { _ in good }, after: 0) == "Abends")
        #expect(await title(HTTPClient { _ in throw HTTPClient.StatusError(statusCode: 429) }, after: 2) == "Abends")
        #expect(await title(HTTPClient { _ in Data(#"{"channels": []}"#.utf8) }, after: 4) == "Abends")
        #expect(await title(HTTPClient { _ in throw URLError(.timedOut) }, after: 6) == "Abends")
    }

    @Test func gapsStayEmptyAndUnknownChannelsAskTheServer() async {
        let requests = Requests()
        let guide = guide([slot("Vorher", "24T19:00", "24T20:00"), slot("Nachher", "24T21:00", "24T22:00")], requests: requests)
        let now = date("24T20:30")

        await guide.refresh(["ndr_hh", "zdf"], now: now)

        #expect(guide.current("ndr_hh", at: now) == nil)
        #expect(guide.current("zdf", at: now)?.title == "Vom Server")
        #expect(guide.current("zdf", at: now)?.pictureUrl?.lastPathComponent == "zdf")
        await guide.refresh(["ndr_hh", "zdf"], now: now)
        #expect(await requests.addresses.count == 2)
    }
}

struct LiveChannelsTests {
    private let ids = ["das_erste", "ndr_hh", "ndr_sh", "kika", "wdr"]

    @Test func broadcastersWithRegionsAppearOnce() {
        func all(_ chosen: Set<String>) -> [String] { LiveChannels.filtered(ids, by: .all, favorites: [], chosen: chosen) }
        #expect(all([]) == ["das_erste", "ndr_hh", "kika", "wdr"])
        #expect(all(["ndr_sh"]) == ["das_erste", "ndr_sh", "kika", "wdr"])
        // A chosen region that is hidden must not hide the broadcaster
        #expect(all(["ndr_mv"]) == ["das_erste", "ndr_hh", "kika", "wdr"])
    }

    @Test func otherFilters() {
        #expect(LiveChannels.filtered(ids, by: .regional, favorites: [], chosen: []) == ["ndr_hh", "ndr_sh", "wdr"])
        #expect(LiveChannels.filtered(ids, by: .favorites, favorites: ["wdr"], chosen: []) == ["wdr"])
        #expect(LiveChannels.filtered(ids, by: .kids, favorites: [], chosen: []) == ["kika"])
    }
}

@MainActor
struct ChannelRepositoryTests {
    @Test func namesCanBeTakenBackAndChannelsHidden() {
        let settings = AppSettings(profile: UserDefaults(suiteName: UUID().uuidString)!)
        let channels = ChannelRepository(settings: settings)
        channels.rename("zdf", to: "Mainz")
        #expect(channels.channel("zdf")?.name == "Mainz")
        channels.rename("zdf", to: "  ")
        #expect(channels.channel("zdf")?.name == "ZDF")
        settings.liveChannels.setHidden(true, "arte", of: channels.ids)
        #expect(!channels.channels.contains { $0.id == "arte" })
        #expect(channels.all.contains { $0.id == "arte" })
    }
}
