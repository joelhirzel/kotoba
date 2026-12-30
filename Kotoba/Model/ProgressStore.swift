import Foundation
import Observation

// The saved types are free of the main actor: the file is written from a queue of its own (`save`).

/// Which way a word is asked. Each way has its own level and due date, and its own side of the plant.
nonisolated enum Way: String, Codable, CaseIterable, Sendable {
    /// あ → A: the Japanese is shown and the English is guessed. The left side of the plant.
    case understand
    /// A → あ: the English is shown and the Japanese is guessed. The right side of the plant.
    case say

    var label: String { self == .understand ? "あ → A" : "A → あ" }
    var spoken: String { self == .understand ? "Japanese to English" : "English to Japanese" }
}

/// Where one word stands in one way. Levels: 0 seed (just started), 1 sprout, 2 young plant, 3 bud, 4 flower, 5 full bloom.
///
/// The level is what the word has reached and never goes back. How soon it comes up again is `wait`:
/// that is what a miss shortens.
nonisolated struct WordProgress: Codable, Hashable, Sendable {
    var level: Int
    /// Start of the day the word is due again.
    var due: Date
    var started: Date
    var lapses: Int = 0
    var reviews: Int = 0
    var last: Date?
    /// Days between two reviews of this side, as far as it has come.
    var wait: Int = 1
    /// Missed at its last review. It is checked the next day, and once known it goes on with its `wait`.
    var recovering = false
    /// When it was last reviewed. Practice doesn't count, unlike in `last`.
    var reviewed: Date?
    /// The last three review answers, the newest at the end.
    var recent: [Bool] = []

    /// A word that is known well still comes back once a year.
    static let longestWait = 365
    /// The waits up to version 2 of the file, by level.
    static let oldWaits = [1, 1, 3, 7, 14, 30]

    /// One review answer, `elapsed` days after the last one.
    ///
    /// Known: the plant grows a level and the wait gets two and a half times as long, a little more when
    /// the word was overdue. Asked before its time it earns only its share, and the plant grows from half
    /// of the wait on. Missed: the plant stays, the wait is halved (to a month at most, to a week when it
    /// was missed twice in a row) and the next check is tomorrow. The first time it is known again it
    /// goes on with that wait.
    mutating func grade(knew: Bool, elapsed: Int) {
        reviews += 1
        recent = Array((recent + [knew]).suffix(3))
        guard knew else {
            lapses += 1
            wait = max(1, min(recovering ? 7 : 30, (wait + 1) / 2))
            recovering = true
            return
        }
        if recovering {
            recovering = false
            return
        }
        let share = min(Double(max(elapsed, 0)) / Double(wait), 1)
        let late = min(max(elapsed - wait, 0), wait)
        if share >= 0.5 { level = min(level + 1, 5) }
        wait = min(Int((Double(wait) * (1 + 1.5 * share) + 0.5 * Double(late)).rounded(.up)), Self.longestWait)
    }
}

/// What happened on one day.
nonisolated struct DayLog: Codable, Hashable, Sendable {
    /// Reviews answered that day あ → A and whether the word was known.
    /// Days from before practice and review were told apart also hold first meetings and practice misses here.
    var results: [String: Bool] = [:]
    /// The same for reviews answered A → あ.
    var sayResults: [String: Bool] = [:]
    /// The latest practice answer of the day for each word, あ → A: swipes in a list, and in the session
    /// after a side's first answer. They never move a plant. Only kept for today: they show where he
    /// stopped, and are dropped once the day is over (`snapshotOncePerDay`).
    var practice: [String: Bool] = [:]
    /// The same for practice A → あ.
    var sayPractice: [String: Bool] = [:]
    /// Words met for the first time that day.
    var added: Int = 0
    /// Practice swipes that day.
    var practised: Int = 0
}

