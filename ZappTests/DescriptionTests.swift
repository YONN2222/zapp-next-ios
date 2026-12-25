import Testing
@testable import Zapp

struct DescriptionTests {
    /// The page of the Maus ended in a line with only "...".
    @Test func cutTextsHaveNoEmptyLines() {
        #expect("Mit der Maus\r\n \n\nund Freunden\n".withoutEmptyLines == "Mit der Maus\nund Freunden")
    }
}
