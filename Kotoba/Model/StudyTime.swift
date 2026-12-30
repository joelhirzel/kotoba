import Foundation
import Observation

/// How long he has studied, day by day: on the pages with words, and listening.
///
/// It is kept in `study.json`, beside the progress and not in it. Without that file only the time is lost,
/// and a backup doesn't carry it.
@Observable
final class StudyTime {
    struct Day: Codable, Equatable {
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
    /// Up to here the time is counted.
    @ObservationIgnored private var counted: Date?
    @ObservationIgnored private var saved = Date.distantPast
    @ObservationIgnored private let fileURL: URL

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
        goOn(from: now)
    }

    /// Something plays, or no longer. Called for each word that is played, too.
    func listening(_ on: Bool, now: Date = .now) {
        // In a list the time is that of the words, whatever plays beside it.
        count(until: now)
        isListening = on
        goOn(from: now)
    }

    /// A sign that he is still there: an answer.
    func stillHere(now: Date = .now) {
        count(until: now)
        goOn(from: now)
    }

    private func count(until now: Date) {
        guard let counted, onWords || isListening else { return }
        let seconds = min(max(now.timeIntervalSince(counted), 0), Self.longestPause)
        guard seconds > 0 else { return }
        var day = days[ProgressStore.dayKey(now)] ?? Day()
        if onWords { day.words += seconds } else { day.listening += seconds }
        days[ProgressStore.dayKey(now)] = day
    }

    private func goOn(from now: Date) {
        let studying = onWords || isListening
        let stopped = counted != nil && !studying
        counted = studying ? now : nil
        guard stopped || now.timeIntervalSince(saved) >= Self.saveEvery else { return }
        saved = now
        guard !days.isEmpty, let data = try? JSONEncoder().encode(days) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
