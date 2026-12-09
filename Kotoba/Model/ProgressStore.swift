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

    private let fileURL: URL
    private let calendar = Calendar.current

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("progress.json")
        if let data = try? Data(contentsOf: fileURL), let file = try? Self.decoder.decode(ProgressFile.self, from: data) {
            words = file.words
            days = file.days
        }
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
        return Set(words.filter { $0.value.due <= t }.map(\.key))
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
        guard let data = try? exportData() else { return }
        try? data.write(to: fileURL, options: .atomic)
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
