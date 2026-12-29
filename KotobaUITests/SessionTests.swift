import XCTest

/// Today's session, from the garden and back to it.
final class SessionTests: AppTest {
    /// A whole day: eight reviews with one miss, two new words, and all of them together.
    func testADayFromStartToEnd() throws {
        let due = Array(Self.greetings.prefix(8)), missed = due[3]
        try seed(due)
        launch()
        see("10, words")
        tap("Start")

        seeTitle("A → あ")
        XCTAssertEqual(rows, due, "the reviews come in the order of the list")
        XCTAssert(due.allSatisfy(isCovered), "every answer is covered at first")
        XCTAssertFalse(app.buttons["Next"].exists, "no button before every word has its answer")
        for id in due { swipe(id, knew: id != missed) }
        photo("session-review")
        XCTAssert(app.buttons["Next"].waitForExistence(timeout: 5))
        tap("Again")
        wait("only the missed word is covered again") { due.filter(isCovered) == [missed] }
        swipe(missed, knew: true)
        tap("Next")

        seeTitle("New")
        let new = rows
        XCTAssertEqual(new.count, 2, "a quarter of the day may be new")
        XCTAssert(Set(new).isDisjoint(with: due) && !new.contains(where: isCovered), "new words are shown open first")
        tap("Start")
        for title in ["あ → A", "A → あ"] {
            seeTitle(title)
            wait("both are covered") { new.allSatisfy(isCovered) }
            for id in rows { swipe(id, knew: true) }
            tap("Next")
        }

        seeTitle("All together")
        XCTAssertEqual(Set(rows), Set(due + new), "every word of the day once more")
        photo("session-all-together")
        let order = rows, slipped = order[5]
        for id in order { swipe(id, knew: id != slipped) }
        tap("Again")
        wait("only the missed word is covered again") { order.filter(isCovered) == [slipped] }
        XCTAssertEqual(rows, order, "and every word keeps its place")
        swipe(slipped, knew: true)
        tap("Next")
        see("よくできました")
        photo("session-done")
        tap("Back")
        XCTAssert(app.buttons["Keep going"].waitForExistence(timeout: 10))

        quit()
        XCTAssertEqual(saved(slipped, .say)?.due, 1, "missed on the last page: back tomorrow")
        for id in due where id != missed && id != slipped {
            for way in [Way.understand, .say] {
                let now = try XCTUnwrap(saved(id, way))
                XCTAssertEqual([now.level, now.wait, now.due], [3, 20, 20], "known: a level up, back after two and a half times the wait (\(id), \(way))")
            }
        }
        let slip = try XCTUnwrap(saved(missed, .say))
        XCTAssertEqual([slip.level, slip.due], [2, 1], "missed: the plant stays, the word is back tomorrow")
        XCTAssert(slip.recovering, "knowing it on the second go doesn't undo the miss")
        for id in new { XCTAssertNotNil(saved(id, .understand)); XCTAssertNotNil(saved(id, .say)) }
        XCTAssertEqual(startedCount, 10)
    }

    /// A swipe the other way changes the answer, the same way again takes it back.
    func testAnAnswerCanBeChangedAndTakenBack() throws {
        let due = Array(Self.greetings.prefix(8)), id = due[0]
        try seed(due)
        launch()
        tap("Start")
        seeTitle("A → あ")
        swipe(id, knew: true)
        wait("known is saved") { saved(id, .say)?.level == 3 }
        swipe(id, knew: false)
        wait("the miss replaces it") { saved(id, .say)?.level == 2 && saved(id, .say)?.due == 1 }

        let row = row(id)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
            .press(forDuration: 0.02, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0.02)
        wait("no answer is left on the row") { !row.label.hasPrefix("Missed it") && !row.label.hasPrefix("Knew it") }
        wait("and none in the file") {
            guard let now = saved(id, .say) else { return false }
            return [now.level, now.wait, now.due, now.reviewed] == [2, 8, 0, -8] && !now.recovering
        }
    }

    /// Closed in the middle, the day goes on where it was.
    func testADayCanBeLeftAndContinued() throws {
        let due = Array(Self.greetings.prefix(8))
        try seed(due)
        launch()
        tap("Start")
        seeTitle("A → あ")
        for id in due { swipe(id, knew: true) }
        tap("Next")
        seeTitle("New")
        let new = rows
        quit()

        launch()
        see("10, words")
        tap("Continue")
        seeTitle("New")
        XCTAssertEqual(rows, new, "the same new words as before")
        XCTAssertEqual(saved(due[0], .say)?.level, 3, "what was answered is still there")
    }
}
