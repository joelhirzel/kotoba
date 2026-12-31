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

    /// `ids` are the words that `started`, `known` and `pace` are about. `renamed` has the old ids of corrected words
    /// (`ProgressStore.adopt`): the plant has the new one, and the answers from before have the old one.
    init(of ids: [String], in progress: ProgressStore, renamed: [String: String] = [:], calendar: Calendar = .current) {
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

        /// The answers of a day by the ids the plants have now.
        func current(_ results: [String: Bool], _ way: Way) -> [String: Bool] {
            guard !renamed.isEmpty else { return results }
            var out = results
            for (old, knew) in results where progress.progress(old, way) == nil {
                guard let new = renamed[old], progress.progress(new, way) != nil else { continue }
                out[old] = nil
                if results[new] == nil { out[new] = knew }
            }
            return out
        }
        let results = logs.sorted { $0.key < $1.key }.map { (key: $0.key, day: index($0.key), sides: [Way.understand: current($0.value.results, .understand), .say: current($0.value.sayResults, .say)]) }
        // The answers of each word in the order they were given.
        var answers: [Way: [String: [Answer]]] = [:]
        for log in results {
            for (way, side) in log.sides {
                for (id, knew) in side { answers[way, default: [:]][id, default: []].append(Answer(key: log.key, day: log.day, knew: knew)) }
            }
        }
        for (key, log) in logs { days[index(key)].new += log.added }

        // Words of other lists and kanji too: the log counts all of them together.
        var words = Set(progress.words.keys).union(progress.say.keys).map { id in
            Plant(id: id, sides: Way.allCases.compactMap { way in
                progress.progress(id, way).map { .init(way: way, now: $0, start: index(ProgressStore.dayKey($0.started)), answers: answers[way]?[id] ?? []) }
            })
        }.sorted { ($0.began, $0.id) < ($1.began, $1.id) }
        // Only the first versions saved meetings that way, so in doubt there is none after the last one that is certain.
        let lastMeeting = words.flatMap(\.sides).filter(\.begins).map { $0.answers[0].day }.max() ?? -1
        for i in words.indices { words[i].noMeetings(after: lastMeeting) }
        let change = Self.newRules(words, days: days.count)
        for i in words.indices { words[i].change = change }

        var started = Array(repeating: 0, count: days.count), known = started
        /// The logs with a first meeting among their answers, which is no review.
        var meetings: [Way: [String: String]] = [:]
        for (word, learned) in zip(words, Self.learned(words, new: days.map(\.new))) {
            let past = learned.map { word.learned(on: $0) } ?? word.marked()
            for (side, way) in zip(word.sides, past.sides) where side.isMeeting(on: way.start) { meetings[side.way, default: [:]][word.id] = side.answers[0].key }
            guard own.contains(word.id) else { continue }
            started[past.start] += 1
            if learned != nil { days[past.start].pace += 1 }
            for (day, change) in past.known { known[day] += change }
        }
        for log in results {
            let reviews = log.sides.map { way, side in side.filter { meetings[way]?[$0.key] != log.key } }
            let missed = Set(reviews.flatMap { $0.filter { !$0.value }.keys })
            days[log.day].missed += missed.count
            days[log.day].right += Set(reviews.flatMap(\.keys)).count - missed.count
        }
        var (allStarted, allKnown) = (0, 0)
        for i in days.indices {
            allStarted += started[i]
            allKnown += known[i]
            days[i].started = allStarted
            days[i].known = allKnown
        }
    }

    /// The day the app began with the rules of version 3, 0 when there are only answers by those. Until then a miss took a plant back
    /// to seed. That day isn't saved, but it is the same for all words, so it is the one that fits the plants of today best.
    private static func newRules(_ words: [Plant], days: Int) -> Int {
        var total = Array(repeating: 0, count: days + 1)
        for side in words.flatMap(\.sides) where !side.answers.isEmpty {
            // The start can be a day off, as everywhere here.
            let costs = (0...side.answers.count).map { old in
                (-1...1).flatMap { off in [false, true].map { side.way(from: side.start + off, bud: $0, old: old).cost + abs(off) * Plant.moved } }.min()!
            }
            // On the day itself there can be answers from before and after.
            for day in total.indices { total[day] += side.old(until: day).map { costs[$0] }.min()! }
        }
        return total.indices.min { total[$0] < total[$1] } ?? 0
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
            let costs = near.map { new[$0] > 0 ? word.learned(on: $0).cost + abs($0 - word.start) * Plant.moved : never }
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
    /// Of its log.
    let key: String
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
        /// More days with an answer than reviews: before practice and review were told apart, the answer of a first meeting was
        /// saved like that of a review.
        let begins: Bool
        /// The same can't be ruled out, because a later day may have had several misses, and each counted as a review then.
        fileprivate var mayBegin: Bool

        init(way: Way, now: WordProgress, start: Int, answers: [Answer]) {
            (self.way, self.now, self.start, self.answers) = (way, now, start, answers)
            let misses = answers.filter { !$0.knew }.count
            begins = answers.count > now.reviews
            // Every miss but that of a first meeting is a lapse.
            mayBegin = answers.first.map { $0.knew ? misses > 0 : misses > max(now.lapses, 1) } ?? false
        }

        /// Whether the first answer is that of the first meeting, for a side that was started on this day.
        func isMeeting(on day: Int) -> Bool { begins || (mayBegin && answers[0].day == day) }

        /// How many answers were given by the old rules, when the new ones came on this day.
        func old(until day: Int) -> [Int] {
            guard day > 0 else { return [0] }
            let before = answers.prefix { $0.day < day }.count
            return Array(before...(before + answers.dropFirst(before).prefix { $0.day == day }.count))
        }

        /// Goes through the answers once more, the first `old` of them by the rules from before version 3 and the others with
        /// `WordProgress.grade`. Returns when it became a bud, or was none any more, and how badly the end fits the plant of
        /// today: first by its level and wait, and between equals by how far the answers were from the days they were due.
        func way(from start: Int, bud: Bool, old: Int) -> (buds: [Bud], cost: Int) {
            var p = WordProgress(level: bud ? WordRecord.grownLevel : 0, due: now.due, started: now.started, wait: bud ? 7 : 1)
            var buds = bud ? [Bud(day: start, isBud: true)] : []
            var seen = start, due = start + p.wait, off = 0
            var run = 0, top = 0
            for (i, answer) in answers.enumerated() {
                // Late is usual, early isn't.
                if i > 0 || !isMeeting(on: start) { off += answer.day < due ? (due - answer.day) * 4 : answer.day - due }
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
                // What a miss took by the old rules came back with version 3, as far as answers had earned it.
                let isBud = (i < old ? max(p.level, top) : p.level) >= WordRecord.grownLevel
                if isBud != (buds.last?.isBud ?? false) { buds.append(Bud(day: seen, isBud: isBud)) }
                // As the file was brought up to date (`ProgressFile.upgrade`).
                if i == old - 1 {
                    p.wait = WordProgress.oldWaits[p.level]
                    if top > p.level {
                        p.recovering = p.level == 0 && !answer.knew
                        p.wait = max(p.wait, (WordProgress.oldWaits[top] + 1) / 2)
                        p.level = top
                    }
                }
            }
            let away = abs(p.level - now.level) * 1000 + abs(p.wait - now.wait) + (p.recovering == now.recovering ? 0 : 1)
            // Whatever came out, today it is what it is.
            let isBud = now.level >= WordRecord.grownLevel
            if isBud != (buds.last?.isBud ?? false) {
                if isBud {
                    buds.append(Bud(day: seen, isBud: true))
                } else if let miss = answers.last(where: { !$0.knew }) {
                    buds = buds.filter { $0.day < miss.day } + [Bud(day: miss.day, isBud: false)]
                } else {
                    buds = []
                }
            }
            return (buds, away * 1_000_000 + min(off, 99_999) * 10 + (begins && answers[0].day != start ? Side.unlikely : 0))
        }

        /// Worse than a plant that doesn't fit, but better than a new word in the log that is none of the words.
        static let unlikely = 10_000_000_000
    }

    /// The day from which a side is a bud or further, or none any more.
    struct Bud {
        let day: Int
        let isBud: Bool
    }

    /// What became of it, if it was started in one of the two ways.
    struct Past {
        var sides: [(start: Int, buds: [Bud])] = []
        /// How badly that fits the plant of today.
        var cost = 0

        var start: Int { sides.map(\.start).min()! }

        /// The days on which it became known, and no longer: a side that is started later begins as a seed.
        var known: [(day: Int, change: Int)] {
            var before = false
            return Set(sides.flatMap { [$0.start] + $0.buds.map(\.day) }).sorted().compactMap { day in
                let now = sides.allSatisfy { $0.start > day || $0.buds.last { $0.day <= day }?.isBud == true }
                defer { before = now }
                return now == before ? nil : (day, now ? 1 : -1)
            }
        }
    }

    /// A start on another day than its date says. Less likely than a review that came a day late, but likelier than one that came
    /// a day early.
    static let moved = 20

    let id: String
    private(set) var sides: [Side]
    let began: Date
    /// The day the rules of version 3 came (`History.newRules`).
    var change = 0
    var start: Int { sides.map(\.start).min()! }

    init(id: String, sides: [Side]) {
        self.id = id
        self.sides = sides
        began = sides.map(\.now.started).min()!
    }

    mutating func noMeetings(after day: Int) {
        for i in sides.indices where sides[i].mayBegin && sides[i].answers[0].day > day { sides[i].mayBegin = false }
    }

    /// A seed on this day.
    func learned(on day: Int) -> Past { past(day, bud: false) }

    /// Marked as already known, and so a bud from the start, on every side there was. Such a word was never met.
    func marked() -> Past {
        var past = past(start, bud: true)
        if sides.contains(where: \.begins) { past.cost += Side.unlikely }
        return past
    }

    private func past(_ day: Int, bud: Bool) -> Past {
        var past = Past()
        for side in sides {
            // Planted together with the word, or later: then a flight can have moved that date for itself.
            let days = side.start == start ? [day] : [side.start, side.start - 1, side.start + 1].filter { $0 >= day && $0 <= max(side.start, side.answers.first?.day ?? 0) }
            let bud = bud && abs(side.now.started.timeIntervalSince(began)) < 1
            let ways = (days.isEmpty ? [day] : days).flatMap { start in
                side.old(until: change).map { old in
                    let way = side.way(from: start, bud: bud, old: old)
                    return (start: start, buds: way.buds, cost: way.cost + abs(start - side.start) * Self.moved)
                }
            }
            let best = ways.min { $0.cost < $1.cost }!
            // Reviewed before it was started: that is a start that a flight has moved.
            past.sides.append((min(best.start, side.answers.first?.day ?? best.start), best.buds))
            past.cost += best.cost
        }
        return past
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
