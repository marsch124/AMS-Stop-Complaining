import XCTest

/// Screen tests: find things by their identifier. `-uiTesting` = empty data in a temporary folder, never iCloud.
final class StopUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-look", "light"] + args
        app.launch()
        return app
    }

    /// The core path: start, complain (band switches), pick a kind, save; catch one; the evening check.
    func testStartComplainCatchEvening() {
        let app = launch()
        XCTAssertTrue(app.buttons["start-button"].waitForExistence(timeout: 10))
        app.buttons["start-button"].tap()
        XCTAssertTrue(app.buttons["complained-button"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "wrist", "Band on left wrist")).firstMatch.exists)
        app.buttons["complained-button"].tap()
        XCTAssertTrue(app.buttons["kind-gossip"].waitForExistence(timeout: 5))
        app.buttons["kind-gossip"].tap()
        app.buttons["turn-save"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "wrist", "Band on right wrist")).firstMatch.waitForExistence(timeout: 5))
        app.buttons["caught-button"].tap()
        XCTAssertTrue(app.staticTexts["Caught it — 1 today"].waitForExistence(timeout: 3))
        app.buttons["evening-card"].tap()
        let field = app.textFields["evening-field"].exists ? app.textFields["evening-field"] : app.textViews["evening-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("Asked for help")
        app.buttons["evening-save"].tap()
        XCTAssertTrue(app.staticTexts["Asked for help"].waitForExistence(timeout: 5))
    }

    /// What counts: the check gives a verdict; an own rule is added and shows.
    func testWhatCountsCheckAndOwnRule() {
        let app = launch()
        XCTAssertTrue(app.buttons["start-button"].waitForExistence(timeout: 10))
        app.buttons["start-button"].tap()
        XCTAssertTrue(app.tabBars.buttons["What counts"].waitForExistence(timeout: 5))
        app.tabBars.buttons["What counts"].tap()
        XCTAssertTrue(app.buttons["counts-yes"].waitForExistence(timeout: 5))
        app.buttons["counts-yes"].tap(); app.buttons["counts-no"].tap()
        XCTAssertTrue(app.staticTexts["It does not count."].waitForExistence(timeout: 3))
        app.buttons["own-rule-add"].tap()
        let field = app.textFields["own-rule-text"].exists ? app.textFields["own-rule-text"] : app.textViews["own-rule-text"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("Moaning about the weather")
        app.buttons["own-rule-save"].tap()
        XCTAssertTrue(app.staticTexts["Moaning about the weather"].waitForExistence(timeout: 5))
    }

    /// Cancel right after "I complained" takes it back: the band stays where it was.
    func testCancelTakesTheComplaintBack() {
        let app = launch()
        XCTAssertTrue(app.buttons["start-button"].waitForExistence(timeout: 10))
        app.buttons["start-button"].tap()
        app.buttons["complained-button"].tap()
        XCTAssertTrue(app.buttons["turn-cancel"].waitForExistence(timeout: 5))
        app.buttons["turn-cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "wrist", "Band on left wrist")).firstMatch.waitForExistence(timeout: 5))
    }

    /// What is saved is still there after the app is closed and opened again: written to the file and read back,
    /// both in the background (since 0.2 nothing of this runs on the screen's thread). History marks today.
    func testSavedDaysAreThereAfterARestart() {
        let home = UUID().uuidString
        var app = launch(["-testHome", home])
        XCTAssertTrue(app.buttons["start-button"].waitForExistence(timeout: 10))
        app.buttons["start-button"].tap()
        XCTAssertTrue(app.buttons["complained-button"].waitForExistence(timeout: 5))
        app.buttons["complained-button"].tap()
        XCTAssertTrue(app.buttons["turn-save"].waitForExistence(timeout: 5))
        app.buttons["turn-save"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "wrist", "Band on right wrist")).firstMatch.waitForExistence(timeout: 5))
        app.buttons["caught-button"].tap()
        sleep(2)            // the save waits 0.4 s, then writes in the background
        app.terminate()
        app = launch(["-testHome", home])
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "wrist", "Band on right wrist")).firstMatch.waitForExistence(timeout: 10), "the complaint was read back from the file")
        app.tabBars.buttons["History"].tap()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        // The day of the count: from 19:00 on it is the next date (0.3). On the last evening of a month that
        // date is in the month History opens on (it opens on the running day's month).
        let hour = Calendar.current.component(.hour, from: Date())
        let running = hour >= 19 ? Calendar.current.date(byAdding: .day, value: 1, to: Date())! : Date()
        let today = app.descendants(matching: .any)["day-" + f.string(from: running)]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        XCTAssertTrue(today.label.contains("today, started again"), today.label)
        XCTAssertTrue(today.label.contains("caught it"), today.label)
        XCTAssertTrue(app.staticTexts["Started again"].exists, "the row of signs")
        if let dir = ProcessInfo.processInfo.environment["SHOTS"] {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("today-started-again.png"))
        }
    }

    /// Pictures for the guide: `TEST_RUNNER_SHOTS=<folder>` writes <screen>-<day|night>.png.
    func testPictures() throws {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { throw XCTSkip("no SHOTS folder") }
        for look in ["light", "dark"] {
            let tag = look == "light" ? "day" : "night"
            for (name, args) in [("today", [String]()), ("turn", ["-sheet", "turn"]), ("evening", ["-sheet", "evening"]),
                                 ("history", ["-tab", "history"]), ("year", ["-tab", "history", "-history", "year"]),
                                 ("photos", ["-tab", "history", "-history", "photos"]), ("settings", ["-tab", "settings"]),
                                 ("first", ["-empty"])] {
                let app = XCUIApplication()
                app.launchArguments = ["-demo", "-look", look] + args
                app.launch()
                sleep(3)
                let shot = XCUIScreen.main.screenshot()
                try shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(tag).png"))
                app.terminate()
            }
        }
    }
}
