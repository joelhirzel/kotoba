import Foundation

setvbuf(stdout, nil, _IOLBF, 0) // Line by line, so a crash still shows how far it got.

var failures = 0
var total = 0
func check(_ ok: Bool, _ what: String) {
    total += 1
    if ok { print("  ok   \(what)") } else { failures += 1; print("  FAIL \(what)") }
}
let fm = FileManager.default
let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
try? fm.createDirectory(at: support, withIntermediateDirectories: true)
let file = support.appendingPathComponent("progress.json")
let sessionFile = support.appendingPathComponent("session.json")
try? fm.removeItem(at: sessionFile)
let iso = ISO8601DateFormatter()
let cal = Calendar.current
let today = cal.startOfDay(for: .now)
func date(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }
func day(_ n: Int) -> String { iso.string(from: date(n)) }
func key(_ n: Int) -> String { ProgressStore.dayKey(date(n)) }
func dueIn(_ s: ProgressStore, _ id: String, _ way: Way) -> Int? {
    s.progress(id, way).map { cal.dateComponents([.day], from: today, to: cal.startOfDay(for: $0.due.addingTimeInterval(12 * 3600))).day ?? -99 }
}

let content = Content()
let order = content.learningOrder
// The extra words are optional, so nothing here counts on a fixed number of words.
let kanjiIDs = Set(content.kanjiLists.flatMap(\.words))
check(order.count >= 814 && Set(order).count == order.count && Set(order) == Set(content.wordIDs).subtracting(kanjiIDs), "the learning order holds every word once: \(order.count)")
check(Array(order.prefix(10)) == Array(content.path[0].ids.prefix(10)), "it starts with round 1 of the first list")
// Real words for the tests: one list's first words, and a few kanji.
let food = content.list("food")!.words
let people = content.list("people")!.words
let kanji = content.kanjiLists[0].words
let (both, onlyU, ahead, legacy1) = (food[0], food[1], food[2], people[0])

