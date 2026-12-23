import XCTest

/// End-to-end UI coverage driving real taps, swatch/tool selection, canvas drags,
/// completion, overlays, the grown-up gate, the Creator, and persistence. Each test
/// launches a fresh, deterministic app via the DL_RESET hook.
final class UIFlowTests: XCTestCase {

    override func setUp() { super.setUp(); continueAfterFailure = false }

    // MARK: helpers

    private func launch(_ env: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["DL_RESET"] = "1"
        for (k, v) in env { app.launchEnvironment[k] = v }
        app.launch()
        return app
    }

    private func canvas(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["Coloring canvas"]
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    private func waitTap(_ el: XCUIElement, _ t: TimeInterval = 12, _ msg: String = "") {
        XCTAssertTrue(el.waitForExistence(timeout: t), "missing: \(msg.isEmpty ? el.description : msg)")
        el.tap()
    }

    // MARK: tests

    func testHomeRendersAndThemeFilter() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Kitty"].waitForExistence(timeout: 10), "Kitty should be visible under All")
        attach(app, "home-all")
        // Cars filter: Little Car appears, Kitty disappears
        waitTap(app.buttons["Cars"], 10, "Cars chip")
        XCTAssertTrue(app.buttons["Little Car"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Kitty"].exists, "Kitty should be filtered out under Cars")
        attach(app, "home-cars")
        // Back to Animals
        waitTap(app.buttons["Animals"], 8, "Animals chip")
        XCTAssertTrue(app.buttons["Kitty"].waitForExistence(timeout: 8))
    }

    func testOpenPageToolsAndSwatches() {
        let app = launch(["DL_OPEN": "cat"])
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15), "canvas should appear")
        for tool in ["Crayon", "Pencil", "Marker", "Paint", "Rainbow", "Glitter", "Fill", "Eraser"] {
            XCTAssertTrue(app.buttons[tool].waitForExistence(timeout: 6), "tool \(tool) missing")
            app.buttons[tool].tap()
        }
        for color in ["Red", "Blue", "Green", "White"] {
            XCTAssertTrue(app.buttons[color].exists, "swatch \(color) missing")
            app.buttons[color].tap()
        }
        for size in ["Small brush", "Medium brush", "Large brush"] {
            XCTAssertTrue(app.buttons[size].exists, "size \(size) missing")
            app.buttons[size].tap()
        }
        attach(app, "color-tools")
    }

    func testDrawStrokeDoesNotCrash() {
        let app = launch(["DL_OPEN": "cat"])
        let c = canvas(app)
        XCTAssertTrue(c.waitForExistence(timeout: 15))
        app.buttons["Crayon"].tap()
        let a = c.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        let b = c.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        a.press(forDuration: 0.15, thenDragTo: b)
        attach(app, "color-stroke")
        XCTAssertTrue(c.exists, "canvas should still be alive after a stroke")
    }

    func testFillThenDoneCelebrates() {
        let app = launch(["DL_OPEN": "cat"])
        let c = canvas(app)
        XCTAssertTrue(c.waitForExistence(timeout: 15))
        app.buttons["Fill"].tap()
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()   // fill the head region
        waitTap(app.buttons["Done!"], 8, "Done button")
        XCTAssertTrue(app.staticTexts["You did it!"].waitForExistence(timeout: 8), "celebration should fire after coloring")
        attach(app, "celebration")
        XCTAssertTrue(app.buttons["Keep coloring"].exists)
        XCTAssertTrue(app.buttons["More pages"].exists)
        app.buttons["Keep coloring"].tap()
        XCTAssertFalse(app.staticTexts["You did it!"].waitForExistence(timeout: 3), "celebration should dismiss")
    }

    func testDoneOnBlankPageNudgesNoReward() {
        let app = launch(["DL_OPEN": "cat"])
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        waitTap(app.buttons["Done!"], 8, "Done button")
        XCTAssertTrue(app.staticTexts["Color a little first! 🎨"].waitForExistence(timeout: 5),
                      "blank Done should nudge")
        XCTAssertFalse(app.staticTexts["You did it!"].exists, "blank page must NOT celebrate")
        attach(app, "blank-nudge")
    }

    func testClearShowsConfirmAndKeepPreserves() {
        let app = launch(["DL_OPEN": "cat"])
        let c = canvas(app)
        XCTAssertTrue(c.waitForExistence(timeout: 15))
        app.buttons["Fill"].tap()
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitTap(app.buttons["Start over"], 8, "Start over button")
        XCTAssertTrue(app.staticTexts["Start over?"].waitForExistence(timeout: 6), "confirm should appear")
        XCTAssertTrue(app.buttons["Clear it"].exists)
        attach(app, "clear-confirm")
        app.buttons["Keep my picture"].tap()
        XCTAssertFalse(app.staticTexts["Start over?"].waitForExistence(timeout: 3), "confirm should dismiss")
    }

