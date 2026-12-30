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
            days[day].new += log.added
        }

        // Words of other lists and kanji too: the log counts all of them together.
        let words = Set(progress.words.keys).union(progress.say.keys).map { id in
            Plant(id: id, sides: Way.allCases.compactMap { way in
                progress.progress(id, way).map { .init(way: way, now: $0, start: index(ProgressStore.dayKey($0.started)), answers: answers[way]?[id] ?? []) }
            })
        }.sorted { ($0.began, $0.id) < ($1.began, $1.id) }
        var started = Array(repeating: 0, count: days.count), known = started
        /// Answers that were a first meeting and no review.
        var meetings: [Way: [String: Int]] = [:]
        for (word, learned) in zip(words, Self.learned(words, new: days.map(\.new))) {
            let past = learned.map { word.learned(on: $0) } ?? word.marked()
            for (side, start) in zip(word.sides, past.starts) where side.meets(on: start, learned: learned) { meetings[side.way, default: [:]][word.id] = start }
            guard own.contains(word.id) else { continue }
            started[past.start] += 1
            if learned != nil { days[past.start].pace += 1 }
            for (day, change) in past.known { known[day] += change }
        }
        for (key, log) in logs {
            let day = index(key)
            let one = log.results.filter { meetings[.understand]?[$0.key] != day }, other = log.sayResults.filter { meetings[.say]?[$0.key] != day }
            let missed = Set(one.filter { !$0.value }.keys).union(other.filter { !$0.value }.keys)
            days[day].missed += missed.count
            days[day].right += Set(one.keys).union(other.keys).count - missed.count
        }
        var (allStarted, allKnown) = (0, 0)
        for i in days.indices {
            allStarted += started[i]
            allKnown += known[i]
            days[i].started = allStarted
            days[i].known = allKnown
        }
    }

    /// The day each word was learned for the first time, nil for one that was marked as already known. The words come in the
    /// order they were started.
    ///
    /// How many were learned on a day is in its log. Which ones they were isn't saved, and neither is the time zone of a start,
    /// so after a flight it can seem to be on the day before or after. So the words are laid beside the new ones of the
    /// log, both in their order, in the way that fits what became of the plants best.
    private static func learned(_ words: [Plant], new: [Int]) -> [Int?] {
        let slots = new.indices.flatMap { Array(repeating: $0, count: new[$0]) }
        // Where the slots of each day begin.
        var first = [0]
        for count in new { first.append(first.last! + count) }
        // A new word in the log without one of the words: worse than anything else.
        let missing = 10_000_000_000_000, never = Int.max / 2
        let width = slots.count + 1
        // The best way to lay the words so far beside the first `j` slots. 1: marked. 2: learned. 3: the slot is left out.
        var best = (0..<width).map { $0 * missing }
        var steps = [UInt8](repeating: 3, count: (words.count + 1) * width)
        var from = 0
        for (i, word) in words.enumerated() {
            let near = max(word.start - 1, 0)...min(word.start + 1, new.count - 1)
            let marked = word.marked().cost
            let costs = near.map { new[$0] > 0 ? word.learned(on: $0).cost + abs($0 - word.start) : never }
            var next = [Int](repeating: never, count: width)
            // Slots of later days are for later words, and those of earlier days are over.
            for j in from...first[near.upperBound + 1] {
                var (cost, step) = (best[j] < never ? best[j] + marked : never, UInt8(1))
                if j > 0 {
                    if near.contains(slots[j - 1]), best[j - 1] < never {
                        let learned = best[j - 1] + costs[slots[j - 1] - near.lowerBound]
                        if learned < cost { (cost, step) = (learned, 2) }
                    }
                    if next[j - 1] < never, next[j - 1] + missing < cost { (cost, step) = (next[j - 1] + missing, 3) }
                }
                next[j] = cost
                steps[(i + 1) * width + j] = step
            }
            best = next
            from = first[near.lowerBound]
        }
        var out = [Int?](repeating: nil, count: words.count)
        var i = words.count, j = best.indices.min { best[$0] - $0 * missing < best[$1] - $1 * missing } ?? 0
        while i > 0 {
            switch steps[i * width + j] {
            case 1: i -= 1
            case 2: (i, j) = (i - 1, j - 1); out[i] = slots[j]
            default: j -= 1
            }
        }
        return out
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

/// One word as it is today, with everything that is saved about how it came to that. Days are places in `History.days`.
private struct Plant {
    struct Side {
        let way: Way
        let now: WordProgress
        /// By its date, in the time zone of today.
        let start: Int
        let answers: [Answer]

        /// Before practice and review were told apart, the answer of a first meeting was saved like that of a review.
        /// A side that is planted is due the next day, so an answer on the same day is no review. For a side whose own
        /// day isn't sure, there have to be more answers than reviews, too.
        func meets(on day: Int, learned: Int?) -> Bool {
            answers.first?.day == day && (day == learned || answers.count > now.reviews)
        }
    }

    /// What became of it, if it was started in one of the two ways.
    struct Past {
        /// When each side was started, and when it became a bud. Nil while it isn't one.
        var sides: [(start: Int, grown: Int?)] = []
        /// How badly that fits the plant of today.
        var cost = 0

        var starts: [Int] { sides.map(\.start) }
        var start: Int { starts.min()! }

        /// The days on which it became known, and no longer: a side that is started later begins as a seed.
        var known: [(day: Int, change: Int)] {
            var before = false
            return Set(sides.flatMap { [$0.start, $0.grown ?? $0.start] }).sorted().compactMap { day in
                let now = sides.allSatisfy { $0.start > day || $0.grown.map { $0 <= day } == true }
                defer { before = now }
                return now == before ? nil : (day, now ? 1 : -1)
            }
        }
    }

    let id: String
    let sides: [Side]
    let began: Date
    var start: Int { sides.map(\.start).min()! }

    init(id: String, sides: [Side]) {
        self.id = id
        self.sides = sides
        began = sides.map(\.now.started).min()!
    }

    /// A seed on this day.
    func learned(on day: Int) -> Past { past(day, bud: false) }

    /// Marked as already known, and so a bud from the start, on every side there was.
    func marked() -> Past { past(start, bud: true) }

    private func past(_ day: Int, bud: Bool) -> Past {
        var past = Past()
        for side in sides {
            let along = side.start == start
            // Planted together with the word, or later: then a flight can have moved that date for itself.
            let days = along ? [day] : [side.start, side.start - 1, side.start + 1].filter { $0 >= day && $0 <= max(side.start, side.answers.first?.day ?? 0) }
            let ways = days.map { start in
                (start: start, way: Self.way(to: side.now, start, side.answers, bud: bud && abs(side.now.started.timeIntervalSince(began)) < 1))
            }
            let best = ways.min { $0.way.cost + abs($0.start - side.start) < $1.way.cost + abs($1.start - side.start) } ?? (day, Self.way(to: side.now, day, side.answers, bud: false))
            // Reviewed before it was started: that is a start that a flight has moved.
            let start = min(best.start, side.answers.first?.day ?? best.start)
            let grown = side.now.level < WordRecord.grownLevel ? nil : max(best.way.grown ?? side.answers.last?.day ?? start, start)
            past.sides.append((start, grown))
            past.cost += best.way.cost
        }
        return past
    }

    /// The day a bud was reached isn't saved, but every answer is. So the answers are gone through once more with
    /// `WordProgress.grade`. Returns the day they made a bud of it, and how badly the end fits the plant of today:
    /// first by its level and wait, and between equals by how far the answers were from the days they were due.
    private static func way(to now: WordProgress, _ start: Int, _ answers: [Answer], bud: Bool) -> (grown: Int?, cost: Int) {
        var best: (grown: Int?, away: Int, off: Int) = (nil, .max, 0)
        // The first answers may be from before version 3 of the file, when a miss still took a plant back to seed.
        for old in 0...answers.count {
            var p = WordProgress(level: bud ? WordRecord.grownLevel : 0, due: now.due, started: now.started, wait: bud ? 7 : 1)
            var seen = start, due = start + p.wait, off = 0, grown = bud ? start : nil
            var run = 0, top = 0
            for (i, answer) in answers.enumerated() {
                // Late is usual, early isn't.
                off += answer.day < due ? (due - answer.day) * 4 : answer.day - due
                if i < old {
                    p.level = answer.knew ? min(p.level + 1, 5) : 0
                    run = answer.knew ? min(run + 1, 5) : 0
                    top = max(top, run)
                    due = answer.day + (answer.knew ? WordProgress.oldWaits[p.level] : 1)
                } else {
                    p.grade(knew: answer.knew, elapsed: answer.day - seen)
                    due = answer.day + (answer.knew ? p.wait : 1)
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
            // Between equals the new rules.
            let away = abs(p.level - now.level) * 1000 + abs(p.wait - now.wait)
            if away < best.away { best = (grown, away, off) }
            if away == 0 { break }
        }
        return (best.grown, best.away * 1_000_000 + min(best.off, 99_999) * 10)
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
        let window = (done ? history.days : history.days.dropLast()).drop { $0.pace == 0 }.suffix(Self.paceDays)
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

    /// What the picture of the way shows, for words that began on this day.
    struct Picture: Equatable {
        struct Point: Equatable {
            let day: Date
            let words: Int
        }

        /// From the first day until everything there is to see: today, the end of the way and the goal.
        let days: ClosedRange<Date>
        /// On to the last new word, and through the weeks of review after it. Two of these can be on the same day.
        /// Empty when no end can be named.
        let ahead: [Point]
        /// Nil also when the goal was over before the first word.
        let goal: Date?
    }

    func picture(from first: Date, until today: Date, calendar: Calendar = .current) -> Picture {
        let goal = goal.flatMap { $0 >= first ? $0 : nil }
        let week = calendar.date(byAdding: .day, value: 7, to: first)
        var ahead: [Picture.Point] = []
        if let lastNew, let ready { ahead = [.init(day: today, words: started), .init(day: max(lastNew, today), words: total), .init(day: ready, words: total)] }
        return Picture(days: first...[today, ready, goal, week].compactMap { $0 }.max()!, ahead: ahead, goal: goal)
    }
}