func w3(_ level: Int, wait: Int, reviewed: Int, due: Int, recovering: Bool = false, recent: String = "") -> String {
    "{\"level\":\(level),\"wait\":\(wait),\"due\":\"\(day(due))\",\"started\":\"\(day(-40))\",\"lapses\":0,\"reviews\":\(level),\"last\":\"\(day(reviewed))\",\"reviewed\":\"\(day(reviewed))\",\"recovering\":\(recovering),\"recent\":[\(recent)]}"
}
/// The store that was loaded last. It saves off the main thread, so a new file has to wait for it:
/// otherwise its last save lands on top.
var loaded: ProgressStore?
func write(words: [String: String], say: [String: String] = [:], days: String = "{}", version: Int = 3) {
    loaded?.flush()
    let side = { (d: [String: String]) in d.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") }
    try! "{\"version\":\(version),\"words\":{\(side(words))},\"say\":{\(side(say))},\"days\":\(days)}".write(to: file, atomically: true, encoding: .utf8)
    try? fm.removeItem(at: sessionFile)
}
func load() -> ProgressStore {
    let s = ProgressStore()
    s.adopt(knownIDs: Set(content.wordsByID.keys), renamed: content.renamed)
    loaded = s
    return s
}

print("A. one answer")
var p = WordProgress(level: 0, due: today, started: today)
var waits: [Int] = [], levels: [Int] = []
for _ in 0..<8 { p.grade(knew: true, elapsed: p.wait); waits.append(p.wait); levels.append(p.level) }
check(waits == [3, 8, 20, 50, 125, 313, 365, 365], "known every time, the waits grow up to a year: \(waits)")
check(levels == [1, 2, 3, 4, 5, 5, 5, 5], "and the plant grows a level each time: \(levels)")
p = WordProgress(level: 5, due: today, started: today, wait: 30)
p.grade(knew: false, elapsed: 30)
check(p.level == 5 && p.wait == 15 && p.recovering && p.lapses == 1, "missed: the plant stays, half of the wait is left")
p.grade(knew: false, elapsed: 1)
check(p.level == 5 && p.wait == 7, "missed again: a week at most")
p.grade(knew: true, elapsed: 1)
check(p.level == 5 && p.wait == 7 && !p.recovering, "known again: it goes on with that wait")
p.grade(knew: true, elapsed: 7)
check(p.wait == 18, "and grows from there")
check(p.recent == [false, true, true], "the last three answers are kept: \(p.recent)")
p = WordProgress(level: 5, due: today, started: today, wait: 200)
p.grade(knew: false, elapsed: 200)
check(p.wait == 30, "a long wait falls to a month")
p = WordProgress(level: 2, due: today, started: today, wait: 8)
p.grade(knew: true, elapsed: 16)
check(p.wait == 24, "known though overdue: a longer wait than on time")
p = WordProgress(level: 3, due: today, started: today, wait: 20)
p.grade(knew: true, elapsed: 2)
check(p.level == 3 && p.wait == 23, "asked long before its time it earns little, and no level")

print("B. in the session")
write(words: [both: w3(2, wait: 8, reviewed: -8, due: 0), onlyU: w3(3, wait: 20, reviewed: -20, due: 0), ahead: w3(3, wait: 8, reviewed: -5, due: 3), legacy1: w3(1, wait: 3, reviewed: -3, due: 0)],
      say: [both: w3(1, wait: 3, reviewed: -3, due: 0), onlyU: w3(2, wait: 8, reviewed: -2, due: 6), ahead: w3(2, wait: 3, reviewed: -2, due: 1)])
var s = load()
check(s.dueIDs == [both, onlyU, legacy1], "three words are due")
check(s.dueWay(both) == .say && s.dueWay(onlyU) == .understand && s.dueWay(ahead) == nil, "both sides due: A → あ is asked")
var u = s.mark(both, knew: true, way: .say, session: true)
check(s.level(both, .say) == 2 && dueIn(s, both, .say) == 8, "known A → あ: that side grows")
check(s.level(both, .understand) == 3 && dueIn(s, both, .understand) == 20 && !s.isDue(both), "and settles あ → A too")
check(s.todayLog.results[both] == true && s.todayLog.sayResults[both] == true, "both are logged as reviews")
s.undo(u)
check(s.level(both, .say) == 1 && s.level(both, .understand) == 2 && s.isDue(both, .say) && s.isDue(both, .understand) && s.todayLog.results.isEmpty, "undo takes both back")
s.mark(both, knew: false, way: .say, session: true)
check(s.level(both, .say) == 1 && dueIn(s, both, .say) == 1 && s.progress(both, .say)?.lapses == 1, "missed: the plant stays, checked tomorrow")
check(s.level(both, .understand) == 2 && s.isDue(both, .understand) && s.progress(both, .understand)?.lapses == 0, "あ → A is left alone")
s.mark(both, knew: true, way: .say, session: true)
s.mark(both, knew: false, way: .say, session: true)
check(s.progress(both, .say)?.reviews == 2 && s.progress(both, .say)?.lapses == 1 && dueIn(s, both, .say) == 1, "going over it again changes nothing")
s.mark(onlyU, knew: true, way: .understand, session: true)
check(s.level(onlyU, .understand) == 4 && dueIn(s, onlyU, .understand) == 50 && s.level(onlyU, .say) == 2 && dueIn(s, onlyU, .say) == 6, "a side that isn't due keeps its date")
s.mark(legacy1, knew: true, way: .understand, session: true)
check(s.level(legacy1, .say) == 0 && dueIn(s, legacy1, .say) == 1 && s.todayLog.added == 0, "a word with one side gets the other one, due tomorrow, and isn't new")
check(s.earlyWay(ahead) == .say, "a word that is far enough along can come early")
s.mark(ahead, knew: true, way: .say, session: true)
check(s.level(ahead, .say) == 3 && dueIn(s, ahead, .say) == 6 && s.level(ahead, .understand) == 4 && dueIn(s, ahead, .understand) == 16, "its answer counts for its share, for both sides: \(dueIn(s, ahead, .say) ?? 0), \(dueIn(s, ahead, .understand) ?? 0)")

print("C. a hard word gets its easier side in between")
write(words: [both: w3(2, wait: 8, reviewed: -9, due: -1)], say: [both: w3(1, wait: 2, reviewed: -1, due: 0, recovering: true, recent: "false")])
s = load()
check(s.dueWay(both) == .understand, "A → あ missed yesterday: あ → A comes first")
s.mark(both, knew: true, way: .understand, session: true)
check(s.isDue(both, .say) && s.dueWay(both) == .say, "A → あ is still due after it")

print("D. a list is practice")
write(words: [onlyU: w3(4, wait: 50, reviewed: -10, due: 40)])
s = load()
s.mark(onlyU, knew: true, way: .understand)
check(s.level(onlyU, .understand) == 4 && dueIn(s, onlyU, .understand) == 40, "known: nothing moves")
s.mark(onlyU, knew: false, way: .understand)
check(s.level(onlyU, .understand) == 4 && s.progress(onlyU, .understand)?.wait == 50 && dueIn(s, onlyU, .understand) == 1, "missed: checked tomorrow, nothing is lost")
s.mark(food[5], knew: true, way: .understand)
check(s.level(food[5], .understand) == 0 && s.level(food[5], .say) == nil && s.todayLog.added == 1, "a new word is planted on the side that was practised")
s.mark(food[6], knew: true, way: .understand, session: true)
check(s.level(food[6], .understand) == 0 && s.level(food[6], .say) == 0 && dueIn(s, food[6], .say) == 1, "in the session both sides are planted")

print("E. hard")
write(words: [food[0]: w3(4, wait: 7, reviewed: -1, due: 6, recent: "false,false,true"), food[1]: w3(4, wait: 7, reviewed: -1, due: 6, recent: "false,true,true"), food[2]: w3(1, wait: 3, reviewed: -1, due: 2, recent: "false,true,false")])
s = load()
check(s.record(food[0])?.isHard == true && s.record(food[2])?.isHard == true, "two misses in the last three reviews, whatever the plant")
check(s.record(food[1])?.isHard == false, "known twice in a row: not hard any more")

print("F. the day's plan")
let goal = Goal(on: true, noon: Goal.noon(of: date(100)), scope: "n5")!
write(words: [:])
s = load()
var session = Session()
check(session.chunks.isEmpty && !session.isDone && session.next == nil, "nothing before the day is planned")
session.prepare(content: content, progress: s, goal: goal, words: 20)
check(session.day == key(0) && session.ids == Array(order.prefix(5)), "from nothing: the first five new words")
check(session.rounds.map(\.way) == [.understand, .say], "new words are asked both ways")
func many(_ n: Int, from ids: [String]) -> [String: String] { Dictionary(uniqueKeysWithValues: ids.prefix(n).map { ($0, w3(1, wait: 3, reviewed: -3, due: 0)) }) }
let n5 = content.n5Path
write(words: many(18, from: n5), say: many(18, from: n5))
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: goal, words: 20)
check(session.chunks(.review).flatMap(\.ids).count == 18 && session.chunks(.fresh).flatMap(\.ids).count == 2, "18 due: two places are left for new words")
check(session.chunks(.review).map(\.ids.count) == [9, 9] && session.chunks(.review).allSatisfy { $0.ways == [.say] }, "reviews in equal parts of at most ten, one way")
check(session.chunks(.review).flatMap(\.ids) == content.inListOrder(Set(n5.prefix(18))), "in the order of the lists")
write(words: many(300, from: n5), say: many(300, from: n5))
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: goal, words: 20)
check(session.ids.count == 20 && session.chunks(.fresh).isEmpty, "300 due after a long break: still 20 words, none of them new")
let first = session.ids
session.prepare(content: content, progress: s, goal: goal, words: 40)
check(session.ids == first, "the plan doesn't grow by itself")
var late = many(60, from: n5)
late[n5[59]] = w3(3, wait: 3, reviewed: -12, due: -9)
late[n5[58]] = w3(3, wait: 15, reviewed: -1, due: 0, recovering: true, recent: "false")
write(words: late)
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: goal, words: 10)
check(session.ids.count == 10 && session.ids.contains(n5[59]) && session.ids.contains(n5[58]), "what was missed and what is most overdue comes first")
check(!(session.ids.contains(n5[0]) && session.ids.contains(n5[1]) && session.ids.contains(n5[2]) && session.ids.contains(n5[3])), "and it isn't always the first list")
check([10, 20, 30, 40].map(Session.freshLimit) == [2, 5, 7, 10], "new words: a quarter of the day at most")
check([1, 10, 11, 12, 13, 20, 21, 30].map { n in Session.parts((0..<n).map(String.init)).map(\.count) } == [[1], [10], [6, 5], [6, 6], [7, 6], [10, 10], [7, 7, 7], [10, 10, 10]], "parts: 1, 10, 11, 12, 13, 20, 21, 30 words")
let kanjiDue = Dictionary(uniqueKeysWithValues: (Array(kanji.prefix(2)) + food.prefix(2)).map { ($0, w3(1, wait: 3, reviewed: -3, due: 0)) })
write(words: kanjiDue)
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
check(session.chunks(.review).map(\.ids) == [Array(food.prefix(2)), Array(kanji.prefix(2))], "kanji in a chunk of their own")

