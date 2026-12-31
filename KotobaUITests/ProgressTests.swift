import XCTest

final class ProgressTests: AppTest {
    /// What was done in the session is on the Progress page right after it, and the way from there to a goal date and back.
    func testThePageFollowsTheDay() throws {
        let due = Array(Self.greetings.prefix(8)), missed = due[3]
        try seed(due)
        launch()
        tap("Progress")
        seeTitle("Progress")
        see("8, of 814")
        see("Known, 0")
        see("Study time, 0 min")
        tap("Back")

        tap("Start")
        seeTitle("A → あ")
        for id in due { swipe(id, knew: id != missed) }
        tap("Back")
        wait("the time is saved") { (studied ?? 0) > 1 }
        tap("Progress")
        see("Known, 7")
        see("Reviews, 88% known")
        // Each bar says for VoiceOver what it is made of.
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Known 7 words, Missed 1 word'")).firstMatch
        XCTAssert(bar.waitForExistence(timeout: 5), "today's bar doesn't say what it shows")
        photo("progress-after-the-session")

        tap("Set a date")
        seeTitle("Settings")
        XCTAssert(app.switches["Finish by a date"].firstMatch.waitForExistence(timeout: 5), "the date is set there")
    }

    /// Five new words a day for ten days: the 814 of N5 take 153 more days, and the last ones three weeks of reviews.
    func testOnTrackForTheGoalOrNot() throws {
        let words = Self.words(in: "greetings").prefix(20) + Self.words(in: "people").prefix(15) + Self.words(in: "family").prefix(15)
        XCTAssertEqual(words.count, 50)
        try seed(Dictionary(uniqueKeysWithValues: words.enumerated().map { ($1, Side(level: 1, reviewed: -1, due: 3, started: $0 / 5 - 10)) }),
                 added: Dictionary(uniqueKeysWithValues: (-10 ... -1).map { ($0, 5) }))
        for (goal, says) in [(173, "On track"), (170, "3 days behind")] {
            launch(goal: goal)
            tap("Progress")
            see("50, of 814")
            XCTAssert(app.buttons[says].waitForExistence(timeout: 5), "not \(says) for a goal in \(goal) days")
            photo("progress-goal-\(goal)")
            app.terminate()
        }
    }

    /// Nothing to show yet, and nothing in the way.
    func testANewPhone() throws {
        launch()
        tap("Progress")
        see("0, of 814")
        XCTAssertFalse(app.staticTexts["Last 4 weeks"].exists)
        try buttonsAreUsable()
        photo("progress-empty")
    }
}
