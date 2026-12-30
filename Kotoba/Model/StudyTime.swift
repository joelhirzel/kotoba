import Foundation
import Observation

/// How long he has studied, day by day: on the pages with words, and listening.
///
/// It is kept in `study.json`, beside the progress and not in it. Without that file only the time is lost,
/// and a backup doesn't carry it.
@Observable
final class StudyTime {
    nonisolated struct Day: Codable, Equatable, Sendable {
        /// Seconds in the session, in a list or on the All words page.
        var words = 0.0
        /// Seconds of listening, but for falling asleep to it.
        var listening = 0.0

        var total: Double { words + listening }

        init() {}

        // As in `progress.json`: every field is optional when reading, so a file of an older or newer version still opens.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            words = try c.decodeIfPresent(Double.self, forKey: .words) ?? 0
            listening = try c.decodeIfPresent(Double.self, forKey: .listening) ?? 0
        }
    }

    private(set) var days: [String: Day] = [:]

    /// Longer than this without an answer or a new word in the ear, and nobody is counted as studying. So a phone that is
    /// put down with a list open doesn't add an hour.
    static let longestPause = 120.0
    /// The file is written this often while he studies, and whenever he stops.
    private static let saveEvery = 30.0

    @ObservationIgnored private var onWords = false
    @ObservationIgnored private var isListening = false
    /// The last answer, or when the page was opened. And the last word in the ear.
    @ObservationIgnored private var seen = Date.distantPast
    @ObservationIgnored private var heard = Date.distantPast
    /// Up to here the time is counted. Nil while he does neither.
    @ObservationIgnored private var counted: Date?
    @ObservationIgnored private var saved = Date.distantPast
    @ObservationIgnored private let fileURL: URL
    /// The file is written here, one save after the other, so an answer never waits for it.
    @ObservationIgnored private let writer = DispatchQueue(label: "kotoba.study", qos: .utility)

    init() {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("study.json")
        if let data = try? Data(contentsOf: fileURL), let days = try? JSONDecoder().decode([String: Day].self, from: data) { self.days = days }
    }

    /// A page with words is open in front of him, or no longer.
    func words(_ on: Bool, now: Date = .now) {
        count(until: now)
        onWords = on
        seen = now
        goOn(from: now)
    }

    /// Something plays, or no longer. Called for each word that is played, too.
    func listening(_ on: Bool, now: Date = .now) {
        count(until: now)
        isListening = on
        heard = now
        goOn(from: now)
    }

    /// A sign that he is still there: an answer.
    func stillHere(now: Date = .now) {
        count(until: now)
        seen = now
        goOn(from: now)
    }

    /// What an answer leaves behind, to notice one wherever it is given.
    struct Trace: Equatable {
        var day: String
        var log: DayLog
        /// How many sides are started. A word marked as already known isn't in the log.
        var sides: Int

        init(_ progress: ProgressStore) {
            day = ProgressStore.dayKey(progress.today)
            log = progress.todayLog
            sides = progress.words.count + progress.say.count
        }

        /// False when it only became a new day, with nothing in it yet.
        func isAnswer(after old: Trace) -> Bool {
            sides != old.sides || (day == old.day ? log != old.log : log != DayLog())
        }
    }

    /// Everything up to now is in the file when this returns, also while something goes on playing. Called when the app leaves
    /// the screen.
    func flush(now: Date = .now) {
        count(until: now)
        if counted != nil { counted = now }
        save(now)
        writer.sync {}
    }

    /// In a list the time is that of the words, whatever plays beside it. When he has stopped answering, he may still listen.
    private func count(until now: Date) {
        guard var from = counted else { return }
        if onWords { from = add(from, min(now, seen.addingTimeInterval(Self.longestPause)), to: \.words) }
        if isListening { _ = add(from, min(now, heard.addingTimeInterval(Self.longestPause)), to: \.listening) }
    }

    /// Adds the time between two moments, to each day its part. Returns where it got to.
    private func add(_ from: Date, _ end: Date, to part: WritableKeyPath<Day, Double>) -> Date {
        var from = from
        while from < end {
            let calendar = Calendar.current
            let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: from))!
            let next = min(end, midnight)
            days[ProgressStore.dayKey(from), default: Day()][keyPath: part] += next.timeIntervalSince(from)
            from = next
        }
        return from
    }

    private func goOn(from now: Date) {
        let studying = onWords || isListening
        let stopped = counted != nil && !studying
        counted = studying ? now : nil
        if stopped || now.timeIntervalSince(saved) >= Self.saveEvery { save(now) }
    }

    private func save(_ now: Date) {
        guard !days.isEmpty else { return }
        saved = now
        writer.async { [days, fileURL] in
            guard let data = try? JSONEncoder().encode(days) else { return }
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
