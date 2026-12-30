import XCTest

/// Opens every page once, looks whether its buttons can be used, and takes a picture of it for whoever looks at the run:
/// nothing here says whether a page is pretty.
final class ScreenTests: AppTest {
    func testEveryPageInLight() throws { try tour(dark: false) }
    func testEveryPageInDark() throws { try tour(dark: true) }

    private func tour(dark: Bool) throws {
        let look = dark ? "dark" : "light"
        // A garden after some weeks: plants of every size, and a few words due.
        var words: [String: Side] = [:]
        for (n, list) in ["greetings", "people", "family", "numbers", "time", "food", "verbs_daily", "home", "kanji_n5"].enumerated() {
            for (i, id) in Self.words(in: list).prefix(24 - n).enumerated() {
                words[id] = Side(level: max(5 - n / 2 - i / 8, 0), wait: 8, reviewed: -3, due: i % 6 == 0 ? 0 : 5)
            }
        }
        try seed(words)
        launch(words: 20, dark: dark, still: true)
        XCTAssert(app.buttons["Start"].waitForExistence(timeout: 20))
        try page("1-today-\(look)")
        tap("Settings")
        seeTitle("Settings")
        try page("2-settings-\(look)")
        tap("Back")

        tap("Lists")
        see("リスト")
        try page("3-lists-\(look)")
        open("Greetings")
        let word = Self.greetings[0]
        XCTAssert(row(word).waitForExistence(timeout: 10))
        try page("4-list-\(look)")
        // The first tap uncovers the word, the second one on the English side opens its card.
        let english = row(word).coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        english.tap()
        wait("the word is open") { !isCovered(word) }
        english.tap()
        see("Good morning, you're early!")
        try page("5-word-\(look)")
        app.swipeDown(velocity: .fast)
        tap("Lists")
        open("All words")
        see("ぜんぶの ことば")
        try page("6-all-words-\(look)")
        tap("Lists")
        open("N5 kanji")
        see("かんじ")
        try page("7-kanji-\(look)")

        tap("Listen")
        see("Sentences you can follow")
        try page("8-listen-\(look)")
        open("One topic")
        seeTitle("One topic")
        open("Greetings")
        XCTAssert(app.buttons["Pause"].waitForExistence(timeout: 10))
        try page("9-topics-playing-\(look)")
        // Without the player's bar, which stands on every page while something plays.
        app.terminate()
        launch(words: 20, dark: dark, still: true)
        tap("Progress")
        see("Last 4 weeks")
        try page("10-progress-\(look)")
    }

    private func page(_ name: String) throws {
        photo(name)
        try buttonsAreUsable()
    }

    /// A row of a page, by the start of its text.
    private func open(_ title: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssert(row.waitForExistence(timeout: 10), "no row \(title)")
        row.tap()
    }
}