print("G. going through it")
let r1 = session.rounds[0], r2 = session.rounds[1]
session.finish(r1, .clean)
check(session.next == r2 && session.doneRounds == 1 && session.end(of: r1) == .clean, "a clean round is done, the next one follows")
session.finish(r1, nil)
check(session.next == r1, "a changed answer takes that back")
session.finish(r1, .left)
let again = Session()
check(again.chunks == session.chunks && again.end(of: r1) == .left && again.next == r2, "left and opened again: the same chunks, the same place")
for round in again.rounds { again.finish(round, .clean) }
check(again.isDone && again.next == nil && again.share == 1 && again.walked == 1, "all rounds ended: done")
let count = again.ids.count
check(again.hasMore(content: content, progress: s) && again.addMore(content: content, progress: s, goal: nil) == 5 && again.ids.count == count + 5 && !again.isDone, "keep going: with nothing due, five new words")
check(Set(again.ids).count == again.ids.count, "and no word twice")
check(again.share < 1 && again.walked == 1 && Session().walked == 1, "what the day began with stays done, also after leaving")
write(words: many(45, from: n5))
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
check(session.addMore(content: content, progress: s, goal: nil) == 10 && session.chunks(.fresh).isEmpty, "keep going with words still due: ten of those first")
write(words: [food[0]: w3(3, wait: 8, reviewed: -5, due: 3), food[1]: w3(3, wait: 8, reviewed: -2, due: 6)])
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
session.addMore(content: content, progress: s, goal: nil)
check(session.ids.contains(food[0]) && !session.ids.contains(food[1]), "then words of the coming days that are far enough along")

print("G2. all together in the end")
write(words: many(18, from: n5), say: many(18, from: n5))
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
let last = session.rounds.last!
check(session.chunks.map(\.kind) == [.review, .review, .fresh, .all] && session.ids.count == 20, "after the chunks one page with everything, and no word counted twice")
check(Set(last.chunk.ids) == Set(session.ids) && last.chunk.ids.count == 20 && last.chunk.ways.count == 1, "it holds every word of the day, once")
check(session.ids.allSatisfy { session.way(of: $0, in: last) == .say } && session.way(of: session.chunks(.fresh)[0].ids[0], in: session.rounds[2]) == .understand, "new words are asked A → あ there, whatever their own page asks")
let sure = last.chunk.ids[0]
s.mark(sure, knew: true, way: .say, session: true)
let grown = s.progress(sure, .say)!
let slip = s.mark(sure, knew: false, way: .say)
check(dueIn(s, sure, .say) == 1 && s.level(sure, .say) == grown.level && s.progress(sure, .say)!.wait == grown.wait, "known on its page, missed in the end: back tomorrow, the plant and its wait stay")
s.mark(sure, knew: true, way: .say)
check(dueIn(s, sure, .say) == 1, "known on the next go: still a look tomorrow")
s.undo(slip)
check(s.progress(sure, .say) == grown, "taken back: as it was")
for round in session.rounds.dropLast() { session.finish(round, .clean) }
check(!session.isDone && session.next == last && session.walked < 1, "the day is done only after it")
session.finish(last, .clean)
check(session.isDone && session.walked == 1, "then it is")
write(words: many(8, from: n5).merging([food[0]: w3(1, wait: 3, reviewed: -3, due: 0)]) { a, _ in a })
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
check(session.chunks(.review).allSatisfy { chunk in chunk.ids.allSatisfy { session.way(of: $0, in: session.rounds.last!) == chunk.first } }, "a review keeps the way it was asked")
write(words: [:])
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
check(session.chunks.map(\.kind) == [.fresh], "a day with one chunk has no such page")

print("H. known at first sight")
write(words: [:])
s = load(); session = Session()
session.prepare(content: content, progress: s, goal: nil, words: 20)
let sight = session.ids[0]
session.toggleKnown(sight, progress: s)
check(s.level(sight, .understand) == 3 && s.level(sight, .say) == 3 && dueIn(s, sight, .say) == 7 && !session.asked(in: session.chunks[0]).contains(sight), "a bud on both sides, back in a week, not asked today")
check(Session().known == [sight], "remembered when the session is left")
session.toggleKnown(sight, progress: s)
check(!s.isStarted(sight) && session.asked(in: session.chunks[0]).contains(sight), "the same again takes it back")

print("I. a new day and an old plan")
s.flush()
func edit(_ change: (inout [String: Any]) -> Void) {
    var root = try! JSONSerialization.jsonObject(with: Data(contentsOf: sessionFile)) as! [String: Any]
    change(&root)
    try! JSONSerialization.data(withJSONObject: root).write(to: sessionFile)
}
edit { $0["day"] = key(-1) }
let next = Session()
check(next.day == key(-1) && !next.chunks.isEmpty, "yesterday's session is still in the file")
next.prepare(content: content, progress: s, goal: nil, words: 20)
check(next.day == key(0) && next.ends.isEmpty && next.known.isEmpty && next.ids.count == 5, "today it is made anew")
edit { $0["rules"] = nil }
check(Session().chunks.isEmpty, "a plan from before the new rules is made again")
try! "not json".write(to: sessionFile, atomically: true, encoding: .utf8)
check(Session().chunks.isEmpty, "and so is one that can't be read")

