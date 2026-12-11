import Foundation
import Observation

/// Where one word stands. Levels: 0 seed (just started), 1 sprout, 2 young plant, 3 bud, 4 flower, 5 full bloom.
struct WordProgress: Codable, Hashable {
    var level: Int
    /// Start of the day the word is due again.
    var due: Date
    var started: Date
    var lapses: Int = 0
    var reviews: Int = 0
    var last: Date?
}

/// What happened on one day.
struct DayLog: Codable, Hashable {
    /// Words answered that day and whether they were known: reviews that were due, first meetings and misses.
    var results: [String: Bool] = [:]
    /// Words met for the first time that day.
    var added: Int = 0
    /// Extra passes over words that weren't due. They don't move a word in the schedule.
    var practised: Int = 0
}

private struct ProgressFile: Codable {
    var version = 1
    var words: [String: WordProgress]
    var days: [String: DayLog]
}

// Saved progress must keep loading after the app changes: every field is optional when reading,
// so a file written by an older or newer version still opens.
extension WordProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let now = Date.now
        level = min(max(try c.decodeIfPresent(Int.self, forKey: .level) ?? 0, 0), 5)
        due = try c.decodeIfPresent(Date.self, forKey: .due) ?? Calendar.current.startOfDay(for: now)
        started = try c.decodeIfPresent(Date.self, forKey: .started) ?? now
        lapses = try c.decodeIfPresent(Int.self, forKey: .lapses) ?? 0
        reviews = try c.decodeIfPresent(Int.self, forKey: .reviews) ?? 0
        last = try c.decodeIfPresent(Date.self, forKey: .last)
    }
}

extension DayLog {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = try c.decodeIfPresent([String: Bool].self, forKey: .results) ?? [:]
        added = try c.decodeIfPresent(Int.self, forKey: .added) ?? 0
        practised = try c.decodeIfPresent(Int.self, forKey: .practised) ?? 0
    }
}

extension ProgressFile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        words = try c.decodeIfPresent([String: WordProgress].self, forKey: .words) ?? [:]
        days = try c.decodeIfPresent([String: DayLog].self, forKey: .days) ?? [:]
    }
}

@Observable
final class ProgressStore {
    private(set) var words: [String: WordProgress] = [:]
    private(set) var days: [String: DayLog] = [:]

    /// Days until the next review after reaching each level.
    static let intervals = [1, 1, 3, 7, 14, 30]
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
    /// Daily copies, visible in the Files app under On My iPhone › Kotoba › Backups.
    let backupDir: URL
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
            let file = try Self.decoder.decode(ProgressFile.self, from: Data(contentsOf: fileURL))
            words = file.words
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

    func progress(_ id: String) -> WordProgress? { words[id] }

    func isStarted(_ id: String) -> Bool { words[id] != nil }

    func isDue(_ id: String) -> Bool {
        guard let p = words[id] else { return false }
        return dueDay(p) <= today
    }

    /// Met for the first time today.
    func isNewToday(_ id: String) -> Bool {
        guard let p = words[id] else { return false }
        return calendar.isDate(p.started, inSameDayAs: .now)
    }

    /// Today's answers for words that were already being learned: the reviews, without today's new words.
    var reviewedToday: [String: Bool] {
        todayLog.results.filter { !isNewToday($0.key) && (known?.contains($0.key) ?? true) }
    }

    var dueIDs: Set<String> {
        let t = today
        return Set(words.filter { dueDay($0.value) <= t && (known?.contains($0.key) ?? true) }.map(\.key))
    }

    /// Words started that are in this version of the app.
    var startedCount: Int {
        guard let known else { return words.count }
        return words.keys.filter(known.contains).count
    }

    var todayLog: DayLog {
        _ = clock
        return days[Self.dayKey(.now)] ?? DayLog()
    }

