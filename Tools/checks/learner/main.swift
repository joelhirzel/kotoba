import Foundation

// A learner using Today's session, day by day, on the app's own rules (ProgressStore, Goal, Content,
// Session are the app's files, unchanged). Time moves by shifting every saved date one day back
// between days and loading the files again, as the app does at launch.
//
// usage: sim <scenario> <daysToGoal> <seed>
//   fresh    starts from nothing, does the whole session every day
//   legacy   first 14 days the old way (lists あ → A only, one review a day), then sessions
//   weekend  as fresh, but the app stays closed two days of seven
//   nogoal   as fresh, without a goal date (ten new words a day)

let args = CommandLine.arguments
let scenario = args.count > 1 ? args[1] : "fresh"
let daysToGoal = args.count > 2 ? Int(args[2])! : 100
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
/// How well the learner remembers: "shaky" or "sure". Both are assumptions.
let sure = args.count > 4 && args[4] == "sure"

let fm = FileManager.default
let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
try? fm.createDirectory(at: support, withIntermediateDirectories: true)
let file = support.appendingPathComponent("progress.json")
let sessionFile = support.appendingPathComponent("session.json")
try? fm.removeItem(at: file)
try? fm.removeItem(at: sessionFile)

let content = Content()
let known = Set(content.wordsByID.keys)
let n5 = content.n5Path
precondition(n5.count == 814, "word data not loaded: \(n5.count)")

// The learner: an assumption, not data.
func isHard(_ id: String) -> Bool { id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 1000 } < 200 }
func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &random) < p }
/// Asked before the word was seen that day.
func cold(_ id: String, _ way: Way, level: Int) -> Bool {
    var p = way == .understand ? (sure ? 0.94 : 0.90) : (sure ? 0.87 : 0.80)
    if isHard(id) { p -= sure ? 0.20 : 0.28 }
    p += 0.02 * Double(level)
    return chance(min(p, 0.98))
}
/// Asked after the word was seen that day: `seen` times so far.
func warm(_ id: String, _ way: Way, seen: Int, new: Bool) -> Bool {
    var p = way == .understand ? (sure ? 0.98 : 0.93) : (sure ? 0.93 : 0.82)
    if new { p -= sure ? 0.08 : 0.12 }
    if isHard(id) { p -= sure ? 0.08 : 0.15 }
    p += 0.04 * Double(seen - 1)
    return chance(min(p, 0.995))
}

