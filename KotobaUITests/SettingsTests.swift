import XCTest

final class SettingsTests: AppTest {
    /// Reset asks first, and keeps a copy.
    func testResetAsksFirstAndKeepsACopy() throws {
        try seed(Array(Self.greetings.prefix(8)))
        launch()
        tap("Settings")
        let reset = app.buttons["Reset all progress"]
        for _ in 0..<6 where !reset.isHittable { app.swipeUp() }
        reset.tap()
        XCTAssert(app.buttons["Reset everything"].waitForExistence(timeout: 5))
        XCTAssertEqual(startedCount, 8, "nothing happens before the answer")
        let gap = reset.frame.minY - app.buttons["Reset everything"].frame.maxY
        XCTAssert((0..<60).contains(gap), "the question isn't right above its button, but \(gap) points away")
        photo("settings-reset")
        app.staticTexts["About"].tap()
        wait("the question is gone") { !app.buttons["Reset everything"].exists }
        XCTAssertEqual(startedCount, 8, "and nothing happens without a yes")

        reset.tap()
        tap("Reset everything")
        wait("everything is reset") { startedCount == 0 }
        XCTAssert(backups.contains { $0.hasPrefix("before reset") }, "no copy in \(backups)")

        // The share sheet names the size of the file: as small as what is saved now, not the eight words from before.
        tap("Save a backup…")
        see("JSON · \(savedBytes) bytes")
        photo("settings-backup-after-reset")
        app.descendants(matching: .any)["dismiss popup"].firstMatch.tap()
        wait("the share sheet is gone") { reset.isHittable }
        tap("Back")
        see("words")
        XCTAssert(app.buttons["Start"].waitForExistence(timeout: 10), "a new day can begin")
    }
}