nonisolated private struct ProgressFile: Codable, Sendable {
    static let current = 3

    /// 1: one track for both ways. 2: a miss went back to seed. 3: the plant stays, `wait` carries the pace.
    var version = Self.current
    /// あ → A. Version 1 only had this, for both ways together.
    var words: [String: WordProgress]
    /// A → あ, from version 2 on.
    var say: [String: WordProgress] = [:]
    var days: [String: DayLog]
}

// Saved progress must keep loading after the app changes: every field is optional when reading,
// so a file written by an older or newer version still opens.
nonisolated extension WordProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let now = Date.now
        level = min(max(try c.decodeIfPresent(Int.self, forKey: .level) ?? 0, 0), 5)
        due = try c.decodeIfPresent(Date.self, forKey: .due) ?? Calendar.current.startOfDay(for: now)
        started = try c.decodeIfPresent(Date.self, forKey: .started) ?? now
        lapses = try c.decodeIfPresent(Int.self, forKey: .lapses) ?? 0
        reviews = try c.decodeIfPresent(Int.self, forKey: .reviews) ?? 0
        last = try c.decodeIfPresent(Date.self, forKey: .last)
        wait = min(max(try c.decodeIfPresent(Int.self, forKey: .wait) ?? Self.oldWaits[level], 1), Self.longestWait)
        recovering = try c.decodeIfPresent(Bool.self, forKey: .recovering) ?? false
        reviewed = try c.decodeIfPresent(Date.self, forKey: .reviewed)
        recent = Array((try c.decodeIfPresent([Bool].self, forKey: .recent) ?? []).suffix(3))
    }
}

nonisolated extension DayLog {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = try c.decodeIfPresent([String: Bool].self, forKey: .results) ?? [:]
        sayResults = try c.decodeIfPresent([String: Bool].self, forKey: .sayResults) ?? [:]
        practice = try c.decodeIfPresent([String: Bool].self, forKey: .practice) ?? [:]
        sayPractice = try c.decodeIfPresent([String: Bool].self, forKey: .sayPractice) ?? [:]
        added = try c.decodeIfPresent(Int.self, forKey: .added) ?? 0
        practised = try c.decodeIfPresent(Int.self, forKey: .practised) ?? 0
    }
}

nonisolated extension ProgressFile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        words = try c.decodeIfPresent([String: WordProgress].self, forKey: .words) ?? [:]
        say = try c.decodeIfPresent([String: WordProgress].self, forKey: .say) ?? [:]
        days = try c.decodeIfPresent([String: DayLog].self, forKey: .days) ?? [:]
        if version < 3 { upgrade() }
    }

    /// A file from before version 3, where a miss took a plant back to seed. The answers of every day are
    /// in the file, so each side gets back the furthest it had grown, with the wait a miss leaves today:
    /// half of what it had. Dates stay as they are, and a side that never fell keeps its level and its wait.
    private mutating func upgrade() {
        // `version` keeps saying what the file was written with. Saving always writes the current one.
        let order = days.keys.sorted()
        func lift(_ side: [String: WordProgress], _ answers: (DayLog) -> [String: Bool]) -> [String: WordProgress] {
            var run: [String: Int] = [:], best: [String: Int] = [:], recent: [String: [Bool]] = [:], reviewed: [String: Date] = [:]
            for key in order {
                guard let log = days[key] else { continue }
                for (id, knew) in answers(log) {
                    let level = knew ? min((run[id] ?? 0) + 1, 5) : 0
                    run[id] = level
                    best[id] = max(best[id] ?? 0, level)
                    recent[id, default: []].append(knew)
                    reviewed[id] = Self.date(ofDay: key)
                }
            }
            var out = side
            for (id, var p) in side {
                p.recent = Array((recent[id] ?? []).suffix(3))
                p.reviewed = reviewed[id]
                if let top = best[id], top > p.level {
                    p.recovering = p.level == 0 && p.recent.last == false
                    p.wait = max(p.wait, (WordProgress.oldWaits[top] + 1) / 2)
                    p.level = top
                }
                out[id] = p
            }
            return out
        }
        words = lift(words) { $0.results }
        say = lift(say) { $0.sayResults }
    }

    /// Noon of a day as `ProgressStore.dayKey` writes it.
    private static func date(ofDay key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

/// The state waiting to be written, handed from the main thread to the writing queue.
nonisolated private final class Unsaved: @unchecked Sendable {
    private let lock = NSLock()
    private var file: ProgressFile?

    /// Returns true when nothing was waiting, so a write has to be started.
    func put(_ new: ProgressFile) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let wasEmpty = file == nil
        file = new
        return wasEmpty
    }

    func take() -> ProgressFile? {
        lock.lock()
        defer { lock.unlock() }
        defer { file = nil }
        return file
    }
}

