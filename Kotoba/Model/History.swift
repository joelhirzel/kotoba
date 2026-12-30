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
        let own = Set(ids.filter { progress.isStarted($0) })
        let starts = own.flatMap { id in Way.allCases.compactMap { progress.progress(id, $0)?.started } }
        guard !starts.isEmpty || !logs.isEmpty else { return }

        // Every day until today, with its place by the key of its log.
        let firstKey = (logs.keys + starts.map { ProgressStore.dayKey($0) }).min()!
        var dates = [today]
        while ProgressStore.dayKey(dates.last!) > firstKey, dates.count < Self.longest {
            dates.append(calendar.date(byAdding: .day, value: -dates.count, to: today)!)
        }
        days = dates.reversed().map { Day(date: $0) }
        let place = Dictionary(uniqueKeysWithValues: days.indices.map { (ProgressStore.dayKey(days[$0].date), $0) })
        let last = days.count - 1, lastKey = ProgressStore.dayKey(today)
        // After a flight to the west a day can have a log and not have come here yet: it is today.
        func index(_ key: String) -> Int { place[key] ?? (key > lastKey ? last : 0) }

        // The answers of each word in the order they were given.
        var answers: [Way: [String: [Answer]]] = [:]
        for (key, log) in logs.sorted(by: { $0.key < $1.key }) {
            let day = index(key)
            for (id, knew) in log.results { answers[.understand, default: [:]][id, default: []].append(Answer(day: day, knew: knew)) }
            for (id, knew) in log.sayResults { answers[.say, default: [:]][id, default: []].append(Answer(day: day, knew: knew)) }
            let missed = Set(log.results.filter { !$0.value }.keys).union(log.sayResults.filter { !$0.value }.keys)
            days[day].new += log.added
            days[day].missed += missed.count
            days[day].right += Set(log.results.keys).union(log.sayResults.keys).count - missed.count
        }

        // Words of other lists and kanji too: the log counts all of them together.
        var past: [String: Past] = [:]
        for id in Set(progress.words.keys).union(progress.say.keys) {
            past[id] = Past(Way.allCases.compactMap { way in
                progress.progress(id, way).map { ($0, index(ProgressStore.dayKey($0.started)), answers[way]?[id] ?? []) }
            })
        }
        let learned = past.filter { !$0.value.marked }.keys
            .map { id in (id: id, began: Way.allCases.compactMap { progress.progress(id, $0)?.started }.min()!) }
            .sorted { ($0.began, $0.id) < ($1.began, $1.id) }
        for (id, day) in zip(learned.map(\.id), Self.settle(learned.map { past[$0.id]!.start }, by: days.map(\.new))) { past[id]!.move(to: day) }

        var started = Array(repeating: 0, count: days.count), known = started
        for id in own {
            guard let past = past[id] else { continue }
            started[past.start] += 1
            if !past.marked { days[past.start].pace += 1 }
            for (day, change) in past.known { known[day] += change }
        }
        var (allStarted, allKnown) = (0, 0)
        for i in days.indices {
            allStarted += started[i]
            allKnown += known[i]
            days[i].started = allStarted
            days[i].known = allKnown
        }
    }

    /// The days the learned words were started on, in their order. A start is saved as a moment, and after a flight that moment
    /// can fall on the day before or after. The log has the day as it was: how many words were new. So when the two don't
    /// agree, the words go to the days that have room for them, at most one day away.
    private static func settle(_ starts: [Int], by new: [Int]) -> [Int] {
        var room = new
        for day in starts { room[day] -= 1 }
        guard room.contains(where: { $0 < 0 }) else { return starts }
        room = new
        return starts.map { start in
            guard let day = (max(start - 1, 0)...min(start + 1, new.count - 1)).first(where: { room[$0] > 0 }) else { return start }
            room[day] -= 1
            return day
        }
    }

    /// The last `count` days, with empty ones before the first day.
    func recent(_ count: Int, calendar: Calendar = .current) -> [Day] {
        guard let first = days.first else { return [] }
        let tail = Array(days.suffix(count))
        let before = (0..<count - tail.count).map { Day(date: calendar.date(byAdding: .day, value: $0 - (count - tail.count), to: first.date)!) }
        return before + tail
    }
}

private struct Answer {
    let day: Int
    let knew: Bool
}

/// What became of one word, with days as places in `History.days`.
private struct Past {
    /// It was marked as already known, and so a bud from the start.
    let marked: Bool
    /// When each side was started, and when it became a bud. Nil while it isn't one.
    private var sides: [(start: Int, grown: Int?)]

    var start: Int { sides.map(\.start).min()! }

