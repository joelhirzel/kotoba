import XCTest

final class ListTests: AppTest {
    /// A list is practice: it plants new words and never grows a plant.
    func testAListIsOnlyPractice() throws {
        let grown = Self.greetings[0], new = Self.greetings[1]
        try seed([grown])
        launch()
        tap("Lists")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Greetings'")).firstMatch.tap()
        XCTAssert(row(grown).waitForExistence(timeout: 10))
        XCTAssert(isCovered(grown) && isCovered(new))
        photo("list")
        swipe(grown, knew: true)
        swipe(new, knew: true)
        wait("the new word is planted") { saved(new, .understand) != nil }
        let same = try XCTUnwrap(saved(grown, .understand))
        XCTAssertEqual([same.level, same.wait, same.due], [2, 8, 0], "a known word stays as it was")
        XCTAssertEqual(saved(new, .understand)?.level, 0, "a new one begins as a seed")

        swipe(grown, knew: false)
        wait("a miss brings it back tomorrow at the latest") { (saved(grown, .understand)?.due ?? 99) <= 1 }
        XCTAssertEqual(saved(grown, .understand)?.level, 2, "and leaves the plant alone")
    }

    func testAWordIsFoundInEveryWriting() throws {
        launch()
        tap("Lists")
        tap("Search")
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("taberu")
        let found = row("たべる|食べる")
        XCTAssert(found.waitForExistence(timeout: 10))
        XCTAssert(found.label.contains("to eat"), found.label)
        photo("search")
        for text in ["食べる", "たべる", "to eat"] {
            app.buttons["Clear text"].tap()
            wait("the page is empty again") { !found.exists }
            field.typeText(text)
            XCTAssert(found.waitForExistence(timeout: 10), "not found by \(text)")
        }
    }
}
