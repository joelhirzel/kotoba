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

/// What happened on one day: which words were reviewed and whether they were known.
struct DayLog: Codable, Hashable {
    var results: [String: Bool] = [:]
    var added: Int = 0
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
    /// From this level on, reviews ask English → Japanese.
    static let produceLevel = 2

    /// Set when a saved file existed but couldn't be read. The file was copied to Backups first.
    private(set) var loadProblem = false
    /// Ids of the words in the app. Progress for other ids is kept, but not counted as due.
    private var known: Set<String>?

    private let fileURL: URL
    /// Daily copies, visible in the Files app under On My iPhone › Kotoba › Backups.
    let backupDir: URL
    private var lastSnapshotDay: String?
    private let calendar = Calendar.current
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
            // Never overwrite progress that couldn't be read: keep a copy to restore later.
            let stamp = Self.dayKey(.now) + " " + String(Int(Date.now.timeIntervalSince1970))
            try? fm.copyItem(at: fileURL, to: backupDir.appendingPathComponent("unreadable \(stamp).json"))
            loadProblem = true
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

    var today: Date { calendar.startOfDay(for: .now) }

    func progress(_ id: String) -> WordProgress? { words[id] }

    func isStarted(_ id: String) -> Bool { words[id] != nil }

    func isDue(_ id: String) -> Bool {
        guard let p = words[id] else { return false }
        return p.due <= today
    }

    func isNewToday(_ id: String) -> Bool {
        guard let p = words[id] else { return false }
        return p.reviews == 0 && calendar.isDate(p.started, inSameDayAs: .now)
    }

    var dueIDs: Set<String> {
        let t = today
        return Set(words.filter { $0.value.due <= t && (known?.contains($0.key) ?? true) }.map(\.key))
    }

    /// Words started that are in this version of the app.
    var startedCount: Int {
        guard let known else { return words.count }
        return words.keys.filter(known.contains).count
    }

    var todayLog: DayLog { days[Self.dayKey(.now)] ?? DayLog() }

    /// Days in a row with at least one review, counting today only once something was reviewed.
    var streak: Int {
        var count = 0
        var day = today
        if days[Self.dayKey(day)]?.results.isEmpty ?? true {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        while let log = days[Self.dayKey(day)], !log.results.isEmpty {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    func nextReviewText(_ id: String) -> String? {
        guard let p = words[id] else { return nil }
        let days = calendar.dateComponents([.day], from: today, to: p.due).day ?? 0
        switch days {
        case ...0: return "due today"
        case 1: return "next review tomorrow"
        default: return "next review in \(days) days"
        }
    }

    // MARK: Changing

    /// Starts words as seeds, due today.
    func start(_ ids: [String]) {
        let now = Date.now
        var added = 0
        for id in ids where words[id] == nil {
            words[id] = WordProgress(level: 0, due: today, started: now)
            added += 1
        }
        guard added > 0 else { return }
        days[Self.dayKey(now), default: DayLog()].added += added
        save()
    }

    /// What `mark` changed, so a tap on the other button (or the same one again) can take it back.
    struct Undo {
        let id: String
        let before: WordProgress?
        let resultBefore: Bool?
        let day: String
    }

    /// One tap on Knew it or Missed it, from any list.
    /// - A word not started yet starts here.
    /// - A due word moves in the schedule: up a level, or back to seed.
    /// - A word that isn't due only moves when missed: knowing it early doesn't skip ahead.
    @discardableResult
    func mark(_ id: String, knew: Bool) -> Undo {
        let now = Date.now
        let day = Self.dayKey(now)
        let undo = Undo(id: id, before: words[id], resultBefore: days[day]?.results[id], day: day)
        if words[id] == nil {
            words[id] = WordProgress(level: 0, due: today, started: now)
            days[day, default: DayLog()].added += 1
        }
        var p = words[id]!
        let due = p.due <= today
        if due {
            p.level = knew ? min(p.level + 1, 5) : 0
            if !knew { p.lapses += 1 }
            p.due = calendar.date(byAdding: .day, value: knew ? Self.intervals[p.level] : 1, to: today)!
        } else if !knew && !(p.level == 0) {
            p.level = 0
            p.lapses += 1
            p.due = calendar.date(byAdding: .day, value: 1, to: today)!
        }
        p.reviews += 1
        p.last = now
        words[id] = p
        days[day, default: DayLog()].results[id] = knew
        save()
        return undo
    }

    func undo(_ u: Undo) {
        words[u.id] = u.before
        if u.before == nil, let added = days[u.day]?.added, added > 0 {
            days[u.day]?.added = added - 1
        }
        days[u.day, default: DayLog()].results[u.id] = u.resultBefore
        save()
    }

    /// Knew it: one level up and a longer wait. Missed it: back to seed, due tomorrow.
    func answer(_ id: String, knew: Bool) {
        guard var p = words[id] else { return }
        let now = Date.now
        if knew {
            p.level = min(p.level + 1, 5)
        } else {
            p.level = 0
            p.lapses += 1
        }
        let wait = knew ? Self.intervals[p.level] : 1
        p.due = calendar.date(byAdding: .day, value: wait, to: today)!
        p.reviews += 1
        p.last = now
        words[id] = p
        days[Self.dayKey(now), default: DayLog()].results[id] = knew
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
        words = [:]
        days = [:]
        save()
    }

    // MARK: Saving and backup

    private func save() {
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

    func importData(_ data: Data) throws {
        let file = try Self.decoder.decode(ProgressFile.self, from: data)
        words = file.words
        days = file.days
        save()
    }

    // MARK: Helpers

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
