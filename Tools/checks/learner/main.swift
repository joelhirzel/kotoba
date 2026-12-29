import Foundation

// A learner using Today's session, day by day, on the app's own rules (ProgressStore, Goal, Content,
// Session are the app's files, unchanged). Time moves by shifting every saved date one day back
// between days and loading the files again, as the app does at launch.
//
// The learner forgets with time, and each word in each direction is as easy or hard as the dice say.
// How memory works is an assumption, so there are two of them: "curve" (a slow curve, as in FSRS, the
// scheduler of Anki) and "half" (a half-life that grows by a factor of its own for every word).
//
// usage: run <scenario> <days> <seed> <memory>
//   daily    20 words a day, every day
//   more     the same, and "Keep going" once a day
//   weekend  as daily, but the app stays closed two days of seven
//   break    as daily, but closed for the days 60 to 66

let args = CommandLine.arguments
let scenario = args.count > 1 ? args[1] : "daily"
let days = args.count > 2 ? Int(args[2])! : 120
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
var random = Seeded(state: UInt64(args.count > 3 ? Int(args[3])! : 1))
let curve = args.count > 4 ? args[4] == "curve" : true

let fm = FileManager.default
let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
try? fm.createDirectory(at: support, withIntermediateDirectories: true)
let file = support.appendingPathComponent("progress.json")
let sessionFile = support.appendingPathComponent("session.json")
try? fm.removeItem(at: file)
try? fm.removeItem(at: sessionFile)

let content = Content()
let ids = Set(content.wordsByID.keys)
let n5 = content.n5Path
precondition(n5.count == 814, "word data not loaded: \(n5.count)")

func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &random) < p }
func normal() -> Double { (0..<12).reduce(0) { sum, _ in sum + Double.random(in: 0..<1, using: &random) } - 6 }

/// What the learner really remembers of one word in one direction. The app never sees it.
struct Memory {
    var strength: Double
    let hardness: Double
    let growth: Double
    var last: Int

    func recall(_ day: Int) -> Double {
        let t = Double(max(day - last, 0))
        return curve ? pow(1 + 19.0 / 81 * t / strength, -0.5) : pow(0.9, t / strength)
    }

    mutating func answered(_ knew: Bool, _ day: Int, recall r: Double) {
        if curve {
            strength = knew
                ? strength * (1 + exp(1.54575) * (11 - hardness) * pow(strength, -0.1192) * (exp(1.01925 * (1 - min(r, 0.999))) - 1))
                : max(0.5, min(strength, 1.9395 * pow(hardness, -0.11) * (pow(strength + 1, 0.29605) - 1) * exp(2.2698 * (1 - r))))
        } else {
            strength = knew ? strength * (1 + (growth - 1) * min((1 - r) / 0.1, 1.6)) : max(0.7, strength * 0.35)
        }
        last = day
    }
}
var memory: [String: [Way: Memory]] = [:]
/// The first word is one he knows well: how often does the app still ask for it?
let wellKnown = content.learningOrder[0]
func meet(_ id: String, _ day: Int) {
    let known = id == wellKnown || chance(0.08)
    memory[id] = Dictionary(uniqueKeysWithValues: Way.allCases.map { way in
        let start = (known ? 90 : exp(log(2.6) + 0.9 * normal())) * (way == .say ? 0.6 : 1)
        return (way, Memory(strength: start, hardness: known ? 2 : min(max(5.6 + 1.7 * normal(), 1), 10),
                            growth: Double.random(in: 1.7...3.4, using: &random) + (known ? 0.8 : 0), last: day))
    })
}

let iso = ISO8601DateFormatter()
let dayFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = .current; return f }()
func dayBefore(_ key: String) -> String { dayFormat.date(from: key).map { dayFormat.string(from: $0.addingTimeInterval(-86400)) } ?? key }
func shiftBack() {
    if let data = try? Data(contentsOf: file), var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        for track in ["words", "say"] {
            guard var words = root[track] as? [String: [String: Any]] else { continue }
            for (id, var p) in words {
                for key in ["due", "started", "last", "reviewed"] {
                    if let s = p[key] as? String, let d = iso.date(from: s) { p[key] = iso.string(from: d.addingTimeInterval(-86400)) }
                }
                words[id] = p
            }
            root[track] = words
        }
        if let days = root["days"] as? [String: Any] {
            var moved: [String: Any] = [:]
            for (key, log) in days { moved[dayBefore(key)] = log }
            root["days"] = moved
        }
        try! JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]).write(to: file, options: .atomic)
    }
    if let data = try? Data(contentsOf: sessionFile), var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let day = root["day"] as? String {
        root["day"] = dayBefore(day)
        try! JSONSerialization.data(withJSONObject: root).write(to: sessionFile, options: .atomic)
    }
}

var problems: [String] = []
func problem(_ text: String) { problems.append(text) }
var rows: [String] = []
var swipesByDay: [Int] = [], wordsByDay: [Int] = []
var swipesOnKnown = 0, knownDays = 0, allStarted: Int?