    /// Days in a row with at least one word answered, counting today only once something was answered.
    var streak: Int {
        func active(_ day: Date) -> Bool {
            guard let log = days[Self.dayKey(day)] else { return false }
            return !log.results.isEmpty || log.practised > 0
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

    func nextReviewText(_ id: String) -> String? {
        guard let p = words[id] else { return nil }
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
        fileprivate let word: WordProgress?
        fileprivate let day: String
        fileprivate let result: Bool?
        fileprivate var added = 0
        fileprivate var practised = 0
    }

    /// One swipe on a word, from any list. There is no "add words first": the first answer starts a word.
    /// - First meeting: the word starts as a sprout (knew) or a seed (missed) and comes back tomorrow.
    /// - Due word: a real review. One level up and a longer wait, or back to seed and due tomorrow.
    /// - Word that isn't due: knowing it is practice and changes nothing; missing it sends it back to seed.
    @discardableResult
    func mark(_ id: String, knew: Bool) -> Undo {
        let now = Date.now
        let day = Self.dayKey(now)
        var undo = Undo(id: id, word: words[id], day: day, result: days[day]?.results[id])
        var log = days[day] ?? DayLog()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!

        if var p = words[id] {
            if dueDay(p) <= today {
                p.level = knew ? min(p.level + 1, 5) : 0
                if !knew { p.lapses += 1 }
                p.due = knew ? calendar.date(byAdding: .day, value: Self.intervals[p.level], to: today)! : tomorrow
                p.reviews += 1
                log.results[id] = knew
            } else if !knew {
                if p.level > 0 {
                    p.level = 0
                    p.lapses += 1
                }
                p.due = tomorrow
                p.reviews += 1
                log.results[id] = false
            } else {
                log.practised += 1
                undo.practised = 1
            }
            p.last = now
            words[id] = p
        } else {
            words[id] = WordProgress(level: knew ? 1 : 0, due: tomorrow, started: now, last: now)
            log.added += 1
            undo.added = 1
            log.results[id] = knew
        }
        days[day] = log
        save()
        return undo
    }

    func undo(_ u: Undo) {
        words[u.id] = u.word
        var log = days[u.day] ?? DayLog()
        log.results[u.id] = u.result
        log.added = max(log.added - u.added, 0)
        log.practised = max(log.practised - u.practised, 0)
        days[u.day] = log
        save()
    }

    /// For words already known from elsewhere: straight to bud, due in a week.
    func markKnown(_ ids: [String]) {
        let now = Date.now
        for id in ids {
            var p = words[id] ?? WordProgress(level: 0, due: today, started: now)
            p.level = max(p.level, 3)
            p.due = calendar.date(byAdding: .day, value: Self.intervals[p.level], to: today)!
            words[id] = p
        }
        save()
    }

    func forget(_ id: String) {
        words[id] = nil
        save()
    }

    func resetAll() {
        safetyCopy("before reset")
        words = [:]
        days = [:]
        save()
    }

    // MARK: Saving and backup

    private func save() {
        guard !saveBlocked else { return }
        snapshotOncePerDay()
        guard let data = try? exportData() else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Before the first change of each day, copies yesterday's state to Backups and keeps the last 30 days.
    private func snapshotOncePerDay() {
        let day = Self.dayKey(.now)
        guard lastSnapshotDay != day else { return }
        lastSnapshotDay = day
        let fm = FileManager.default
        let target = backupDir.appendingPathComponent("progress \(day).json")
        guard fm.fileExists(atPath: fileURL.path), !fm.fileExists(atPath: target.path) else { return }
        try? fm.copyItem(at: fileURL, to: target)
        let old = ((try? fm.contentsOfDirectory(atPath: backupDir.path)) ?? [])
            .filter { $0.hasPrefix("progress ") && $0.hasSuffix(".json") }
            .sorted()
            .dropLast(Self.keptSnapshots)
        for name in old {
            try? fm.removeItem(at: backupDir.appendingPathComponent(name))
        }
    }

    func exportData() throws -> Data {
        try Self.encoder.encode(ProgressFile(words: words, days: days))
    }

    /// Writes a dated copy for the share sheet, e.g. to save in iCloud Drive.
    func writeBackup() -> URL? {
        let name = "Kotoba backup \(Self.dayKey(.now)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard let data = try? exportData(), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }

    enum ImportError: Error { case noProgress }

    /// How many words a backup file holds. Throws when the file isn't a Kotoba backup or holds no words:
    /// every field is optional when reading, so any JSON file would otherwise count as an empty backup.
    static func wordCount(inBackup data: Data) throws -> Int {
        let file = try decoder.decode(ProgressFile.self, from: data)
        guard !file.words.isEmpty else { throw ImportError.noProgress }
        return file.words.count
    }

    /// Replaces all progress with a backup. What was there before goes to Backups first.
    func importData(_ data: Data) throws {
        let file = try Self.decoder.decode(ProgressFile.self, from: data)
        guard !file.words.isEmpty else { throw ImportError.noProgress }
        safetyCopy("before restore")
        words = file.words
        days = file.days
        saveBlocked = false
        loadProblem = false
        save()
    }

    /// A copy of the current state in Backups, before something replaces it. Never pruned.
    private func safetyCopy(_ label: String) {
        guard !words.isEmpty, let data = try? exportData() else { return }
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

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
