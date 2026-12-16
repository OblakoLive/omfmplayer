import XCTest

final class omFMPlayerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    private func launch(reset: Bool = true, largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        if reset { app.launchArguments.append("--uitesting-reset") }
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        XCTAssertTrue(app.buttons["all-stations-button"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func chooseTheme(_ theme: String, app: XCUIApplication) {
        app.buttons["settings-button"].tap()
        let option = app.buttons["appearance-\(theme)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        app.buttons["settings-done"].tap()
        XCTAssertTrue(app.buttons["all-stations-button"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor
    func testThemeAndStationSelectionPersistAcrossLaunches() {
        let app = launch()
        chooseTheme("dark", app: app)
        app.buttons["next-station"].tap()
        XCTAssertEqual(app.staticTexts["player-title"].label, "Rock")
        capture("Graphite-player", app: app)

        app.buttons["all-stations-button"].tap()
        let rock = app.buttons["station-rock"]
        XCTAssertTrue(rock.waitForExistence(timeout: 5))
        XCTAssertEqual(rock.value as? String, "Выбрана")
        capture("Graphite-stations", app: app)
        app.buttons["station-ashes"].tap()
        app.buttons["mini-player-open"].tap()
        XCTAssertEqual(app.staticTexts["player-title"].label, "Ashes")
        app.buttons["previous-station"].tap()
        XCTAssertEqual(app.staticTexts["player-title"].label, "Rock")

        chooseTheme("light", app: app)
        capture("Light-player", app: app)
        app.buttons["all-stations-button"].tap()
        capture("Light-stations", app: app)
        app.buttons["close-stations-button"].tap()
        app.terminate()

        let relaunched = launch(reset: false)
        XCTAssertEqual(relaunched.staticTexts["player-title"].label, "Rock")
        relaunched.buttons["settings-button"].tap()
        XCTAssertTrue(relaunched.buttons["appearance-light"].waitForExistence(timeout: 5))
        XCTAssertEqual(relaunched.buttons["appearance-light"].value as? String, "Выбрана")
        capture("Appearance-settings", app: relaunched)
    }

    @MainActor
    func testAccessibilityTextKeepsNavigationAndControlsReachable() {
        let app = launch(largeText: true)
        chooseTheme("dark", app: app)
        app.swipeUp()
        let next = app.buttons["next-station"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        if !next.isHittable { app.swipeUp() }
        XCTAssertTrue(next.isHittable)
        next.tap()
        app.buttons["all-stations-button"].tap()
        let miniPlayer = app.buttons["mini-player-open"]
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 10))
        let ashes = app.buttons["station-ashes"]
        let catalog = app.scrollViews.firstMatch
        // Lazy rows can report hittable while their center is behind the pinned mini-player.
        // Scroll within the catalog until the whole row is inside its visible viewport.
        for _ in 0..<8 {
            let viewport = catalog.frame
            let row = ashes.frame
            if ashes.exists && row.minY >= viewport.minY && row.maxY <= viewport.maxY { break }
            catalog.swipeUp(velocity: .slow)
        }
        XCTAssertGreaterThanOrEqual(ashes.frame.minY, catalog.frame.minY)
        XCTAssertLessThanOrEqual(ashes.frame.maxY, catalog.frame.maxY)
        XCTAssertTrue(ashes.isHittable)
        ashes.tap()
        XCTAssertEqual(ashes.value as? String, "Выбрана")
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 5))
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true"),
            object: miniPlayer
        )
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 5), .completed)
        capture("Graphite-accessibility-stations", app: app)
        miniPlayer.tap()
        XCTAssertTrue(app.buttons["all-stations-button"].isHittable)
    }
}