@Observable
final class ProgressStore {
    /// あ → A progress by word id. Everything saved before the two ways were told apart is in here.
    private(set) var words: [String: WordProgress] = [:]
    /// A → あ progress by word id.
    private(set) var say: [String: WordProgress] = [:]
    private(set) var days: [String: DayLog] = [:]

    static let levelNames = ["seed", "sprout", "young plant", "bud", "flower", "full bloom"]
    /// From this level on, kanji appear next to the kana.
    static let kanjiLevel = 4

    /// Set when a saved file existed but couldn't be read. The file was copied to Backups first.
    private(set) var loadProblem = false
    /// Set when that copy failed too: nothing is written until a backup is restored, so the file stays as it is.
    private var saveBlocked = false
    /// Bumped when the app comes back to the front or the date changes, so every screen that shows
    /// "today" (due words, the streak, today's answers) redraws after midnight.
    private(set) var clock = 0
    /// Ids of the words in the app. Progress for other ids is kept, but not counted as due.
    private var known: Set<String>?

    private let fileURL: URL
    /// The file is written here, one save after the other, so a swipe never waits for it: late in the
    /// plan a save takes longer than a frame.
    private let writer = DispatchQueue(label: "kotoba.progress", qos: .userInitiated)
    /// The newest state that isn't on disk yet. A save that is overtaken by the next one is never written.
    private let unsaved = Unsaved()
    /// Daily copies, visible in the Files app under On My iPhone › Kotoba › Backups.
    let backupDir: URL
    /// What "Save a backup…" hands over. Written when Settings opens, and again by a reset or a restore on that page.
    private(set) var backupURL: URL?
    private var lastSnapshotDay: String?
    /// Read fresh each time: a calendar kept from launch would stay in the old time zone after a flight.
    private var calendar: Calendar { .current }
    private static let keptSnapshots = 30

