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

    /// The background fills the page with nothing on it, and the page says when nothing was found.
    func testASearchWithoutAResultSaysSo() throws {
        for dark in [false, true] {
            let look = dark ? "dark" : "light"
            launch(dark: dark)
            tap("Lists")
            tap("Search")
            let field = app.searchFields.firstMatch
            XCTAssert(field.waitForExistence(timeout: 10))
            let nothing = app.staticTexts["Nothing found"]
            wait("the background fills the page before typing") { backgroundReachesTheEdge(dark: dark) }
            XCTAssertFalse(nothing.exists, "nothing was searched for yet")
            photo("search-empty-\(look)")

            field.tap()
            field.typeText("qqxx")
            XCTAssert(nothing.waitForExistence(timeout: 10), "a search without a result says nothing")
            wait("the background fills the page without a result") { backgroundReachesTheEdge(dark: dark) }
            photo("search-nothing-\(look)")

            app.buttons["Clear text"].tap()
            field.typeText("taberu")
            XCTAssert(row("たべる|食べる").waitForExistence(timeout: 10))
            XCTAssertFalse(nothing.exists, "something was found")
            wait("the background fills the page with results") { backgroundReachesTheEdge(dark: dark) }
        }
    }

    /// Whether the page's own colour (`Theme.page`) reaches the edge of the screen. Looked up halfway down,
    /// below the glow of the dark look and above the keyboard. The sizes the app reports are the same either way.
    private func backgroundReachesTheEdge(dark: Bool) -> Bool {
        let image = app.screenshot().image.cgImage!
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let edge = image.cropping(to: CGRect(x: 6, y: image.height * 52 / 100, width: 1, height: 1))!
        context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let page = dark ? [0x0E, 0x10, 0x26] : [0xFF, 0xF8, 0xEE]
        return zip(pixel, page).allSatisfy { abs(Int($0) - $1) <= 4 }
    }
}