    func testGrownUpGateBlocksBigMode() {
        // Mode switching lives on Home, away from the canvas, so drive the gate from there.
        let app = launch()
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 15))
        waitTap(app.buttons["Big kid mode"], 8, "Big mode segment")
        XCTAssertTrue(app.staticTexts["🔒 Grown-ups only"].waitForExistence(timeout: 6), "gate should appear")
        attach(app, "grown-up-gate")
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["🔒 Grown-ups only"].waitForExistence(timeout: 3), "gate should dismiss")
        // Still in Little after cancel: the Little segment remains selected.
        XCTAssertTrue(app.buttons["Little kid mode"].isSelected, "should remain in Little after cancel")
    }

    func testStickerBookOpensAndCloses() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 15))
        // sticker button label includes the count; match by prefix
        let sticker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My sticker book'")).firstMatch
        waitTap(sticker, 8, "sticker book button")
        XCTAssertTrue(app.staticTexts["My Sticker Book"].waitForExistence(timeout: 6))
        attach(app, "sticker-book")
        waitTap(app.buttons["Close"], 6, "close")
        XCTAssertFalse(app.staticTexts["My Sticker Book"].waitForExistence(timeout: 3))
    }

    func testMyArtGalleryOpensAndCloses() {
        let app = launch(["DL_ART": "1"])
        XCTAssertTrue(app.staticTexts["My Art"].waitForExistence(timeout: 15), "gallery should open")
        attach(app, "my-art")
        waitTap(app.buttons["Close"], 6, "close")
        XCTAssertFalse(app.staticTexts["My Art"].waitForExistence(timeout: 3))
    }

    func testCreatorSaveDisabledUntilDrawn() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 15))
        waitTap(app.buttons["Make your own page"], 8, "Make your own card")
        XCTAssertTrue(app.staticTexts["Make a page"].waitForExistence(timeout: 8))
        let save = app.buttons["Save & color"]
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        XCTAssertFalse(save.isEnabled, "Save should be disabled before drawing")
        let canvasC = app.descendants(matching: .any)["Drawing canvas"]
        XCTAssertTrue(canvasC.waitForExistence(timeout: 6))
        let a = canvasC.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
        let b = canvasC.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.55))
        a.press(forDuration: 0.15, thenDragTo: b)
        attach(app, "creator-drawn")
        XCTAssertTrue(save.isEnabled, "Save should enable after drawing")
        app.buttons["Clear"].tap()
        XCTAssertFalse(save.isEnabled, "Save should be disabled after clearing")
        app.buttons["Undo"].tap()
        XCTAssertTrue(save.isEnabled, "Undoing a clear should bring the drawing back and enable Save")
    }

    func testInProgressColoringPersistsAcrossRelaunch() {
        // The headline data-loss fix: color a built-in page, quit, relaunch -> art is still there.
        let app = launch(["DL_OPEN": "cat"])
        let c = canvas(app)
        XCTAssertTrue(c.waitForExistence(timeout: 15))
        app.buttons["Fill"].tap()
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()   // fill a region
        // let the progress report settle, then capture it
        Thread.sleep(forTimeInterval: 0.8)
        let before = (c.value as? String) ?? ""
        XCTAssertFalse(before.isEmpty, "canvas should report a progress value")
        XCTAssertFalse(before.hasPrefix("0 "), "progress should be non-zero after a fill, got: \(before)")
        attach(app, "persist-before")
        app.terminate()

        let app2 = XCUIApplication()              // no DL_RESET: persisted progress should survive
        app2.launchEnvironment["DL_OPEN"] = "cat"
        app2.launch()
        let c2 = canvas(app2)
        XCTAssertTrue(c2.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.8)
        let after = (c2.value as? String) ?? ""
        attach(app2, "persist-after")
        XCTAssertEqual(after, before, "in-progress coloring should survive relaunch (before=\(before) after=\(after))")
    }

    func testImportedPageCanBeFinished() {
        // Imported/raster pages have no region progress; Done must still complete them
        // once any color has been added (was a dead-end: "color a little first" forever).
        let app = launch(["DL_BGTEST": "cat"])      // opens a raster "imported" page
        let c = canvas(app)
        XCTAssertTrue(c.waitForExistence(timeout: 15))
        app.buttons["Fill"].tap()
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()   // flood-fill a region
        Thread.sleep(forTimeInterval: 0.5)
        waitTap(app.buttons["Done!"], 8, "Done")
        XCTAssertTrue(app.staticTexts["You did it!"].waitForExistence(timeout: 8),
                      "an imported page with color must be completable")
        XCTAssertFalse(app.staticTexts["Color a little first! 🎨"].exists, "should NOT nudge after coloring")
        attach(app, "imported-finished")
    }

    func testStickerPersistsAcrossRelaunch() {
        // Earn a sticker, then relaunch WITHOUT reset and confirm the count persisted.
        let app = launch(["DL_CELEBRATE": "cat"])
        XCTAssertTrue(app.staticTexts["You did it!"].waitForExistence(timeout: 15), "auto-celebration")
        app.buttons["More pages"].tap()   // back to Home
        XCTAssertTrue(app.staticTexts["Doodleland"].waitForExistence(timeout: 8))
        app.terminate()

        let app2 = XCUIApplication()        // no DL_RESET -> persisted state should remain
        app2.launch()
        let sticker = app2.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My sticker book'")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 15))
        XCTAssertTrue(sticker.label.contains("1"), "exactly one sticker should persist, got: \(sticker.label)")
        attach(app2, "persisted-sticker")
    }
}
