import XCTest

final class ListenTests: AppTest {
    /// A row plays in the bar above the tabs, the bar opens the player, and "Stop and close" ends it.
    func testPlayingAndStopping() throws {
        try seed(Array(Self.greetings.prefix(8)))
        launch()
        tap("Listen")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Breakfast'")).firstMatch.tap()
        tap("Pause")
        XCTAssert(app.buttons["Play"].waitForExistence(timeout: 5))
        tap("Today")
        XCTAssert(app.buttons["Play"].waitForExistence(timeout: 5), "the bar is there on every tab")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Breakfast'")).firstMatch.tap()
        for minutes in [15, 30, 60] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sleep timer'")).firstMatch.tap()
            tap("\(minutes) minutes")
            see("Sleep timer, \(minutes) min")
        }
        photo("player")
        tap("More")
        tap("Stop and close")
        wait("the bar is gone") { !app.buttons["Play"].exists && !app.buttons["Pause"].exists }
    }
}
