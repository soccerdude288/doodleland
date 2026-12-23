import XCTest

/// Smoke UI test: proves the XCUITest target is wired up and the app launches to Home.
final class SmokeUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testLaunchShowsHome() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 15),
                      "Home screen title 'Doodleland' should appear on launch")
    }
}
