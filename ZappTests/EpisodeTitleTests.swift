import Testing
@testable import Zapp

/// The same examples as on Android.
struct EpisodeTitleTests {
    @Test(arguments: [
        ("Die Sendung mit der Maus vom 06.12.2026", "Die Sendung mit der Maus", "Vom 06.12.2026"),
        ("Die Sendung mit der Maus Spezial: Alex und der Mondstaub", "Die Sendung mit der Maus ", "Spezial: Alex und der Mondstaub"),
        ("TATORT: Borowski und der Wal", "Tatort", "Borowski und der Wal"),
        ("Servus Kasperl -  Kasperl & Co.: Die Mausefalle", "Servus Kasperl", "Kasperl & Co.: Die Mausefalle")
    ])
    func theSeriesIsLeftOutAtTheStart(title: String, series: String, shown: String) {
        #expect(title.withoutSeries(series) == shown)
    }

    @Test(arguments: [
        ("North and South (1/4)", "North and South"), ("Tatort", "Tatort"), ("Bloodline", "Blood"),
        ("MausSpezial: Marokko-Maus", "Die Sendung mit der Maus"), ("Tatort: Borowski", nil)
    ])
    func theTitleStaysIfNothingUsefulWouldBeLeft(title: String, series: String?) {
        #expect(title.withoutSeries(series) == title)
    }

    @Test func theNumberStandsBeforeTheShortTitle() {
        var item = CatalogItem(id: "1", source: .ard, kind: .video, title: "Tatort: Borowski und der Wal")
        item.subtitle = "Tatort"
        #expect(Episode(item: item, number: 3).numberedTitle == "3. Borowski und der Wal")
    }
}
