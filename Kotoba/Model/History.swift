import Foundation

/// How the words have grown, day by day, from the first day until today, for the Progress page.
/// Nothing in here is saved: it is read from the plants and the daily logs in `ProgressStore`.
struct History {
    struct Day: Identifiable, Equatable {
        let date: Date
        /// Words started up to this day.
        var started = 0
        /// Of those, grown to a bud or further on every side that is started, as "Buds & flowers" on the All words page.
        var known = 0
        /// Words of `ids` started on this day by learning them. Words marked as already known aren't counted.
        var pace = 0
        /// Words and kanji of all lists met for the first time.
        var new = 0
        /// Words reviewed and known, and those missed in at least one way.
        var right = 0
        var missed = 0

        var id: Date { date }
    }

    /// The first day with anything on it until today, without gaps. Empty when nothing was ever done.
    private(set) var days: [Day] = []

    /// A file with a wrong date in it doesn't make the page endless.
    private static let longest = 3650

    /// `ids` are the words that `started`, `known` and `pace` are about.
    init(of ids: [String], in progress: ProgressStore, calendar: Calendar = .current) {
        let today = progress.today
        let logs = progress.days.filter { !$0.value.results.isEmpty || !$0.value.sayResults.isEmpty || $0.value.added > 0 || $0.value.practised > 0 }
        let own = ids.filter { progress.isStarted($0) }
        let sides = own.map { id in Way.allCases.compactMap { way in progress.progress(id, way).map { (way: way, side: $0) } } }
        let starts = sides.compactMap { $0.map(\.side.started).min() }
        guard !starts.isEmpty || !logs.isEmpty else { return }

        // Every day until today, with its place by the key of its log.
        let firstKey = (logs.keys + starts.map { ProgressStore.dayKey($0) }).min()!
        var dates = [today]
        while ProgressStore.dayKey(dates.last!) > firstKey, dates.count < Self.longest {
            dates.append(calendar.date(byAdding: .day, value: -dates.count, to: today)!)
        }
        days = dates.reversed().map { Day(date: $0) }
        let place = Dictionary(uniqueKeysWithValues: days.indices.map { (ProgressStore.dayKey(days[$0].date), $0) })
        let last = days.count - 1
        func index(_ date: Date) -> Int { place[ProgressStore.dayKey(date)] ?? (date > today ? last : 0) }

        // The answers of each word in the order they were given.
        var answers: [Way: [String: [(day: Int, knew: Bool)]]] = [:]
        for (key, log) in logs.sorted(by: { $0.key < $1.key }) {
            guard let day = place[key] else { continue }
            for (id, knew) in log.results { answers[.understand, default: [:]][id, default: []].append((day, knew)) }
            for (id, knew) in log.sayResults { answers[.say, default: [:]][id, default: []].append((day, knew)) }
            let missed = Set(log.results.filter { !$0.value }.keys).union(log.sayResults.filter { !$0.value }.keys)
            days[day].new = log.added
            days[day].missed = missed.count
            days[day].right = Set(log.results.keys).union(log.sayResults.keys).count - missed.count
        }

        var started = Array(repeating: 0, count: days.count), known = started
        for (id, sides) in zip(own, sides) {
            started[sides.map { index($0.side.started) }.min()!] += 1
            let grown = sides.map { Self.grown($0.side, started: index($0.side.started), answers[$0.way]?[id] ?? []) }
            if !grown.contains(nil) { known[grown.compactMap { $0 }.max()!] += 1 }
        }
        var (allStarted, allKnown) = (0, 0)
        for i in days.indices {
            allStarted += started[i]
            allKnown += known[i]
            days[i].started = allStarted
            days[i].known = allKnown
            days[i].pace = min(started[i], days[i].new)
        }
    }

    /// The day one side became a bud, nil while it isn't one. Its answers are gone through as `WordProgress.grade` does:
    /// a level for each time it was known, but for the first time after a miss. What the plant has beyond that it had
    /// from the start: that is a word marked as already known.
    private static func grown(_ side: WordProgress, started: Int, _ answers: [(day: Int, knew: Bool)]) -> Int? {
        guard side.level >= WordRecord.grownLevel else { return nil }
        var recovering = false
        var ups: [Int] = []
        for answer in answers {
            if answer.knew, !recovering { ups.append(answer.day) }
            recovering = !answer.knew
        }
        let missing = WordRecord.grownLevel - max(side.level - ups.count, 0)
        return missing <= 0 ? started : ups[missing - 1]
    }

    /// The last `count` days, with empty ones before the first day.
    func recent(_ count: Int, calendar: Calendar = .current) -> [Day] {
        guard let first = days.first else { return [] }
        let tail = Array(days.suffix(count))
        let before = (0..<count - tail.count).map { Day(date: calendar.date(byAdding: .day, value: $0 - (count - tail.count), to: first.date)!) }
        return before + tail
    }
}

/// Where the words arrive at the pace of the last weeks, and whether that is in time for the goal date.
struct Outlook: Equatable {
    /// The pace is that of the last four weeks, days without a new word included.
    static let paceDays = 28

    let total: Int
    let started: Int
    /// New words a day. 0 when there were none.
    let perDay: Double
    /// The day of the last new word, nil without a pace or with nothing left.
    let lastNew: Date?
    /// The goal date, when there is one.
    let goal: Date?
    /// Days between the goal date and `ready`. 0 or less: in time.
    let late: Int?
    /// Less than a week since the first day: too soon to call a missing pace slow.
    private let isYoung: Bool

    /// Learned by then: the last new words get the same three weeks of reviews as with a goal.
    var ready: Date? { lastNew.flatMap { Calendar.current.date(byAdding: .day, value: Goal.reviewDays, to: $0) } }

    enum Status: Equatable {
        case onTrack
        /// Nil when no day can be named.
        case behind(days: Int?)
    }

    /// Nil without a goal date, and before the first word.
    var status: Status? {
        guard goal != nil, started > 0 else { return nil }
        if started >= total { return .onTrack }
        guard let late else { return isYoung ? nil : .behind(days: nil) }
        return late <= 0 ? .onTrack : .behind(days: late)
    }

    init(_ history: History, total: Int, goal: Goal?, calendar: Calendar = .current) {
        self.total = total
        started = history.days.last?.started ?? 0
        isYoung = history.days.count < 7
        self.goal = goal.map { calendar.startOfDay(for: $0.noon) }
        guard let today = history.days.last, started < total else {
            (perDay, lastNew, late) = (0, nil, nil)
            return
        }
        // Until today has its new words it is still to come, so a morning doesn't look slower than the evening before.
        let done = today.pace > 0
        // The days before the first new word don't count. Those were kanji, or words that were known already.
        let window = (done ? history.days : history.days.dropLast()).suffix(Self.paceDays).drop { $0.started == 0 }
        let learned = window.reduce(0) { $0 + $1.pace }
        guard learned > 0 else {
            (perDay, lastNew, late) = (0, nil, nil)
            return
        }
        perDay = Double(learned) / Double(window.count)
        let needed = Int((Double(total - started) / perDay).rounded(.up))
        let end = calendar.date(byAdding: .day, value: done ? needed : needed - 1, to: today.date)!
        lastNew = end
        late = self.goal.map { calendar.dateComponents([.day], from: $0, to: calendar.date(byAdding: .day, value: Goal.reviewDays, to: end)!).day! }
    }
}
