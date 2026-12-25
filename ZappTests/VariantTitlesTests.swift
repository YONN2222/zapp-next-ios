import Testing
@testable import Zapp

struct VariantTitlesTests {
    @Test(arguments: [
        ("Tatort (mit Audiodeskription)", true), ("Folge 1 (Mit Gebärdensprache)", true),
        ("Sherlock (Originalversion mit Untertiteln)", true), ("Sherlock (OV)", true), ("Sherlock (OmU)", true),
        ("Titel (Klare Sprache)", true), ("Titel (Hörfassung)", true),
        ("Gebärdensprache lernen", false), ("Das Boot (2018)", false), ("Rom (Ovid und die Liebe)", false)
    ])
    func variantsAreRecognised(title: String, isVariant: Bool) {
        #expect(isVariantTitle(title) == isVariant)
    }
}
