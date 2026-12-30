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

    /// Falling asleep to it isn't study time, from the moment that is chosen. With a minute to answer nothing else happens in
    /// between: only the choice itself can stop the time, and what stops is saved.
    func testChoosingSleepStopsTheTime() throws {
        try seed(Array(Self.greetings.prefix(8)))
        launch(gap: 60)
        tap("Listen")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Everything I'm learning")).firstMatch.tap()
        tap("Today")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Everything I'm learning")).firstMatch.tap()
        XCTAssert(app.buttons["Sleep"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: .now.addingTimeInterval(4))
        tap("Sleep")
        wait("Sleep mode stops the time") { (listened ?? 0) > 3 }
        let before = listened!
        RunLoop.current.run(until: .now.addingTimeInterval(3))
        XCTAssertEqual(listened, before, "nothing is added while it is on")

        tap("Chores")
        RunLoop.current.run(until: .now.addingTimeInterval(3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sleep timer'")).firstMatch.tap()
        tap("15 minutes")
        wait("and so does the sleep timer") { listened! > before + 2 }
    }
}
