import XCTest

/// The app in a folder of its own, with progress made for the test. A test taps and swipes like a person
/// and then checks both what the screen says and what was saved.
@MainActor
class AppTest: XCTestCase {
    /// One side of a word in progress.json. Due today, after a wait of eight days.
    struct Side {
        var level = 2
        var wait = 8
        /// Days from today.
        var reviewed = -8
        var due = 0
        var recovering = false
        var started = -40
    }

    enum Way: String { case understand = "words", say }

    let app = XCUIApplication()
    private var home: URL!
    private var began = Date.now
    private static let dates = ISO8601DateFormatter()

    /// The words of the first list, in the order of the app.
    static let greetings: [String] = words(in: "greetings")

    static func words(in list: String) -> [String] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../Kotoba/Resources/content.json").standardized
        let root = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        return (root["lists"] as! [[String: Any]]).first { $0["id"] as? String == list }!["words"] as! [String]
    }

    override func setUp() async throws {
        continueAfterFailure = false
        began = .now
        home = FileManager.default.temporaryDirectory.appendingPathComponent("home-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        app.terminate()
        try? FileManager.default.removeItem(at: home)
    }

    // MARK: Saved files

    private var support: URL { home.appendingPathComponent("Library/Application Support") }
    private var progressFile: URL { support.appendingPathComponent("progress.json") }
    var backups: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("Documents/Backups").path)) ?? []
    }

    private static func day(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: .now))!
    }

    /// Progress to start from: these words, both sides alike.
    func seed(_ words: [String], _ side: Side = Side()) throws {
        try seed(Dictionary(uniqueKeysWithValues: words.map { ($0, side) }))
    }

    /// `added` is how many new words the log has for a day, in days from today.
    func seed(_ words: [String: Side], added: [Int: Int] = [:]) throws {
        let track = words.mapValues { s -> [String: Any] in
            ["level": s.level, "wait": s.wait, "recovering": s.recovering, "reviews": s.level, "lapses": 0, "recent": [Bool](),
             "due": Self.dates.string(from: Self.day(s.due)), "started": Self.dates.string(from: Self.day(s.started)),
             "last": Self.dates.string(from: Self.day(s.reviewed)), "reviewed": Self.dates.string(from: Self.day(s.reviewed))]
        }
        let days = Dictionary(uniqueKeysWithValues: added.map { day, count -> (String, Any) in
            let date = Calendar.current.dateComponents([.year, .month, .day], from: Self.day(day))
            return (String(format: "%04d-%02d-%02d", date.year!, date.month!, date.day!), ["added": count])
        })
        let root: [String: Any] = ["version": 3, "words": track, "say": track, "days": days]
        try JSONSerialization.data(withJSONObject: root).write(to: progressFile)
    }

    /// One side of a word as it is saved now. Nil when the word isn't started.
    func saved(_ id: String, _ way: Way) -> Side? {
        guard let data = try? Data(contentsOf: progressFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let p = (root[way.rawValue] as? [String: [String: Any]])?[id],
              let due = (p["due"] as? String).flatMap(Self.dates.date) else { return nil }
        func days(_ date: Date) -> Int { Calendar.current.dateComponents([.day], from: Self.day(0), to: Calendar.current.startOfDay(for: date)).day! }
        return Side(level: p["level"] as? Int ?? -1, wait: p["wait"] as? Int ?? -1,
                    reviewed: (p["reviewed"] as? String).flatMap(Self.dates.date).map(days) ?? -999,
                    due: days(due), recovering: p["recovering"] as? Bool ?? false)
    }

    /// Seconds on pages with words, as saved. Nil before anything is.
    var studied: Double? { seconds(of: "words") }
    /// Seconds of listening, as saved.
    var listened: Double? { seconds(of: "listening") }

    private func seconds(of part: String) -> Double? {
        guard let data = try? Data(contentsOf: support.appendingPathComponent("study.json")),
              let days = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] else { return nil }
        return days.values.reduce(0) { $0 + ($1[part] ?? 0) }
    }

    var startedCount: Int { wordCount(progressFile) ?? 0 }

    /// How many words are in the file that "Save a backup…" hands over. The app writes it to its own temp folder,
    /// which lies next to the one of the tests and not in `home`.
    var offeredBackup: Int? {
        let apps = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        let folders = (try? FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)) ?? []
        let files = folders.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0.appendingPathComponent("tmp"), includingPropertiesForKeys: nil)) ?? [] }
        // Only those written since the test began, when no other app was in use: older ones can be from another day or another app.
        func written(_ file: URL) -> Date { (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date) ?? .distantPast }
        return files.filter { $0.lastPathComponent.hasPrefix("Kotoba backup ") && written($0) >= began }.max { written($0) < written($1) }.flatMap(wordCount)
    }

    private func wordCount(_ file: URL) -> Int? {
        guard let data = try? Data(contentsOf: file), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return Set((root["words"] as? [String: Any] ?? [:]).keys).union((root["say"] as? [String: Any] ?? [:]).keys).count
    }

    // MARK: The app

    /// Starts the app, or starts it again with what it has saved. Ten words a day keep a test short. `still` is for pictures
    /// that are compared: nothing moves by itself. `goal` is a date to finish by, in days from today,
    /// and `gap` the seconds to answer in Listen.
    func launch(words: Int = 10, dark: Bool = false, still: Bool = false, goal: Int? = nil, gap: Int = 3) {
        app.launchEnvironment["KOTOBA_HOME"] = home.path
        app.launchArguments = ["-day.words", "<integer>\(words)</integer>", "-swipe.shown", "<true/>", "-list.sound", "<false/>",
                               "-goal.on", goal == nil ? "<false/>" : "<true/>", "-goal.day", "<real>\(Self.day(goal ?? 0).timeIntervalSinceReferenceDate + 12 * 3600)</real>",
                               "-podcast.mode", "Chores", "-podcast.gap", "<real>\(gap)</real>",
                               "-look.appearance", dark ? "Dark" : "Light", "-debug.daypart", "day", "-debug.still", still ? "<true/>" : "<false/>", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    /// Closes the app the way a person does: first to the home screen, then away.
    func quit() {
        XCUIDevice.shared.press(.home)
        XCTAssert(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        app.terminate()
    }

    func row(_ id: String) -> XCUIElement { app.descendants(matching: .any)["word:" + id].firstMatch }
    func isCovered(_ id: String) -> Bool { row(id).label.contains("Hidden") }

    /// The words on the page, from top to bottom.
    var rows: [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'word:'")).allElementsBoundByIndex
            .map { ($0.frame.minY, String($0.identifier.dropFirst(5))) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Right for known, left for missed, with a finger on the row.
    func swipe(_ id: String, knew: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let row = row(id)
        XCTAssert(row.waitForExistence(timeout: 5), "no row for \(id)", file: file, line: line)
        let from = row.coordinate(withNormalizedOffset: CGVector(dx: knew ? 0.3 : 0.7, dy: 0.5))
        let to = row.coordinate(withNormalizedOffset: CGVector(dx: knew ? 0.75 : 0.25, dy: 0.5))
        from.press(forDuration: 0.02, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0.02)
        wait("\(id) shows its answer", file: file, line: line) { row.label.hasPrefix(knew ? "Knew it" : "Missed it") }
    }

    func tap(_ button: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[button].firstMatch
        XCTAssert(button.waitForExistence(timeout: 10), "no button \(button)", file: file, line: line)
        button.tap()
    }

    func see(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssert(found.waitForExistence(timeout: 10), "\(text) isn't on the screen", file: file, line: line)
    }

    func seeTitle(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssert(app.navigationBars[title].waitForExistence(timeout: 10), "the page isn't \(title)", file: file, line: line)
    }

    /// Saving happens off the main thread, and pages slide in: give it a moment.
    func wait(_ what: String, file: StaticString = #filePath, line: UInt = #line, until done: () -> Bool) {
        let end = Date.now.addingTimeInterval(5)
        while !done() {
            guard Date.now < end else { return XCTFail("not so: \(what)", file: file, line: line) }
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
    }

    /// Every button on the page has a name for VoiceOver and is big enough for a finger. What Xcode says about contrast and
    /// cut-off text is left out, because it also reports text that is fine. Contrast is checked in Tools/checks/house.py.
    func buttonsAreUsable(file: StaticString = #filePath, line: UInt = #line) throws {
        var problems: [String] = []
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion]) { issue in
            // Xcode's own message doesn't say where it is.
            let element = issue.element.map { "\"\($0.label)\" at \($0.frame)" } ?? "somewhere"
            problems.append("\(issue.compactDescription): \(element)")
            return true
        }
        XCTAssert(problems.isEmpty, problems.joined(separator: "; "), file: file, line: line)
    }

    /// A picture for whoever looks at the run afterwards.
    func photo(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
