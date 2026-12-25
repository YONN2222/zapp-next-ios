import Testing
@testable import Zapp

struct VariantTitlesTests {
    @Test(arguments: [
        "Tatort (mit Audiodeskription)", "Folge 1 (Mit Gebärdensprache)",
        "Sherlock (Originalversion mit Untertiteln)", "Sherlock (OV)", "Sherlock (OmU)"
    ])
    func variantsAreRecognised(title: String) {
        #expect(isVariantTitle(title))
    }

    @Test(arguments: ["Gebärdensprache lernen", "Das Boot (2018)", "Rom (Ovid und die Liebe)"])
    func otherTitlesAreKept(title: String) {
        #expect(!isVariantTitle(title))
    }
}