print("J. a file from before")
func old(_ level: Int, last: Int, due: Int, lapses: Int) -> String {
    "{\"level\":\(level),\"due\":\"\(day(due))\",\"started\":\"\(day(-90))\",\"lapses\":\(lapses),\"reviews\":6,\"last\":\"\(day(last))\"}"
}
let (fell, steady, small, never) = (food[0], food[1], food[2], food[3])
func log(_ n: Int, _ r: [String: Bool], _ sayR: [String: Bool] = [:]) -> String {
    let side = { (d: [String: Bool]) in d.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") }
    return "\"\(key(n))\":{\"results\":{\(side(r))},\"sayResults\":{\(side(sayR))},\"practice\":{\"\(steady)\":true},\"added\":1,\"practised\":2}"
}
let history = "{" + [log(-60, [fell: true]), log(-59, [fell: true]), log(-56, [fell: true]), log(-49, [fell: true], [fell: true]), log(-35, [fell: true]), log(-5, [fell: false]), log(-1, [small: false])].joined(separator: ",") + "}"
let oldBackups = (try? fm.contentsOfDirectory(atPath: s.backupDir.path)) ?? []
check(!oldBackups.contains("before the new learning rules.json"), "no copy is made of a file that is new already")
write(words: [fell: old(0, last: -5, due: -4, lapses: 1), steady: old(4, last: -3, due: 11, lapses: 0), small: old(0, last: -1, due: 0, lapses: 1), never: old(2, last: -2, due: 1, lapses: 3)],
      say: [fell: old(1, last: -49, due: -48, lapses: 0)], days: history, version: 2)
let before = try! Data(contentsOf: file)
s = load()
check(s.level(fell, .understand) == 5 && s.progress(fell, .understand)?.wait == 15 && s.progress(fell, .understand)?.recovering == true, "a full bloom that fell back to seed is one again, with half its wait")
check(dueIn(s, fell, .understand) == -4, "its date stays")
check(s.level(steady, .understand) == 4 && s.progress(steady, .understand)?.wait == 14 && dueIn(s, steady, .understand) == 11, "a word that never fell keeps level, wait and date")
check(s.level(small, .understand) == 0 && s.level(never, .understand) == 2 && s.level(fell, .say) == 1, "nothing is made up: a word without that history keeps its level")
check((try? Data(contentsOf: s.backupDir.appendingPathComponent("before the new learning rules.json"))) == before, "the old file is kept as it was")
s.mark(fell, knew: true, way: .understand, session: true)
check(s.level(fell, .understand) == 5 && dueIn(s, fell, .understand) == 15, "known again: back in 15 days instead of starting over")
s.flush()
let saved = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
check(saved["version"] as? Int == 3 && (saved["words"] as? [String: Any])?.count == 4, "saved as version 3 with every word")
let days = saved["days"] as! [String: [String: Any]]
check((days[key(-5)]?["results"] as? [String: Bool]) == [fell: false] && (days[key(-60)]?["practice"] as? [String: Bool])?.isEmpty == true, "past reviews stay, practice marks of past days go")
let reread = load()
check(reread.level(fell, .understand) == 5 && reread.progress(fell, .understand)?.wait == 15 && reread.level(small, .understand) == 0, "read again: nothing is lifted twice")
let backups = (try? fm.contentsOfDirectory(atPath: s.backupDir.path)) ?? []
check(backups.contains("progress \(key(0)).json"), "the day's backup was made first")
/// Whether the file that "Save a backup…" hands over is the progress as it is saved now.
func offersWhatIsSaved() -> Bool {
    s.flush()
    guard let url = s.backupURL, let offered = try? Data(contentsOf: url) else { return false }
    return offered == (try? Data(contentsOf: file))
}
s.writeBackup()
check(offersWhatIsSaved(), "Settings opens with a backup of what is saved")
s.resetAll()
check(s.startedCount == 0, "reset")
check(offersWhatIsSaved(), "a backup saved right after a reset has nothing in it either")
try! s.importData(before)
check(offersWhatIsSaved() && (try? ProgressStore.wordCount(inBackup: Data(contentsOf: s.backupURL!))) == 4, "one saved right after a restore has the restored words")
check(s.level(fell, .understand) == 5 && s.startedCount == 4, "restoring an old backup brings it up to date the same way")
check((try! ProgressStore.wordCount(inBackup: before)) == 4, "and counts its words")
for (i, id) in order.filter({ !s.isStarted($0) }).prefix(32).enumerated() { s.mark(id, knew: i % 2 == 0, way: .understand) }
s.flush()
check(load().startedCount == 4 + 32, "many quick swipes are all on disk after leaving the app")

print("K. polite forms")
let verbs = content.wordIDs.compactMap { content.wordsByID[$0] }.filter { ($0.pos ?? "").hasPrefix("verb") }
check(!verbs.isEmpty && verbs.allSatisfy { $0.polite?.hasSuffix("ます") == true && $0.politeSpeech?.hasSuffix("ます") == true }, "every verb has one: \(verbs.filter { $0.polite == nil }.map(\.kana))")
func polite(_ kana: String) -> String? { verbs.first { $0.kana == kana }?.polite }
let expected = ["たべる": "たべます", "みる": "みます", "おきる": "おきます", "のむ": "のみます", "いく": "いきます", "かう": "かいます", "はなす": "はなします", "まつ": "まちます",
                "あそぶ": "あそびます", "およぐ": "およぎます", "かえる": "かえります", "はいる": "はいります", "しる": "しります", "ある": "あります", "する": "します", "くる": "きます",
                "べんきょうする": "べんきょうします", "かいものする": "かいものします", "わかる": "わかります", "つくる": "つくります"]
let wrong = expected.filter { polite($0.key) != $0.value }
check(wrong.isEmpty, "the forms are right: \(wrong.map { "\($0.key) → \(polite($0.key) ?? "nil")" })")
check(verbs.first { $0.kana == "くる" }?.politeSpeech == "来ます" && verbs.first { $0.kana == "たべる" }?.politeSpeech == "食べます", "the voice gets the written form")
check(content.wordsByID[food[0]]?.pos?.hasPrefix("verb") == true || content.wordsByID[food[0]]?.polite == nil, "other words have none")
check(content.wordIDs.compactMap { content.wordsByID[$0] }.filter { $0.polite != nil }.count == verbs.count, "only verbs have one")
print(verbs.map { "\($0.kana)→\($0.polite ?? "?")" }.joined(separator: " "))

print("L. new orders and a fresh start")
let (one, two) = (order[0], order[1])
check(Session.mixed([one], after: [one]) == [one], "one word stays")
check(Session.mixed([one, two], after: [one, two]) == [two, one] && Session.mixed([one, two], after: [two, one]) == [one, two], "two words change places every time")
let three = Array(order.prefix(3))
var shown = three
check((0..<200).allSatisfy { _ in
    let next = Session.mixed(three, after: shown)
    defer { shown = next }
    return next != shown && next != three && Set(next) == Set(three)
}, "three words are never in the order on screen or in list order")
let replaced = Session()
replaced.discard()
replaced.prepare(content: content, progress: s, goal: goal, words: 20)
if let round = replaced.next { replaced.finish(round, .clean) }
s.resetAll()
replaced.discard()
check(replaced.chunks.isEmpty && Session().chunks.isEmpty, "after a reset the old plan is gone, on disk too")
replaced.prepare(content: content, progress: s, goal: goal, words: 20)
check(replaced.chunks(.review).isEmpty && !replaced.chunks(.fresh).isEmpty && replaced.doneRounds == 0, "the new plan starts with new words only")
s.flush()

print("M. how the words have grown")
func grownSide(_ level: Int, started: Int, recovering: Bool = false) -> String {
    "{\"level\":\(level),\"wait\":8,\"due\":\"\(day(3))\",\"started\":\"\(day(started))\",\"reviews\":3,\"last\":\"\(day(-1))\",\"reviewed\":\"\(day(-1))\",\"recovering\":\(recovering)}"
}
func dayLog(_ n: Int, _ r: [String: Bool] = [:], say: [String: Bool] = [:], added: Int = 0) -> String {
    let side = { (d: [String: Bool]) in d.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") }
    return "\"\(key(n))\":{\"results\":{\(side(r))},\"sayResults\":{\(side(say))},\"added\":\(added)}"
}
let (rose, lily, iris, fern) = (n5[0], n5[1], n5[2], n5[3])
write(words: [rose: grownSide(3, started: -20), lily: grownSide(3, started: -20), iris: grownSide(3, started: -10), fern: grownSide(1, started: -5), kanji[0]: grownSide(0, started: -4)],
      say: [rose: grownSide(3, started: -20), lily: grownSide(2, started: -20)],
      days: "{" + [dayLog(-20, added: 2), dayLog(-19, [rose: true, lily: true], say: [rose: true, lily: true]), dayLog(-16, [rose: true, lily: true], say: [rose: false, lily: true]),
                   dayLog(-15, say: [rose: true]), dayLog(-12, [lily: true], say: [rose: true]), dayLog(-8, [rose: true]), dayLog(-6, say: [rose: true]), dayLog(-5, added: 1), dayLog(-4, [fern: true], added: 1)].joined(separator: ",") + "}")
s = load()
let grew = History(of: n5, in: s)
func at(_ n: Int) -> History.Day { grew.days[grew.days.count - 1 + n] }
check(grew.days.count == 21 && grew.days.first?.date == date(-20) && grew.days.last?.date == today, "every day from the first one until today")
check([-20, -11, -10, -6, -5, 0].map { at($0).started } == [2, 2, 3, 3, 4, 4], "the words started up to each day, without the kanji")
check([-20, -11, -10, -7, -6, 0].map { at($0).known } == [0, 0, 1, 1, 2, 2], "known from the day both sides are a bud: a miss and the first time after it don't count, a word marked as known counts at once")
check(grew.days.last?.known == WordBook.counts(n5, records: s.records)[.grown], "today it is as many as Buds & flowers on the All words page")
check(at(-16).right == 1 && at(-16).missed == 1 && at(-19).right == 2 && at(-15).right == 1 && at(-14).right == 0, "a word that is reviewed both ways counts once, and as missed when one way was")
check(at(-4).new == 1 && at(-10).new == 0 && at(-10).pace == 0 && at(-5).pace == 1, "new words: with kanji, without words marked as known. The pace is without both")
check(grew.recent(28).count == 28 && grew.recent(28).last == grew.days.last && grew.recent(28).first?.date == date(-27) && grew.recent(5) == Array(grew.days.suffix(5)), "the last weeks are filled up with empty days")
write(words: [:])
let nothing = History(of: n5, in: load())
check(nothing.days.isEmpty && nothing.recent(28).isEmpty && Outlook(nothing, total: 814, goal: goal).status == nil, "nothing started: nothing to show, and nobody is behind")
/// A word as it is saved after these answers, by the app's own rule: (days from today, known).
func lived(_ answers: [(day: Int, knew: Bool)], started: Int, marked: Bool = false) -> String {
    var p = WordProgress(level: marked ? 3 : 0, due: today, started: today, wait: marked ? 7 : 1), seen = started
    for a in answers { p.grade(knew: a.knew, elapsed: a.day - seen); seen = a.day }
    return "{\"level\":\(p.level),\"wait\":\(p.wait),\"due\":\"\(day(3))\",\"started\":\"\(day(started))\",\"reviews\":\(p.reviews),\"recovering\":\(p.recovering)}"
}
/// How many of N5 were known on each day from the first one on, for one word asked あ → A.
func knownDays(_ answers: [(day: Int, knew: Bool)], started: Int, marked: Bool = false) -> [Int] {
    var logs = Dictionary(uniqueKeysWithValues: answers.map { ($0.day, dayLog($0.day, [rose: $0.knew])) })
    if !marked { logs[started] = dayLog(started, added: 1) }
    write(words: [rose: lived(answers, started: started, marked: marked)], days: "{" + logs.values.joined(separator: ",") + "}")
    return History(of: n5, in: load()).days.map(\.known)
}
func from(_ first: Int, in count: Int) -> [Int] { (0..<count).map { $0 < first ? 0 : 1 } }
check(knownDays([(-73, true), (-55, true), (-10, true)], started: -80, marked: true) == from(0, in: 81), "marked as known and reviewed since: known from its first day on")
check(knownDays([(-29, true), (-28, true), (-20, true), (-5, true)], started: -30) == from(25, in: 31), "known long before its time: that review is no step to a bud")
check(knownDays([(-29, true), (-26, true), (-18, false), (-17, true), (-13, true)], started: -30) == from(17, in: 31), "a miss, and the first time known after it, are no step either")
write(words: [rose: old(0, last: -5, due: -4, lapses: 1).replacingOccurrences(of: day(-90), with: day(-30))], days: "{" + [dayLog(-30, added: 1), dayLog(-29, [rose: true]), dayLog(-28, [rose: true]), dayLog(-25, [rose: true]), dayLog(-18, [rose: true]), dayLog(-5, [rose: false])].joined(separator: ",") + "}", version: 2)
check(History(of: [rose], in: load()).days.suffix(31).map(\.known) == from(5, in: 31), "in a file from before version 3 the levels of that time count: a bud after three times")
write(words: [rose: w3(3, wait: 7, reviewed: -16, due: 0)], say: [rose: grownSide(0, started: 0)],
      days: "{" + [dayLog(-40, added: 1), dayLog(-39, [rose: true]), dayLog(-36, [rose: true]), dayLog(-28, [rose: true])].joined(separator: ",") + "}")
let turned = History(of: n5, in: load()).days.map(\.known)
check(turned.dropLast().last == 1 && turned.last == 0, "a second side started today changes today, not yesterday")
write(words: [rose: grownSide(3, started: -3), kanji[0]: grownSide(0, started: -3)], days: "{" + dayLog(-3, added: 1) + "}")
let beside = History(of: n5, in: load())
check(beside.days.map(\.pace) == [0, 0, 0, 0] && beside.days[0].new == 1, "a new kanji doesn't make a word marked as known on the same day a learned one")
/// The same days of learning, two words each, seen after a flight: the dates were saved so many hours apart from here.
func flown(_ hours: Double) -> [Int] {
    var words: [String: String] = [:]
    for n in -4 ... -1 {
        for (i, id) in n5[(n + 4) * 2..<(n + 4) * 2 + 2].enumerated() {
            let began = iso.string(from: date(n).addingTimeInterval((8 + Double(i) - hours) * 3600))
            words[id] = "{\"level\":0,\"wait\":1,\"due\":\"\(day(n + 1))\",\"started\":\"\(began)\"}"
        }
    }
    write(words: words, days: "{" + (-4 ... -1).map { dayLog($0, added: 2) }.joined(separator: ",") + "}")
    return History(of: n5, in: load()).days.suffix(5).map(\.pace)
}
check([0, 9, -17].map(flown) == Array(repeating: [2, 2, 2, 2, 0], count: 3), "after a flight the words stay on the day they were learned: \([0, 9, -17].map(flown))")
write(words: [rose: grownSide(0, started: 0)], days: "{" + dayLog(1, added: 1) + "}")
check(History(of: n5, in: load()).days.map(\.new) == [1], "and a day that hasn't come here yet is today")
/// One word with both sides alike as it is saved by the app after these answers, seen from `hours` further east than where it was learned.
func moved(_ hours: Double) -> [[Int]] {
    let answers = [(day: -19, knew: true), (day: -16, knew: true), (day: -12, knew: true)]
    let began = iso.string(from: date(-20).addingTimeInterval((23 + hours) * 3600))
    let side = lived(answers, started: -20).replacingOccurrences(of: "\"started\":\"\(day(-20))\"", with: "\"started\":\"\(began)\"")
    write(words: [rose: side], say: [rose: side], days: "{" + ([dayLog(-20, added: 1)] + answers.map { dayLog($0.day, [rose: true], say: [rose: true]) }).joined(separator: ",") + "}")
    let days = History(of: n5, in: load()).days
    return [days.map(\.known), days.map(\.pace), days.map(\.right)]
}
check(moved(0)[0] == from(8, in: 21) && moved(0)[1].first == 1 && moved(2) == moved(0), "a word learned late in the evening has the same history after a flight: \(moved(2))")
let hard = [(day: -29, knew: true), (day: -28, knew: true), (day: -25, knew: true), (day: -18, knew: false), (day: -17, knew: false)]
write(words: [rose: old(0, last: -17, due: -16, lapses: 2).replacingOccurrences(of: day(-90), with: day(-30))], days: "{" + ([dayLog(-30, added: 1)] + hard.map { dayLog($0.day, [rose: $0.knew]) }).joined(separator: ",") + "}", version: 2)
let missedTwice = History(of: n5, in: load())
check(missedTwice.days.map(\.known) == from(5, in: 31) && missedTwice.days[0].pace == 1, "learned before version 3 and missed twice since: a bud after three times, not from the start")
/// A word marked as known, always reviewed on its day, `count` times: what Known and the pace say about each day.
func onTime(_ count: Int, marked: Bool, beside: [String: String] = [:]) -> History {
    var p = WordProgress(level: marked ? 3 : 0, due: today, started: today, wait: marked ? 7 : 1), gaps: [Int] = []
    for _ in 0..<count { gaps.append(p.wait); p.grade(knew: true, elapsed: p.wait) }
    let start = -gaps.reduce(0, +) - 3
    var at = start, logs: [Int: String] = marked && beside.isEmpty ? [:] : [start: dayLog(start, added: 1)]
    for gap in gaps { at += gap; logs[at] = dayLog(at, [rose: true]) }
    let side = "{\"level\":\(p.level),\"wait\":\(p.wait),\"due\":\"\(day(3))\",\"started\":\"\(day(start))\",\"reviews\":\(count)}"
    write(words: [rose: side].merging(beside.mapValues { $0.replacingOccurrences(of: "START", with: day(start)) }) { a, _ in a }, days: "{" + logs.values.joined(separator: ",") + "}")
    return History(of: n5, in: load())
}
check((1...8).allSatisfy { let h = onTime($0, marked: true); return h.days[0].known == 1 && h.days.allSatisfy { $0.known == 1 && $0.pace == 0 } }, "marked as known and known ever since: it never turns into a learned word")
check((3...8).allSatisfy { let h = onTime($0, marked: false); return h.days[0].known == 0 && h.days[0].pace == 1 && h.days[12].known == 1 }, "and a learned one never into one that was marked")
let mixed = onTime(7, marked: true, beside: [lily: "{\"level\":0,\"wait\":1,\"due\":\"\(day(3))\",\"started\":\"START\"}"])
check(mixed.days[0].pace == 1 && mixed.days[0].known == 1 && mixed.days[0].started == 2, "one of each on the same day: the seed was learned, the full bloom marked")
write(words: [rose: "{\"level\":1,\"due\":\"\(day(0))\",\"started\":\"\(day(-3))\",\"reviews\":0}", lily: "{\"level\":2,\"due\":\"\(day(1))\",\"started\":\"\(day(-3))\",\"reviews\":1}"],
      days: "{" + [dayLog(-3, [rose: true, lily: true], added: 2), dayLog(-2, [lily: true])].joined(separator: ",") + "}", version: 1)
let firsts = History(of: n5, in: load())
check(firsts.days.map(\.new) == [2, 0, 0, 0] && firsts.days.map(\.right) == [0, 1, 0, 0], "a first meeting from before practice was told apart is a new word, not a review")
/// One side as a version before 3 saved it: no waits, and a miss took it back to seed.
func early2(_ level: Int, started: Int, reviews: Int, lapses: Int = 0) -> String {
    "{\"level\":\(level),\"due\":\"\(day(1))\",\"started\":\"\(day(started))\",\"reviews\":\(reviews),\"lapses\":\(lapses)}"
}
func logs(_ all: String...) -> String { "{" + all.joined(separator: ",") + "}" }
write(words: [rose: early2(1, started: -2, reviews: 0)], say: [rose: early2(1, started: -1, reviews: 0)], days: logs(dayLog(-2, [rose: true], added: 1), dayLog(-1, say: [rose: true])), version: 2)
check(History(of: n5, in: load()).days.allSatisfy { $0.right == 0 && $0.missed == 0 }, "nor is the first meeting in the other direction, a day later")
let ups = [1, 2, 5, 15, 16], downs = [12, 13, 14]
write(words: [rose: early2(2, started: -20, reviews: 8, lapses: 3)],
      days: "{" + ([dayLog(-20, added: 1)] + (ups + downs).map { dayLog($0 - 20, [rose: ups.contains($0)]) }).joined(separator: ",") + "}", version: 2)
s = load()
let fellOnce = History(of: n5, in: s).days.map(\.known)
s.mark(lily, knew: true)
s.flush()
check(fellOnce == from(5, in: 21) && History(of: n5, in: load()).days.map(\.known) == fellOnce, "a bud before version 3, missed three times and known again: known since its first bud, also once the file is saved anew")
/// These words by today's rules only, seen from `hours` further east than where they were started, late in the evening.
func abroad(_ hours: Double, _ all: [(id: String, way: Way, started: Int, answers: [(day: Int, knew: Bool)])]) -> [History.Day] {
    var sides: [Way: [String: String]] = [:], results: [Int: [Way: [String: Bool]]] = [:], began: [String: Int] = [:]
    for one in all {
        let moment = iso.string(from: date(one.started).addingTimeInterval((23 + hours) * 3600)), misses = one.answers.filter { !$0.knew }.count
        sides[one.way, default: [:]][one.id] = lived(one.answers, started: one.started).replacingOccurrences(of: "\"started\":\"\(day(one.started))\"", with: "\"started\":\"\(moment)\",\"lapses\":\(misses)")
        for answer in one.answers { results[answer.day, default: [:]][one.way, default: [:]][one.id] = answer.knew }
        began[one.id] = min(began[one.id] ?? one.started, one.started)
    }
    let days = Set(results.keys).union(began.values).map { n in dayLog(n, results[n]?[.understand] ?? [:], say: results[n]?[.say] ?? [:], added: began.values.filter { $0 == n }.count) }
    write(words: sides[.understand] ?? [:], say: sides[.say] ?? [:], days: "{" + days.joined(separator: ",") + "}")
    return History(of: n5, in: load()).days
}
let stumbled: [(id: String, way: Way, started: Int, answers: [(day: Int, knew: Bool)])] = [
    (rose, .understand, -30, [(-29, false), (-28, false), (-27, true), (-26, true), (-23, true), (-15, false)]),
    (lily, .understand, -27, [(-26, true), (-23, false), (-22, true), (-20, true), (-15, false), (-14, false)])]
check([0, 2].allSatisfy { abroad($0, stumbled).allSatisfy { $0.known == 0 } }, "a flight doesn't make answers by today's rules look like old ones: two words that never were a bud")
/// A second direction tried in a list late in the evening, known the next day and missed later, all before version 3.
func reviewedAbroad(_ hours: Double) -> Int {
    let say = early2(0, started: -17, reviews: 2, lapses: 1).replacingOccurrences(of: day(-17), with: iso.string(from: date(-17).addingTimeInterval((23 + hours) * 3600)))
    write(words: [rose: early2(0, started: -20, reviews: 0)], say: [rose: say], days: logs(dayLog(-20, added: 1), dayLog(-16, say: [rose: true]), dayLog(-13, say: [rose: false])), version: 2)
    return History(of: n5, in: load()).days.reduce(0) { $0 + $1.right }
}
check(reviewedAbroad(0) == 1 && reviewedAbroad(2) == 1, "nor a first review like a first meeting: \(reviewedAbroad(2))")
write(words: [rose: early2(3, started: -12, reviews: 0)], say: [rose: early2(0, started: -12, reviews: 1, lapses: 1)], days: logs(dayLog(-5, say: [rose: false])), version: 2)
check(History(of: n5, in: load()).days.map(\.known) == from(0, in: 7) + Array(repeating: 0, count: 6), "marked as known and missed a week later, when that still took the plant: known for that week")
write(words: [rose: early2(0, started: -1, reviews: 1, lapses: 1), lily: early2(0, started: -1, reviews: 0)], days: logs(dayLog(-1, [rose: false, lily: false], added: 2)), version: 1)
check(History(of: n5, in: load()).days.map(\.missed) == [1, 0], "a miss that an early version counted on the first day stays, a first meeting that was missed is none")
write(words: [rose: w3(1, wait: 3, reviewed: 0, due: 3).replacingOccurrences(of: day(-40), with: day(0))],
      days: logs(dayLog(0, added: 1), dayLog(1, [rose: true])))
check(History(of: n5, in: load()).days.map(\.right) == [1], "a review of a day that hasn't come here yet counts, though the word is of today, too")
let growing = [(day: -19, knew: true), (day: -16, knew: true), (day: -8, knew: true)]
write(words: ["before|before": lived(growing, started: -20)], days: "{" + ([dayLog(-20, added: 1)] + growing.map { dayLog($0.day, ["before|before": true]) }).joined(separator: ",") + "}")
s = ProgressStore()
s.adopt(knownIDs: Set(content.wordsByID.keys), renamed: ["before|before": rose])
loaded = s
let corrected = History(of: n5, in: s, renamed: ["before|before": rose])
check(corrected.days.map(\.known) == from(12, in: 21) && corrected.days.map(\.right).reduce(0, +) == 3, "a word with a corrected id keeps its history")

print("N. on track")
/// Five new words a day on each of these days.
func fives(_ on: [Int]) -> History {
    var words: [String: String] = [:]
    for (i, n) in on.enumerated() { for id in n5[(i * 5)..<(i * 5 + 5)] { words[id] = grownSide(0, started: n) } }
    write(words: words, days: "{" + on.map { dayLog($0, added: 5) }.joined(separator: ",") + "}")
    return History(of: n5, in: load())
}
func by(_ n: Int) -> Goal { Goal(on: true, noon: Goal.noon(of: date(n)), scope: "n5")! }
let ten = fives(Array(-10 ... -1))
let way = Outlook(ten, total: 100, goal: by(30))
check(way.perDay == 5 && way.lastNew == date(9) && way.ready == date(30), "50 words left at five a day, today still to come: the last ones in 9 days, learned three weeks later")
check(way.status == .onTrack && Outlook(ten, total: 100, goal: by(29)).status == .behind(days: 1), "on track up to that day, and a day behind when the goal is one earlier")
let asked = by(30).plan(for: Array(n5.prefix(100)), in: loaded!)
check(asked.perDay == 5 && by(29).plan(for: Array(n5.prefix(100)), in: loaded!).perDay == 6, "Settings asks for the same pace: \(asked.perDay)")
check(Outlook(fives(Array(-9 ... 0)), total: 100, goal: nil).lastNew == date(10), "today's words done: the next ones are for tomorrow")
check(Outlook(fives([-10, -8, -6, -4, -2]), total: 100, goal: nil).perDay == 2.5, "days without new words make the pace slower")
check(Outlook(ten, total: 100, goal: nil).status == nil && Outlook(ten, total: 50, goal: by(20)).status == .onTrack, "no goal: nothing to say. Every word started: on track when the last reviews end by the goal")
check(Outlook(ten, total: 50, goal: by(7)).status == .behind(days: 13) && Outlook(ten, total: 50, goal: by(7)).ready == date(20), "the last word started yesterday: its three weeks of reviews still count")
let long = Outlook(fives([-30]), total: 5, goal: by(-20))
check(long.status == .onTrack && long.ready == nil, "every word learned and the reviews over: nothing is behind any more")
func uneven(_ on: [(day: Int, words: Int)]) -> History {
    var words: [String: String] = [:]
    for one in on { for id in n5[words.count..<(words.count + one.words)] { words[id] = grownSide(0, started: one.day) } }
    write(words: words, days: "{" + on.map { dayLog($0.day, added: $0.words) }.joined(separator: ",") + "}")
    return History(of: n5, in: load())
}
let odd = Outlook(uneven((-9 ... -1).map { ($0, $0 == -1 ? 5 : 4) }), total: 814, goal: by(209))
check(odd.lastNew == date(188) && odd.status == .onTrack, "37 words in nine days, 777 left: 189 days to the day, not one more by rounding")
check(Outlook(fives([-60]), total: 100, goal: by(30)).status == .behind(days: nil), "no new word for four weeks: behind, and no day to name")
var early = many(5, from: n5)
early = early.mapValues { _ in grownSide(3, started: 0) }
write(words: early)
check(Outlook(History(of: n5, in: load()), total: 100, goal: by(300)).status == nil, "only words marked as known, on the first day: too soon to say")
write(words: [rose: grownSide(3, started: -11), lily: grownSide(0, started: -1)], days: "{" + dayLog(-1, added: 1) + "}")
check(Outlook(History(of: n5, in: load()), total: 100, goal: nil).perDay == 1, "a word marked as known ten days before the first new one doesn't make the pace slower")
let past = Outlook(fives([-60]), total: 100, goal: by(-10)).picture(from: date(-60), until: today)
check(past.days == date(-60)...today && past.goal == date(-10) && past.ahead.isEmpty, "a goal that is over: the picture still reaches today")
check(Outlook(ten, total: 100, goal: by(-20)).picture(from: date(-10), until: today).goal == nil, "one that was over before the first word isn't in it")
let slow = Outlook(uneven([(-10, 5)]), total: 814, goal: nil)
let far = slow.picture(from: date(-10), until: today)
check(slow.perDay == 0.5 && far.days.upperBound == date(1617 + 21) && far.ahead.last?.day == date(1638), "a slow pace: the day it ends is named and in the picture, also years away")

print("O. study time")
let studyFile = support.appendingPathComponent("study.json")
try? fm.removeItem(at: studyFile)
let noon = date(0).addingTimeInterval(12 * 3600)
func after(_ seconds: Double) -> Date { noon.addingTimeInterval(seconds) }
var study = StudyTime()
var spent: StudyTime.Day { study.days[key(0)] ?? .init() }
study.stillHere(now: noon)
check(study.days.isEmpty, "an answer alone starts nothing")
study.words(true, now: noon)
study.stillHere(now: after(50))
study.stillHere(now: after(90))
study.words(false, now: after(100))
check(spent.words == 100 && spent.listening == 0, "the time on a page with words: \(spent.words)")
study.stillHere(now: after(150))
study.words(true, now: after(200))
study.words(false, now: after(4000))
check(spent.words == 220, "a phone put down for an hour counts for two minutes")
study.listening(true, now: after(5000))
study.listening(true, now: after(5060))
study.words(true, now: after(5070))
study.words(false, now: after(5100))
study.listening(false, now: after(5110))
check(spent.listening == 80 && spent.words == 250, "listening has its own time, and in a list nothing counts twice")
study.words(true, now: after(7000))
for s in stride(from: 7010.0, to: 7300, by: 10) { study.listening(false, now: after(s)) }
study.words(false, now: after(7300))
check(spent.words == 370, "a list left open while it plays to fall asleep: two minutes, too")
study.words(true, now: after(8000))
study.listening(true, now: after(8000))
for s in stride(from: 8010.0, to: 8300, by: 10) { study.listening(true, now: after(s)) }
study.words(false, now: after(8300))
study.listening(false, now: after(8300))
check(spent.words == 490 && spent.listening == 260, "a list left open while he listens: after two minutes it is listening")
study.words(true, now: date(0).addingTimeInterval(-60))
study.words(false, now: date(0).addingTimeInterval(30))
check(study.days[key(-1)]?.words == 60 && spent.words == 520, "over midnight each day gets its part")
study.flush(now: after(8300))
check(StudyTime().days == study.days, "all of it is in the file")
study.listening(true, now: after(9000))
study.flush(now: after(9020))
check(StudyTime().days[key(0)]?.listening == 280, "also when he leaves the app while it goes on playing")
study.listening(false, now: after(9050))
check(spent.listening == 310, "and nothing of it is counted twice")
write(words: [:])
s = load()
let quiet = StudyTime.Trace(s)
s.markKnown([rose])
let ticked = StudyTime.Trace(s)
s.forget(rose)
check(ticked.isAnswer(after: quiet) && StudyTime.Trace(s).isAnswer(after: ticked), "marking a word as known is a sign that he is there, and so is taking it back")
s.mark(rose, knew: true, session: true)
let swiped = StudyTime.Trace(s)
s.mark(rose, knew: false, session: true)
let again2 = StudyTime.Trace(s)
check(swiped.isAnswer(after: quiet) && again2.isAnswer(after: swiped), "and every swipe")
var midnight = again2
midnight.day = key(1)
midnight.log = DayLog()
check(!midnight.isAnswer(after: again2), "a new day isn't an answer")
var firstSwipe = midnight
firstSwipe.log.practised = 1
check(firstSwipe.isAnswer(after: midnight) && firstSwipe.isAnswer(after: again2), "its first swipe is")
try! "{\"\(key(-1))\":{\"words\":60}}".write(to: studyFile, atomically: true, encoding: .utf8)
study = StudyTime()
check(study.days[key(-1)]?.total == 60, "a file with a field less still opens")
loaded?.flush()

print(failures == 0 ? "ALL \(total) PASSED" : "\(failures) of \(total) FAILED")
exit(failures == 0 ? 0 : 1)