    init() {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("progress.json")
        backupDir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Backups")
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        guard fm.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let file = try Self.decoder.decode(ProgressFile.self, from: data)
            // The file as it was before the plants stopped falling back. Kept for good.
            let before = backupDir.appendingPathComponent("before the new learning rules.json")
            if file.version < 3, !fm.fileExists(atPath: before.path) { try? data.write(to: before, options: .atomic) }
            words = file.words
            say = file.say
            days = file.days
        } catch {
            // Never overwrite progress that couldn't be read: keep a copy to restore later,
            // and move the file itself out of the way of the next save.
            let stamp = Self.stamp()
            let copied = (try? fm.copyItem(at: fileURL, to: backupDir.appendingPathComponent("unreadable \(stamp).json"))) != nil
            let moved = (try? fm.moveItem(at: fileURL, to: dir.appendingPathComponent("progress unreadable \(stamp).json"))) != nil
            loadProblem = true
            saveBlocked = !copied && !moved
        }
    }

    /// Called once at launch with the words in this version of the app.
    /// `renamed` maps old word ids to new ones, so a word whose kana or kanji was corrected keeps its progress.
    func adopt(knownIDs: Set<String>, renamed: [String: String]) {
        var moved = false
        for (old, new) in renamed {
            if let p = words[old], words[new] == nil {
                words[new] = p
                words[old] = nil
                moved = true
            }
            if let p = say[old], say[new] == nil {
                say[new] = p
                say[old] = nil
                moved = true
            }
        }
        known = knownIDs
        if moved { save() }
    }

    // MARK: Reading

    var today: Date {
        _ = clock
        return calendar.startOfDay(for: .now)
    }

    /// Call when the app comes to the front and when the date changes.
    func wake() { clock += 1 }

    /// The calendar day a word is due. Due dates are saved as the start of a day in the time zone of that
    /// moment, so after a move (Zurich to Tokyo) the same instant falls in the morning. Reading it at noon
    /// gives the same day in both places.
    private func dueDay(_ p: WordProgress) -> Date {
        calendar.startOfDay(for: p.due.addingTimeInterval(12 * 3600))
    }

    private func track(_ way: Way) -> [String: WordProgress] { way == .understand ? words : say }

    private func set(_ p: WordProgress?, _ id: String, _ way: Way) {
        if way == .understand { words[id] = p } else { say[id] = p }
    }

    private func isKnown(_ id: String) -> Bool { known?.contains(id) ?? true }

    func progress(_ id: String, _ way: Way) -> WordProgress? { track(way)[id] }

    func level(_ id: String, _ way: Way) -> Int? { track(way)[id]?.level }

    /// The further of the two sides: kanji join in once a word is familiar either way.
    func topLevel(_ id: String) -> Int? {
        [words[id]?.level, say[id]?.level].compactMap { $0 }.max()
    }

    /// Started in at least one way.
    func isStarted(_ id: String) -> Bool { words[id] != nil || say[id] != nil }

    func isDue(_ id: String, _ way: Way) -> Bool {
        guard let p = track(way)[id] else { return false }
        return dueDay(p) <= today
    }

    /// Due in at least one way.
    func isDue(_ id: String) -> Bool { isDue(id, .understand) || isDue(id, .say) }

    /// The way a due word is asked. With both sides due it is A → あ, the harder one: knowing that
    /// settles both. When A → あ was missed the last time, あ → A comes first, so a hard word gets its
    /// easier side in between.
    func dueWay(_ id: String) -> Way? {
        guard isDue(id, .say), let s = say[id] else { return isDue(id, .understand) ? .understand : nil }
        if s.recovering, isDue(id, .understand), let u = words[id], dueDay(u) < dueDay(s) { return .understand }
        return .say
    }

    /// How urgent a due word is: first what was missed at its last review, then what has waited longest
    /// for its wait. A word due today after three days has waited once, one that is three days late twice.
    func urgency(_ id: String) -> Double {
        let now = todayNumber
        return Way.allCases.compactMap { way -> Double? in
            guard let p = track(way)[id], isDue(id, way) else { return nil }
            return p.recovering ? 1000 : Double(elapsed(p, now)) / Double(p.wait)
        }.max() ?? 0
    }

    /// For "Mix": the way that is due, otherwise the side that has grown less. A new word starts あ → A.
    func mixedWay(_ id: String) -> Way {
        if let due = dueWay(id) { return due }
        return (say[id]?.level ?? -1) < (words[id]?.level ?? -1) ? .say : .understand
    }

    /// Met for the first time today, in any way.
    func isNewToday(_ id: String) -> Bool {
        guard let first = [words[id]?.started, say[id]?.started].compactMap({ $0 }).min() else { return false }
        return calendar.isDate(first, inSameDayAs: .now)
    }

    /// Whether a word was answered today in one way, in review or in practice.
    func wasAnsweredToday(_ id: String, _ way: Way) -> Bool {
        let log = todayLog
        return (way == .understand ? (log.results[id] ?? log.practice[id]) : (log.sayResults[id] ?? log.sayPractice[id])) != nil
    }

    /// Today's latest practice answers in one way, for the marks in a list. `nil` takes both ways together.
    func practiceToday(_ way: Way?) -> [String: Bool] {
        let log = todayLog
        switch way {
        case .understand: return log.practice
        case .say: return log.sayPractice
        case nil: return log.practice.merging(log.sayPractice) { $0 && $1 }
        }
    }

    /// Every word answered today, in review or in practice, in either way.
    var answeredTodayIDs: Set<String> {
        let log = todayLog
        return Set(log.results.keys).union(log.sayResults.keys).union(log.practice.keys).union(log.sayPractice.keys)
    }

    /// Words started in at least one way that are in this version of the app.
    var startedIDs: Set<String> {
        Set(words.keys).union(say.keys).filter(isKnown)
    }

    var dueIDs: Set<String> {
        startedIDs.filter { isDue($0) }
    }

    var startedCount: Int { startedIDs.count }

    // MARK: More than today's words

    /// Where one side of a word stands today, in whole calendar days.
    private struct Standing {
        /// Days until it is due. 0 or less: due.
        let untilDue: Int
        /// Days since it was last answered or practised. 0: today.
        let sinceSeen: Int

        /// Not due yet, rested at least one night, and at least half of the wait since it was last seen
        /// is over: a three-day wait opens a day early, a week after four days, a month after fifteen.
        var isEarly: Bool { untilDue > 0 && sinceSeen >= 1 && sinceSeen >= untilDue }
    }

    /// The number of the calendar day a moment falls on, in the phone's time zone. The same days the
    /// calendar gives, at a fraction of the cost, which counts when every word is looked at.
    private static func dayNumber(_ date: Date, _ zone: TimeZone) -> Int {
        Int(((date.timeIntervalSinceReferenceDate + Double(zone.secondsFromGMT(for: date))) / 86400).rounded(.down))
    }

    /// Today's day number, to compare `standing` against.
    private var todayNumber: (zone: TimeZone, day: Int) {
        _ = clock
        let zone = calendar.timeZone
        return (zone, Self.dayNumber(.now, zone))
    }

    private func standing(_ p: WordProgress, _ now: (zone: TimeZone, day: Int)) -> Standing {
        // Due dates are read at noon, as in `dueDay`.
        Standing(untilDue: Self.dayNumber(p.due.addingTimeInterval(12 * 3600), now.zone) - now.day,
                 sinceSeen: now.day - Self.dayNumber(p.last ?? p.started, now.zone))
    }

    /// Days since a side was last reviewed. A side from before that was saved counts from its date.
    private func elapsed(_ p: WordProgress, _ now: (zone: TimeZone, day: Int)) -> Int {
        if let reviewed = p.reviewed { return now.day - Self.dayNumber(reviewed, now.zone) }
        return p.wait - standing(p, now).untilDue
    }

    /// The sides of a word that a review answer counts for today: those that are due, and with none due
    /// those that are far enough along.
    private func openSides(_ id: String) -> (understand: Bool, say: Bool) {
        let due = (understand: isDue(id, .understand), say: isDue(id, .say))
        return due.understand || due.say ? due : earlySides(id, todayNumber)
    }

    /// The sides of a word that can be reviewed ahead of their date. None when the word is due anyway, or
    /// when it was answered or practised today in either way: a word that was just seen rests until
    /// tomorrow, so an early answer still says something about memory.
    private func earlySides(_ id: String, _ now: (zone: TimeZone, day: Int)) -> (understand: Bool, say: Bool) {
        let u = words[id].map { standing($0, now) }
        let s = say[id].map { standing($0, now) }
        for side in [u, s] {
            if let side, side.untilDue <= 0 || side.sinceSeen <= 0 { return (false, false) }
        }
        return (u?.isEarly == true, s?.isEarly == true)
    }

    private func earlyWay(_ id: String, _ now: (zone: TimeZone, day: Int)) -> Way? {
        let sides = earlySides(id, now)
        return sides.say ? .say : (sides.understand ? .understand : nil)
    }

    /// The way a word can be reviewed ahead of its date, nil when it can't. A → あ first, as for due words.
    func earlyWay(_ id: String) -> Way? { earlyWay(id, todayNumber) }

    /// Words that can be reviewed ahead today, each with the day it would have come up by itself.
    var early: [String: Date] {
        let now = todayNumber
        var out: [String: Date] = [:]
        for id in Set(words.keys).union(say.keys) where isKnown(id) {
            guard let way = earlyWay(id, now), let p = track(way)[id] else { continue }
            out[id] = dueDay(p)
        }
        return out
    }

    // MARK: Records

    private func record(_ id: String, _ now: (zone: TimeZone, day: Int)) -> WordRecord? {
        let sides = [words[id], say[id]].compactMap { $0 }
        guard !sides.isEmpty else { return nil }
        let standings = sides.map { standing($0, now) }
        return WordRecord(
            reviews: sides.reduce(0) { $0 + $1.reviews },
            misses: sides.reduce(0) { $0 + $1.lapses },
            level: sides.map(\.level).min() ?? 0,
            daysSinceSeen: standings.map(\.sinceSeen).min() ?? 0,
            daysUntilDue: standings.map(\.untilDue).min() ?? 0,
            isHard: sides.contains { side in side.recent.filter { !$0 }.count >= WordRecord.hardMisses })
    }

    /// What has been counted for one word, both ways together. Nil while it isn't started.
    func record(_ id: String) -> WordRecord? { record(id, todayNumber) }

    /// The record of every started word of the app, for the All words page.
    var records: [String: WordRecord] {
        let now = todayNumber
        var out: [String: WordRecord] = [:]
        for id in Set(words.keys).union(say.keys) where isKnown(id) {
            out[id] = record(id, now)
        }
        return out
    }

    /// When one side was last answered or practised, in words: "today", "yesterday", "5 days ago".
    func lastSeenText(_ id: String, _ way: Way) -> String? {
        guard let p = track(way)[id] else { return nil }
        switch standing(p, todayNumber).sinceSeen {
        case ...0: return "today"
        case 1: return "yesterday"
        case let days: return "\(days) days ago"
        }
    }

    var todayLog: DayLog {
        _ = clock
        return days[Self.dayKey(.now)] ?? DayLog()
    }

    /// Days in a row with at least one word answered, counting today only once something was answered.
    var streak: Int {
        func active(_ day: Date) -> Bool {
            guard let log = days[Self.dayKey(day)] else { return false }
            return !log.results.isEmpty || !log.sayResults.isEmpty || log.practised > 0
        }
        var count = 0
        var day = today
        if !active(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        while active(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    func nextReviewText(_ id: String, _ way: Way) -> String? {
        guard let p = track(way)[id] else { return nil }
        let days = calendar.dateComponents([.day], from: today, to: dueDay(p)).day ?? 0
        switch days {
        case ...0: return "due today"
        case 1: return "next review tomorrow"
        default: return "next review in \(days) days"
        }
    }

    // MARK: Changing

    /// What `mark` changed, so it can be taken back.
    struct Undo {
        let id: String
        /// The way the word was asked.
        let way: Way
        fileprivate let understand: WordProgress?
        fileprivate let say: WordProgress?
        fileprivate let day: String
        fileprivate let result: Bool?
        fileprivate let sayResult: Bool?
        fileprivate let practice: Bool?
        fileprivate let sayPractice: Bool?
        fileprivate var added = 0
        fileprivate var practised = 0
    }

    /// One swipe on a word. Practice and review are told apart, and a plant only grows in review.
    ///
    /// Practice is every swipe in a list (`session` false). It can be repeated as often as he likes:
    /// - First meeting: the side is planted as a seed and comes back for its first review tomorrow,
    ///   whether he knew the word or not. There is no "add words first".
    /// - Knew it: nothing changes.
    /// - Missed it: a side that would only come back later is checked tomorrow instead. Nothing is lost.
    ///
    /// Review is Today's session (`session` true), for a side that is due, or far enough along when he
    /// keeps going (`openSides`): see `WordProgress.grade`. A word is asked one way. When both sides are
    /// open and he knew it A → あ, that settles あ → A too. Once a side has had its answer every later
    /// swipe of the day on it is practice, so going over a word again never counts twice.
    ///
    /// In the session a word that only has one side gets the other one as a seed, due tomorrow, so both
    /// ways are learned from the same day on.
    @discardableResult
    func mark(_ id: String, knew: Bool, way: Way = .understand, session: Bool = false) -> Undo {
        let now = Date.now
        let day = Self.dayKey(now)
        var log = days[day] ?? DayLog()
        var undo = Undo(id: id, way: way, understand: words[id], say: say[id], day: day,
                        result: log.results[id], sayResult: log.sayResults[id],
                        practice: log.practice[id], sayPractice: log.sayPractice[id])
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let newWord = !isStarted(id)
        let open = session ? openSides(id) : (understand: false, say: false)

        if way == .say ? open.say : open.understand {
            review(id, way, knew: knew, now, &log)
            if knew, way == .say, open.understand { review(id, .understand, knew: true, now, &log) }
        } else {
            if var p = track(way)[id] {
                // A miss asks for an earlier check, never for a smaller plant. In the session every side
                // that needed an answer has had it, so going over a word again asks for nothing.
                if !knew, !session, dueDay(p) > tomorrow { p.due = tomorrow }
                p.last = now
                set(p, id, way)
            } else {
                set(WordProgress(level: 0, due: tomorrow, started: now, last: now), id, way)
                if newWord {
                    log.added += 1
                    undo.added = 1
                }
            }
            if way == .understand { log.practice[id] = knew } else { log.sayPractice[id] = knew }
            log.practised += 1
            undo.practised = 1
        }
        if session {
            let other: Way = way == .understand ? .say : .understand
            if track(other)[id] == nil {
                set(WordProgress(level: 0, due: tomorrow, started: now), id, other)
            }
        }

        days[day] = log
        save()
        return undo
    }

    /// One review answer for one side.
    private func review(_ id: String, _ way: Way, knew: Bool, _ now: Date, _ log: inout DayLog) {
        guard var p = track(way)[id] else { return }
        p.grade(knew: knew, elapsed: elapsed(p, todayNumber))
        p.due = calendar.date(byAdding: .day, value: knew ? p.wait : 1, to: today)!
        p.last = now
        p.reviewed = now
        set(p, id, way)
        if way == .understand { log.results[id] = knew } else { log.sayResults[id] = knew }
    }

    func undo(_ u: Undo) {
        words[u.id] = u.understand
        say[u.id] = u.say
        var log = days[u.day] ?? DayLog()
        log.results[u.id] = u.result
        log.sayResults[u.id] = u.sayResult
        log.practice[u.id] = u.practice
        log.sayPractice[u.id] = u.sayPractice
        log.added = max(log.added - u.added, 0)
        log.practised = max(log.practised - u.practised, 0)
        days[u.day] = log
        save()
    }

    /// For words already known from elsewhere: both sides straight to bud, due in a week.
    func markKnown(_ ids: [String]) {
        let now = Date.now
        for id in ids {
            for way in Way.allCases {
                var p = track(way)[id] ?? WordProgress(level: 0, due: today, started: now)
                p.level = max(p.level, 3)
                p.wait = max(p.wait, 7)
                p.reviewed = now
                p.due = calendar.date(byAdding: .day, value: p.wait, to: today)!
                set(p, id, way)
            }
        }
        save()
    }

    func forget(_ id: String) {
        words[id] = nil
        say[id] = nil
        save()
    }

    func resetAll() {
        safetyCopy("before reset")
        words = [:]
        say = [:]
        days = [:]
        save()
        writeBackup()
    }

    // MARK: Saving and backup

    private func save() {
        guard !saveBlocked else { return }
        snapshotOncePerDay()
        // A copy of the state as it is now. The dictionaries are shared until one changes, so this costs nothing.
        let url = fileURL
        let unsaved = unsaved
        guard unsaved.put(ProgressFile(words: words, say: say, days: days)) else { return }
        writer.async {
            guard let file = unsaved.take(), let data = try? Self.encode(file) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Waits until every save is on disk. Called when the app leaves the screen.
    func flush() {
        writer.sync {}
    }

    /// Before the first change of each day, copies yesterday's state to Backups and keeps the last 30 days.
    /// Then the practice marks of past days go: nothing reads them once their day is over, and with them
    /// the file would grow by every word of every session.
    private func snapshotOncePerDay() {
        let day = Self.dayKey(.now)
        guard lastSnapshotDay != day else { return }
        lastSnapshotDay = day
        flush()
        let fm = FileManager.default
        let target = backupDir.appendingPathComponent("progress \(day).json")
        if fm.fileExists(atPath: fileURL.path), !fm.fileExists(atPath: target.path) {
            try? fm.copyItem(at: fileURL, to: target)
            let old = ((try? fm.contentsOfDirectory(atPath: backupDir.path)) ?? [])
                .filter { $0.hasPrefix("progress ") && $0.hasSuffix(".json") }
                .sorted()
                .dropLast(Self.keptSnapshots)
            for name in old {
                try? fm.removeItem(at: backupDir.appendingPathComponent(name))
            }
        }
        for (key, log) in days where key != day && !(log.practice.isEmpty && log.sayPractice.isEmpty) {
            days[key]?.practice = [:]
            days[key]?.sayPractice = [:]
        }
    }

    func exportData() throws -> Data {
        try Self.encode(ProgressFile(words: words, say: say, days: days))
    }

    /// The file as it is saved. An encoder of its own each time, so it can run beside the main thread.
    nonisolated private static func encode(_ file: ProgressFile) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return try e.encode(file)
    }

    /// Writes a dated copy for the share sheet, e.g. to save in iCloud Drive.
    func writeBackup() {
        let name = "Kotoba backup \(Self.dayKey(.now)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let written = (try? exportData().write(to: url, options: .atomic)) != nil
        backupURL = written ? url : nil
    }

    enum ImportError: Error { case noProgress }

    /// How many words a backup file holds. Throws when the file isn't a Kotoba backup or holds no words:
    /// every field is optional when reading, so any JSON file would otherwise count as an empty backup.
    static func wordCount(inBackup data: Data) throws -> Int {
        let file = try decoder.decode(ProgressFile.self, from: data)
        let ids = Set(file.words.keys).union(file.say.keys)
        guard !ids.isEmpty else { throw ImportError.noProgress }
        return ids.count
    }

    /// Replaces all progress with a backup. What was there before goes to Backups first.
    func importData(_ data: Data) throws {
        let file = try Self.decoder.decode(ProgressFile.self, from: data)
        guard !file.words.isEmpty || !file.say.isEmpty else { throw ImportError.noProgress }
        safetyCopy("before restore")
        words = file.words
        say = file.say
        days = file.days
        saveBlocked = false
        loadProblem = false
        save()
        writeBackup()
    }

    /// A copy of the current state in Backups, before something replaces it. Never pruned.
    private func safetyCopy(_ label: String) {
        guard !words.isEmpty || !say.isEmpty, let data = try? exportData() else { return }
        try? data.write(to: backupDir.appendingPathComponent("\(label) \(Self.stamp()).json"), options: .atomic)
    }

    // MARK: Helpers

    /// Today's date and the second, for file names that must not collide.
    private static func stamp() -> String {
        dayKey(.now) + " " + String(Int(Date.now.timeIntervalSince1970))
    }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
