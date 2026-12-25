import XCTest

final class StartTests: XCTestCase {
    @MainActor
    func testAppStarts() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasCompletedOnboarding", "YES"]
        app.launch()

        XCTAssertTrue(app.buttons["Live"].waitForExistence(timeout: 60))

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "start"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
