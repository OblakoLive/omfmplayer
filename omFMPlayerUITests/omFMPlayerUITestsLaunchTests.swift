import XCTest

final class omFMPlayerUITestsLaunchTests: XCTestCase {
    @MainActor
    func testLaunchWithSystemAppearance() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-reset"]
        app.launch()
        XCTAssertTrue(app.buttons["all-stations-button"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["play-pause-button"].exists)
        XCTAssertEqual(app.staticTexts["player-title"].label, "omFM Main")
        app.buttons["settings-button"].tap()
        XCTAssertTrue(app.buttons["appearance-system"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["appearance-system"].value as? String, "Выбрана")
    }
}