    /// The day a bud was reached isn't saved, but every answer is. So the answers are gone through once more with
    /// `WordProgress.grade`, once from a seed and once from a bud, and what ends where the plant is now is what happened.
    init(_ sides: [(now: WordProgress, start: Int, answers: [Answer])]) {
        let (seed, bud) = (sides.map { Self.way(to: $0.now, $0.start, $0.answers, bud: false) }, sides.map { Self.way(to: $0.now, $0.start, $0.answers, bud: true) })
        marked = bud.reduce(0) { $0 + $1.away } < seed.reduce(0) { $0 + $1.away }
        self.sides = zip(sides, marked ? bud : seed).map { side, way in
            // Reviewed before it was started: that is a start that a flight has moved.
            let start = min(side.start, side.answers.first?.day ?? side.start)
            guard side.now.level >= WordRecord.grownLevel else { return (start, nil) }
            return (start, max(way.grown ?? side.answers.last?.day ?? start, start))
        }
    }

    /// The word was started on another day than its date says.
    mutating func move(to day: Int) {
        let start = start
        for i in sides.indices where sides[i].start == start {
            // Not after its first bud.
            sides[i].start = min(day, sides[i].grown ?? day)
        }
    }

    /// The days on which it became known, and no longer: a side that is started later begins as a seed.
    var known: [(day: Int, change: Int)] {
        var before = false
        return Set(sides.flatMap { [$0.start, $0.grown ?? $0.start] }).sorted().compactMap { day in
            let now = sides.allSatisfy { $0.start > day || $0.grown.map { $0 <= day } == true }
            defer { before = now }
            return now == before ? nil : (day, now ? 1 : -1)
        }
    }

    /// The day the answers made a bud of it, and how far from the plant of today they end.
    private static func way(to now: WordProgress, _ start: Int, _ answers: [Answer], bud: Bool) -> (grown: Int?, away: Int) {
        var best: (grown: Int?, away: Int) = (nil, .max)
        // The first answers may be from before version 3 of the file, when a miss still took a plant back to seed.
        for old in 0...answers.count {
            var p = WordProgress(level: bud ? WordRecord.grownLevel : 0, due: now.due, started: now.started, wait: bud ? 7 : 1)
            var seen = start, grown = bud ? start : nil
            var run = 0, top = 0
            for (i, answer) in answers.enumerated() {
                if i < old {
                    p.level = answer.knew ? min(p.level + 1, 5) : 0
                    run = answer.knew ? min(run + 1, 5) : 0
                    top = max(top, run)
                } else {
                    p.grade(knew: answer.knew, elapsed: answer.day - seen)
                }
                seen = answer.day
                if grown == nil, p.level >= WordRecord.grownLevel { grown = seen }
                // As the file was brought up to date (`ProgressFile.upgrade`).
                if i == old - 1 {
                    p.wait = WordProgress.oldWaits[p.level]
                    if top > p.level {
                        p.recovering = p.level == 0
                        p.wait = max(p.wait, (WordProgress.oldWaits[top] + 1) / 2)
                        p.level = top
                    }
                }
            }
            // The level counts most, then the wait. Between equals the new rules.
            let away = (abs(p.level - now.level) * 1000 + abs(p.wait - now.wait)) * 100 + min(old, 99)
            if away < best.away { best = (grown, away) }
            if away < 100 { break }
        }
        return best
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
    /// The day of the last new word: at this pace, or the day it was once every word is started. Nil without a pace, and when
    /// the reviews after it are over too.
    let lastNew: Date?
    /// The goal date, when there is one.
    let goal: Date?
    /// Days between the goal date and `ready`. 0 or less: in time.
    var late: Int? {
        guard let goal, let ready else { return nil }
        return Calendar.current.dateComponents([.day], from: goal, to: ready).day
    }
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
        guard let late else {
            if started >= total { return .onTrack }
            return isYoung ? nil : .behind(days: nil)
        }
        return late <= 0 ? .onTrack : .behind(days: late)
    }

    init(_ history: History, total: Int, goal: Goal?, calendar: Calendar = .current) {
        self.total = total
        started = history.days.last?.started ?? 0
        isYoung = history.days.count < 7
        self.goal = goal.map { calendar.startOfDay(for: $0.noon) }
        guard let today = history.days.last, started < total else {
            perDay = 0
            // The last words were only just started: they still get their reviews.
            lastNew = history.days.suffix(Goal.reviewDays).last { $0.pace > 0 }?.date
            return
        }
        // Until today has its new words it is still to come, so a morning doesn't look slower than the evening before.
        let done = today.pace > 0
        // The days before the first new word don't count. Those were kanji, or words that were known already.
        let window = (done ? history.days : history.days.dropLast()).suffix(Self.paceDays).drop { $0.started == 0 }
        let learned = window.reduce(0) { $0 + $1.pace }
        guard learned > 0 else {
            (perDay, lastNew) = (0, nil)
            return
        }
        perDay = Double(learned) / Double(window.count)
        // In whole numbers: divided by `perDay`, a day more could come out.
        let needed = ((total - started) * window.count + learned - 1) / learned
        lastNew = calendar.date(byAdding: .day, value: done ? needed : needed - 1, to: today.date)
    }
}