let iso = ISO8601DateFormatter()
let dayFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = .current; return f }()
func dayBefore(_ key: String) -> String { dayFormat.date(from: key).map { dayFormat.string(from: $0.addingTimeInterval(-86400)) } ?? key }
func shiftBack() {
    if let data = try? Data(contentsOf: file), var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        for track in ["words", "say"] {
            guard var words = root[track] as? [String: [String: Any]] else { continue }
            for (id, var p) in words {
                for key in ["due", "started", "last"] {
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
var totals = (swipes: 0, firstU: 0, firstS: 0, movedU: 0, movedS: 0, rounds: 0, passes: 0, left: 0, days: 0, worstSwipes: 0, worstDay: 0, worstWords: 0)
var predicted: Int?
var predictionRight = 0, predictionDays = 0
var seenToday: [String: Int] = [:]
var goalNoon = Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(daysToGoal) * 86400 + 12 * 3600)
let legacyDays = scenario == "legacy" ? 14 : 0

for day in 0...daysToGoal {
    let store = ProgressStore()
    store.adopt(knownIDs: known, renamed: content.renamed)
    if store.loadProblem { problem("day \(day): the saved file could not be read") }
    let goal = scenario == "nogoal" ? nil : Goal(on: true, noon: goalNoon.timeIntervalSinceReferenceDate, scope: "n5")
    let plan = goal?.plan(for: n5, in: store)
    let rest = scenario == "weekend" && (day % 7 == 5 || day % 7 == 6)
    seenToday = [:]
    var swipes = 0, reviewWords = 0, newWords = 0, movedU = 0, movedS = 0, passesToday = 0, roundsToday = 0

    if day < legacyDays {
        // The old way: review every due word once あ → A, then practise the next ten in a list, Japanese shown.
        for id in content.inListOrder(store.dueIDs) {
            store.mark(id, knew: cold(id, .understand, level: store.level(id, .understand) ?? 0), way: .understand, review: true)
        }
        for id in content.learningOrder.filter({ !store.isStarted($0) }).prefix(10) {
            store.mark(id, knew: true, way: .understand)
        }
    } else if !rest {
        totals.days += 1
        var session = Session()
        session.prepare(content: content, progress: store, goal: goal)
        let dueAtStart = store.dueIDs
        reviewWords = session.words(.review)
        newWords = session.words(.fresh)
        if let p = predicted {
            predictionDays += 1
            if p == reviewWords { predictionRight += 1 } else if predictionDays - predictionRight <= 3 { problem("day \(day): yesterday said \(p) words for today, the session has \(reviewWords) to review") }
        }
        if Set(session.chunks(.review).flatMap(\.ids)) != dueAtStart { problem("day \(day): the review chunks are not exactly the due words") }
        if let plan, newWords != plan.perDay - plan.newToday, day >= legacyDays { problem("day \(day): \(newWords) new words in the session, the pace asks for \(plan.perDay)") }
        let all = session.chunks.flatMap(\.ids)
        if Set(all).count != all.count { problem("day \(day): a word is in two chunks") }
        if let big = session.chunks.first(where: { $0.ids.count > 10 || $0.ids.isEmpty }) { problem("day \(day): chunk \(big.id) has \(big.ids.count) words") }

        var guardCount = 0
        while let round = session.next {
            guardCount += 1
            if guardCount > 500 { problem("day \(day): the session never ends"); break }
            let chunk = round.chunk
            var clean = false
            var pass = 0
            while !clean && pass < 12 {
                pass += 1
                let order = pass == 1 && round.isFirst ? chunk.ids : chunk.ids.shuffled(using: &random)
                var missed = 0
                for id in order {
                    let seen = seenToday[id] ?? 0
                    let wasDue = store.isDue(id, round.way)
                    let before = store.level(id, round.way)
                    let dueBefore = store.progress(id, round.way)?.due
                    let new = !store.isStarted(id) || store.isNewToday(id)
                    let knew = seen == 0 && !new ? cold(id, round.way, level: before ?? 0) : warm(id, round.way, seen: max(seen, 1), new: new)
                    store.mark(id, knew: knew, way: round.way, review: true, session: true)
                    seenToday[id] = seen + 1
                    swipes += 1
                    if !knew { missed += 1 }
                    let after = store.level(id, round.way)
                    if wasDue {
                        if round.way == .understand { movedU += 1 } else { movedS += 1 }
                        if store.isDue(id, round.way) { problem("day \(day): \(id) is still due \(round.way) after its answer") }
                        if after != (knew ? min((before ?? 0) + 1, 5) : 0) { problem("day \(day): \(id) went from \(String(describing: before)) to \(String(describing: after))") }
                    } else if before != nil, after != before {
                        problem("day \(day): practice moved the plant of \(id)")
                    }
                    if pass > 1, let due = dueBefore, store.progress(id, round.way)?.due != due { problem("day \(day): a later pass changed the date of \(id)") }
                    if store.level(id, .understand) == nil || store.level(id, .say) == nil { problem("day \(day): \(id) has only one side after a session answer") }
                }
                clean = missed == 0
            }
            passesToday += pass
            roundsToday += 1
            session.finish(round, clean ? .clean : .left)
            if !clean { totals.left += 1 }
            // Leaving and coming back: the same chunks, and the round stays finished.
            if roundsToday % 3 == 0 {
                let again = Session()
                again.prepare(content: content, progress: store, goal: goal)
                if again.chunks != session.chunks { problem("day \(day): the chunks changed after leaving and coming back") }
                if again.ends != session.ends { problem("day \(day): finished rounds were forgotten") }
                session = again
            }
        }
        if !session.chunks.isEmpty && !session.isDone { problem("day \(day): the session is not done") }
        if !store.dueIDs.isEmpty { problem("day \(day): \(store.dueIDs.count) words are still due after the session") }
        if let goal {
            let after = goal.plan(for: n5, in: store)
            if after.newToday < after.perDay { problem("day \(day): not on track after the session, \(after.newToday) of \(after.perDay) new words") }
        }
        // Opening it once more must not add anything.
        let check = Session()
        check.prepare(content: content, progress: store, goal: goal)
        if check.chunks != session.chunks { problem("day \(day): opening the finished session added \(check.chunks.count - session.chunks.count) chunks") }
        predicted = store.dueTomorrowCount
        totals.swipes += swipes; totals.rounds += roundsToday; totals.passes += passesToday
        totals.movedU += movedU; totals.movedS += movedS
        if swipes > totals.worstSwipes { totals.worstSwipes = swipes; totals.worstDay = day; totals.worstWords = reviewWords + newWords }
    } else {
        predicted = nil
    }
    let started = n5.filter { store.isStarted($0) }.count
    if day % 7 == 0 || day == daysToGoal || day == legacyDays || day == legacyDays + 1 {
        rows.append(String(format: "%4d  %6d %5d %7d %7d %7d %7d %7d", day, reviewWords, newWords, swipes, movedU, movedS, passesToday, started))
    }
    if day == daysToGoal {
        let levels = { (way: Way) -> [Int] in
            var out = [Int](repeating: 0, count: 7)
            for id in n5 { out[store.level(id, way).map { $0 + 1 } ?? 0] += 1 }
            return out
        }
        print("learner: \(sure ? "sure" : "shaky")")
        print("scenario \(scenario), \(scenario == "nogoal" ? "no goal" : "goal in \(daysToGoal) days"), 814 N5 words")
        print(" day  review   new  swipes  plants  plants  passes started")
        print("       words words         あ→A    A→あ")
        rows.forEach { print($0) }
        print("")
        print("on the last day, words by plant (not started, seed, sprout, young, bud, flower, full bloom)")
        print("  あ → A: \(levels(.understand))")
        print("  A → あ: \(levels(.say))")
        let oneSided = n5.filter { store.isStarted($0) && (store.level($0, .understand) == nil || store.level($0, .say) == nil) }.count
        print("words started: \(n5.filter { store.isStarted($0) }.count) of 814. With only one side: \(oneSided)")
        print("answers that moved a plant: あ → A \(totals.movedU), A → あ \(totals.movedS)")
        print("days with a session: \(totals.days). Swipes a day: \(totals.swipes / max(totals.days, 1)) on average, \(totals.worstSwipes) on the busiest (day \(totals.worstDay), \(totals.worstWords) words)")
        print("rounds: \(totals.rounds), passes per round: \(String(format: "%.2f", Double(totals.passes) / Double(max(totals.rounds, 1)))), rounds left unclean after 12 passes: \(totals.left)")
        let bud = n5.filter { (store.level($0, .understand) ?? -1) >= 3 }.count
        let budBoth = n5.filter { (store.level($0, .understand) ?? -1) >= 3 && (store.level($0, .say) ?? -1) >= 3 }.count
        print("a bud or more あ → A: \(bud) of 814. Both ways: \(budBoth)")
        print("\"tomorrow\" on Today was right on \(predictionRight) of \(predictionDays) days")
        print(problems.isEmpty ? "no problems found" : "PROBLEMS (\(problems.count)):")
        problems.prefix(12).forEach { print("  " + $0) }
    }
    store.flush()
    shiftBack()
    goalNoon = goalNoon.addingTimeInterval(-86400)
}