for day in 0..<days {
    let store = ProgressStore()
    store.adopt(knownIDs: ids, renamed: content.renamed)
    if store.loadProblem { problem("day \(day): the saved file could not be read") }
    let closed = scenario == "weekend" && (day % 7 == 5 || day % 7 == 6) || scenario == "break" && (60...66).contains(day)
    var swipes = 0
    if !closed {
        let dueAtStart = store.dueIDs
        var session = Session()
        session.prepare(content: content, progress: store, goal: nil, words: 20)
        let new = session.chunks(.fresh).flatMap(\.ids)
        if session.ids.count > 20 { problem("day \(day): \(session.ids.count) words") }
        if session.ids.count < min(dueAtStart.count, 20) { problem("day \(day): places left while words are due") }
        if dueAtStart.count > 20, !new.isEmpty { problem("day \(day): new words while more is due than fits") }
        if new.count > 5 { problem("day \(day): \(new.count) new words") }
        // How well a word is known on a second look the same day.
        var warm: [String: Double] = [:]
        var askedKnown = false
        func ask(_ id: String, _ way: Way, fresh: Bool, counts: Bool) -> Bool {
            swipes += 1
            if id == wellKnown { askedKnown = true }
            let key = id + way.rawValue
            if fresh {
                if memory[id] == nil { meet(id, day) }
                let known = memory[id]![way]!.strength > 40
                let p = warm[key] ?? (known ? 0.985 : 0.72)
                let knew = chance(p)
                warm[key] = min(1 - (1 - p) * 0.5, 0.99)
                store.mark(id, knew: knew, way: way, session: true)
                return knew
            }
            if let p = warm[key] {
                let knew = chance(p)
                warm[key] = min(1 - (1 - p) * 0.55, 0.99)
                store.mark(id, knew: knew, way: way, session: counts)
                return knew
            }
            if memory[id] == nil { meet(id, day) }
            let r = memory[id]![way]!.recall(day)
            if r >= 0.95 { swipesOnKnown += 1 }
            let knew = chance(r)
            let before = store.progress(id, way), other = store.progress(id, .understand)
            let settles = way == .say && store.isDue(id, .understand)
            store.mark(id, knew: knew, way: way, session: true)
            let after = store.progress(id, way)!
            if after.level < before!.level { problem("day \(day): \(id) shrank") }
            if store.isDue(id, way) { problem("day \(day): \(id) is still due after its answer") }
            if !knew, way == .say, store.progress(id, .understand) != other { problem("day \(day): a miss A → あ changed あ → A of \(id)") }
            memory[id]![way]!.answered(knew, day, recall: r)
            if knew, settles {
                // He saw both sides: that helps the other one, as far as he still had it.
                let u = 1 - (1 - memory[id]![.understand]!.recall(day)) * 0.4
                memory[id]![.understand]!.answered(chance(u), day, recall: u)
            }
            warm[key] = knew ? 0.985 : 0.78
            return knew
        }
        func goThrough() {
            var rounds = 0
            while let round = session.next {
                rounds += 1
                if rounds > 100 { problem("day \(day): the session never ends"); break }
                let fresh = round.chunk.kind == .fresh
                var left = round.chunk.ids, goes = 0
                while !left.isEmpty, goes < 12 {
                    goes += 1
                    let missed = left.filter { !ask($0, session.way(of: $0, in: round), fresh: fresh, counts: round.chunk.kind != .all) }
                    left = missed.isEmpty ? [] : (fresh ? round.chunk.ids.shuffled(using: &random) : missed)
                }
                session.finish(round, left.isEmpty ? .clean : .left)
                if rounds % 2 == 0 {
                    // Leaving and coming back: the same words, the same place.
                    let again = Session()
                    again.prepare(content: content, progress: store, goal: nil, words: 20)
                    if again.chunks != session.chunks || again.ends != session.ends { problem("day \(day): the session changed after leaving it") }
                    session = again
                }
            }
        }
        goThrough()
        if scenario == "more" {
            let had = session.ids.count
            let got = session.addMore(content: content, progress: store, goal: nil)
            if got > 10 || session.ids.count != had + got || Set(session.ids).count != session.ids.count { problem("day \(day): keep going added \(got)") }
            goThrough()
        }
        for id in session.ids where store.level(id, .understand) == nil || store.level(id, .say) == nil { problem("day \(day): \(id) has only one side") }
        if askedKnown { knownDays += 1 }
        swipesByDay.append(swipes)
        wordsByDay.append(session.ids.count)
    }
    let started = n5.filter { store.isStarted($0) }
    if started.count == n5.count, allStarted == nil { allStarted = day }
    if day % 30 == 29 || day == days - 1 || scenario == "break" && day == 67 {
        let recall = memory.values.reduce(0) { $0 + ($1[.understand]!.recall(day + 1) + $1[.say]!.recall(day + 1)) / 2 }
        let flowers = started.filter { (store.topLevel($0) ?? 0) >= 4 }.count
        rows.append(String(format: "%4d  %5d  %6d  %5d  %7d  %6.0f  %7d", day + 1, wordsByDay.last ?? 0, swipes, store.dueIDs.count, memory.count, recall, flowers))
    }
    store.flush()
    shiftBack()
}
print("scenario \(scenario), memory \(curve ? "curve" : "half")")
print(" day  words  swipes  waits  started  recall  flowers")
rows.forEach { print($0) }
let average = swipesByDay.reduce(0, +) / max(swipesByDay.count, 1)
print("Swipes a day: \(average), at most \(swipesByDay.max() ?? 0). Words a day: at most \(wordsByDay.max() ?? 0). Reviews of words he was sure of: \(swipesOnKnown * 100 / max(swipesByDay.reduce(0, +), 1))%. A word he knows well came up on \(knownDays) days. All N5 words started: \(allStarted.map { "day \($0 + 1)" } ?? "not yet")")
print(problems.isEmpty ? "no problems found" : "PROBLEMS (\(problems.count)): " + problems.prefix(6).joined(separator: " | "))
exit(problems.isEmpty ? 0 : 1)
