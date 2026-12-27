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
func w(_ level: Int, last: Int, due: Int) -> String {
    "{\"level\":\(level),\"due\":\"\(day(due))\",\"started\":\"\(day(-40))\",\"lapses\":0,\"reviews\":\(level),\"last\":\"\(day(last))\"}"
}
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
let (both, onlyU, ahead, legacy1, legacy2, sayDue) = (food[0], food[1], food[2], people[0], people[1], people[2])

let v2 = """
{"version":2,
 "words":{
  "\(both)":\(w(2, last: -3, due: 0)),
  "\(onlyU)":\(w(3, last: -7, due: 0)),
  "\(ahead)":\(w(3, last: -4, due: 3)),
  "\(legacy1)":\(w(1, last: -1, due: 0)),
  "\(legacy2)":\(w(4, last: -14, due: -2)),
  "\(sayDue)":\(w(4, last: -6, due: 8)),
  "\(kanji[0])":\(w(1, last: -1, due: 0))
 },
 "say":{
  "\(both)":\(w(1, last: -1, due: 0)),
  "\(onlyU)":\(w(2, last: -1, due: 2)),
  "\(ahead)":\(w(2, last: -2, due: 1)),
  "\(sayDue)":\(w(0, last: -1, due: 0))
 },
 "days":{
  "\(key(-1))":{"results":{"\(both)":true},"sayResults":{"\(both)":false},"practice":{"\(onlyU)":true,"\(ahead)":false},"sayPractice":{"\(ahead)":true},"added":3,"practised":7},
  "\(key(-2))":{"results":{"\(legacy1)":true},"practice":{"\(legacy1)":true},"added":1,"practised":1}
 }}
"""
try! v2.write(to: file, atomically: true, encoding: .utf8)
var s = ProgressStore()
s.adopt(knownIDs: Set(content.wordsByID.keys), renamed: content.renamed)

print("A. today's plan")
check(!s.loadProblem && s.dueIDs == [both, onlyU, legacy1, legacy2, sayDue, kanji[0]], "six words are due")
let goal = Goal(on: true, noon: Goal.noon(of: date(100)), scope: "n5")!
let plan = goal.plan(for: content.n5Path, in: s)
let session = Session()
check(session.chunks.isEmpty && !session.isDone && session.next == nil, "nothing before the day is planned")
session.prepare(content: content, progress: s, goal: goal)
check(session.day == key(0), "made for today")
let review = session.chunks(.review), fresh = session.chunks(.fresh)
check(review.count == 2 && review[0].ids == [people[0], people[1], people[2], food[0], food[1]], "due words in the order of the lists: \(review.first?.ids ?? [])")
check(review[1].ids == [kanji[0]], "kanji in a chunk of their own")
check(review[0].first == .understand, "more sides due あ → A: that way first")
check(review[1].first == .understand, "a kanji with one side: that side first")
check(session.words(.fresh) == plan.perDay && plan.perDay == 11, "as many new words as the pace asks for: \(session.words(.fresh)) of \(plan.perDay)")
let started = Set([both, onlyU, ahead, legacy1, legacy2, sayDue])
check(fresh.flatMap(\.ids) == Array(order.filter { !started.contains($0) && content.n5Path.contains($0) }.prefix(11)), "the next ones on the way through the lists, in that order")
check(fresh.map(\.ids.count) == [6, 5] && fresh.allSatisfy { $0.first == .understand }, "eleven are six and five, asked あ → A first: \(fresh.map(\.ids.count))")
check(session.chunks.map(\.kind) == [.review, .review, .fresh, .fresh], "reviews come before new words")
check(session.rounds.count == 8 && session.doneRounds == 0 && session.next?.id == "review-1|understand", "eight rounds, the first one is next")
check(Set(session.chunks.map(\.id)).count == 4, "chunk names differ: \(session.chunks.map(\.id))")

print("B. each side answers for itself")
var u = s.mark(both, knew: true, way: .say, review: true, session: true)
check(s.level(both, .say) == 2 && s.level(both, .understand) == 2, "known A → あ: only that side goes up")
check(s.isDue(both, .understand) && !s.isDue(both, .say) && s.isDue(both), "あ → A is still due")
check(s.todayLog.sayResults[both] == true && s.todayLog.results[both] == nil, "one review logged")
s.undo(u)
check(s.level(both, .say) == 1 && s.isDue(both, .say), "undo takes it back")
s.mark(both, knew: false, way: .say, review: true, session: true)
check(s.level(both, .say) == 0 && s.progress(both, .say)?.lapses == 1 && dueIn(s, both, .say) == 1, "missed: back to seed, due tomorrow")
check(s.level(both, .understand) == 2 && s.isDue(both, .understand), "a miss A → あ leaves あ → A alone")
s.mark(both, knew: true, way: .say, review: true, session: true)
s.mark(both, knew: true, way: .say, review: true, session: true)
check(s.level(both, .say) == 0 && s.progress(both, .say)?.reviews == 2 && dueIn(s, both, .say) == 1, "going over it again changes nothing")
s.mark(both, knew: true, way: .understand, review: true, session: true)
check(s.level(both, .understand) == 3 && dueIn(s, both, .understand) == 7 && !s.isDue(both), "あ → A has its own answer, and the word is done")
s.mark(both, knew: false, way: .understand, review: true, session: true)
check(s.level(both, .understand) == 3 && dueIn(s, both, .understand) == 7 && s.progress(both, .understand)?.lapses == 0, "a miss in a later pass moves neither plant nor date")
check(s.wasAnsweredToday(both, .understand) && s.wasAnsweredToday(both, .say) && !s.wasAnsweredToday(ahead, .say) && !s.wasAnsweredToday(onlyU, .understand), "what was answered today, per way")

print("C. a side that isn't due")
s.mark(onlyU, knew: true, way: .say, review: true, session: true)
check(s.level(onlyU, .say) == 2 && dueIn(s, onlyU, .say) == 2 && s.todayLog.sayResults[onlyU] == nil, "known: practice, nothing moves")
s.mark(onlyU, knew: false, way: .say, review: true, session: true)
check(dueIn(s, onlyU, .say) == 2, "missed in a later pass: the date stays")
s.mark(sayDue, knew: false, way: .understand, review: true, session: true)
check(s.level(sayDue, .understand) == 4 && dueIn(s, sayDue, .understand) == 1, "missed as its first answer of the day: same plant, checked again tomorrow")
s.mark(ahead, knew: false, way: .understand)
check(dueIn(s, ahead, .understand) == 1, "a miss in a list still asks for a check tomorrow")

print("D. both sides from the same day")
check(s.level(legacy1, .say) == nil, "a word practised one way only")
u = s.mark(legacy1, knew: true, way: .understand, review: true, session: true)
check(s.level(legacy1, .understand) == 2 && s.level(legacy1, .say) == 0 && dueIn(s, legacy1, .say) == 1, "its answer in the session plants the other side, due tomorrow")
check(s.todayLog.added == 0 && !s.isNewToday(legacy1), "it is not counted as a new word")
s.undo(u)
check(s.level(legacy1, .say) == nil && s.level(legacy1, .understand) == 1, "undo takes the planted side back too")
s.mark(legacy1, knew: true, way: .understand, review: true, session: true)
s.mark(legacy1, knew: false, way: .say, review: true, session: true)
check(s.level(legacy1, .say) == 0 && s.progress(legacy1, .say)?.lapses == 0 && dueIn(s, legacy1, .say) == 1, "asked the other way right after: practice")
let new1 = fresh[0].ids[0]
s.mark(new1, knew: false, way: .understand, review: true, session: true)
check(s.level(new1, .understand) == 0 && s.level(new1, .say) == 0 && dueIn(s, new1, .understand) == 1 && dueIn(s, new1, .say) == 1, "a new word gets both sides as seeds, due tomorrow")
check(s.todayLog.added == 1 && s.isNewToday(new1), "counted once as new")
s.mark(food[5], knew: true, way: .understand)
check(s.level(food[5], .say) == nil, "a list still plants only the side that was practised")

print("E. review ahead keeps its own rule")
check(s.earlyWay(ahead) == nil, "a word practised today rests")
let a2 = food[3]
// The first store saves off the main thread: wait for it, or its last save lands on the file written here.
s.flush()
try! v2.replacingOccurrences(of: "\"\(ahead)\"", with: "\"\(a2)\"").write(to: file, atomically: true, encoding: .utf8)
let s2 = ProgressStore()
check(s2.earlyWay(a2) == .say, "both sides far enough along: asked A → あ")
s2.mark(a2, knew: true, way: .say, review: true, early: true)
check(s2.level(a2, .say) == 3 && s2.level(a2, .understand) == 4, "there one answer still moves both sides")
s2.flush()

print("F. tomorrow")
// sides due tomorrow: both (say), sayDue (both sides), ahead (both sides), legacy1 (say), new1, food[5]
check(s.dueTomorrowCount == 6, "words that come back tomorrow: \(s.dueTomorrowCount)")
check(s.dueIDs == [onlyU, legacy2, sayDue, kanji[0]], "still due today: \(s.dueIDs.count)")

print("G. the session keeps its shape")
s.flush()
let again = Session()
check(again.chunks == session.chunks && again.day == session.day, "read back from its file")
again.prepare(content: content, progress: s, goal: goal)
check(again.chunks.count == 5 && Array(again.chunks.prefix(4)) == session.chunks, "opened again: the same chunks in the same places")
check(again.chunks[4].kind == .fresh && again.chunks[4].ids == [food[5]] && again.chunks[4].id == "fresh-3", "a word met in a list today joins as a chunk of its own")
again.prepare(content: content, progress: s, goal: goal)
check(again.chunks.count == 5, "and nothing is added twice")
let r1 = again.rounds[0], r2 = again.rounds[1]
check(r1.isFirst && !r2.isFirst && r2.way == .say && r2.chunk == r1.chunk, "a chunk's two rounds follow each other")
again.finish(r1, .clean)
check(again.next == r2 && again.doneRounds == 1 && again.end(of: r1) == .clean, "a clean round is done, the other way is next")
check(again.round(in: r1.chunk) == r2, "the chunk goes on with its other way")
again.finish(r2, .left)
check(again.next?.chunk.id == "review-2" && again.end(of: r2) == .left, "left with misses counts as ended")
again.finish(r1, nil)
check(again.next == r1 && again.doneRounds == 1, "a changed answer takes the clean pass back")
again.finish(r1, .clean)
let third = Session()
check(third.ends == again.ends && third.doneRounds == 2, "finished rounds are remembered")
for round in third.rounds { third.finish(round, .clean) }
check(third.isDone && third.next == nil && third.round(in: r1.chunk) == r1, "all rounds ended: done, and a chunk opens at its first way again")
let before = third.chunks.count
check(third.addFresh(content: content, progress: s) == 10 && third.chunks.count == before + 1 && !third.isDone, "ten more new words on request")
let extra = third.chunks.last!
check(extra.kind == .fresh && Set(extra.ids).isDisjoint(with: Set(third.chunks.dropLast().flatMap(\.ids))) && extra.ids.allSatisfy { !s.isStarted($0) }, "they are the next ones not started and not planned")

print("H. sizes and ties")
var big = "{\"version\":2,\"words\":{"
big += food.prefix(33).map { "\"\($0)\":\(w(1, last: -1, due: 0))" }.joined(separator: ",")
big += "},\"say\":{" + food.prefix(33).map { "\"\($0)\":\(w(1, last: -1, due: 0))" }.joined(separator: ",") + "},\"days\":{}}"
try! big.write(to: file, atomically: true, encoding: .utf8)
try? fm.removeItem(at: sessionFile)
let s3 = ProgressStore()
let tied = Session()
tied.prepare(content: content, progress: s3, goal: nil)
check(tied.chunks(.review).map(\.ids.count) == [9, 8, 8, 8], "33 due words: equal parts of at most ten: \(tied.chunks(.review).map(\.ids.count))")
check([1, 10, 11, 12, 13, 20, 21, 30].map { n in Session.parts((0..<n).map(String.init)).map(\.count) } == [[1], [10], [6, 5], [6, 6], [7, 6], [10, 10], [7, 7, 7], [10, 10, 10]], "parts: 1, 10, 11, 12, 13, 20, 21, 30 words")
check(Session.parts((0..<47).map(String.init)).flatMap { $0 } == (0..<47).map(String.init) && Session.parts([]).isEmpty, "parts keep every word once, in order")
check(tied.chunks(.review).allSatisfy { $0.first == .say }, "both sides due: A → あ is asked first")
check(tied.words(.fresh) == 10 && tied.chunks(.fresh)[0].ids == Array(order.filter { !food.prefix(33).contains($0) }.prefix(10)), "without a goal: ten new words")
let done = Goal(on: true, noon: Goal.noon(of: date(10)), scope: "n5")!
try? fm.removeItem(at: sessionFile)
let lateSession = Session()
lateSession.prepare(content: content, progress: s3, goal: done)
check(lateSession.words(.fresh) == 0 && lateSession.words(.review) == 33, "in the last three weeks before the date: no new words by themselves")
check(lateSession.addFresh(content: content, progress: s3) == 10, "but they can always be asked for")

print("I. a new day")
var root = try! JSONSerialization.jsonObject(with: Data(contentsOf: sessionFile)) as! [String: Any]
root["day"] = key(-1)
try! JSONSerialization.data(withJSONObject: root).write(to: sessionFile)
let next = Session()
check(next.day == key(-1) && !next.chunks.isEmpty, "yesterday's session is still in the file")
next.prepare(content: content, progress: s3, goal: nil)
check(next.day == key(0) && next.ends.isEmpty && next.words(.review) == 33 && next.words(.fresh) == 10, "today it is made anew")
try! "not json".write(to: sessionFile, atomically: true, encoding: .utf8)
let broken = Session()
broken.prepare(content: content, progress: s3, goal: nil)
check(broken.words(.review) == 33, "an unreadable session file is simply made anew")

print("J. the file")
try! v2.write(to: file, atomically: true, encoding: .utf8)
s = ProgressStore()
check(s.days[key(-1)]?.practice.count == 2, "practice marks of past days are read")
s.mark(food[7], knew: true, way: .understand)
s.flush()
let saved = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
let days = saved["days"] as! [String: [String: Any]]
check((days[key(-1)]?["practice"] as? [String: Bool])?.isEmpty == true && (days[key(-1)]?["sayPractice"] as? [String: Bool])?.isEmpty == true, "and dropped with the first change of a new day")
check((days[key(-1)]?["results"] as? [String: Bool])?.count == 1 && (days[key(-1)]?["sayResults"] as? [String: Bool])?.count == 1 && days[key(-1)]?["practised"] as? Int == 7 && days[key(-1)]?["added"] as? Int == 3, "reviews and counts of past days stay")
check((days[key(0)]?["practice"] as? [String: Bool])?.count == 1, "today's practice marks stay")
check((saved["words"] as? [String: Any])?.count == 8 && (saved["say"] as? [String: Any])?.count == 4 && saved["version"] as? Int == 2, "every word is still in the file")
let backups = (try? fm.contentsOfDirectory(atPath: s.backupDir.path)) ?? []
check(backups.contains("progress \(key(0)).json"), "the day's backup was made first, with everything in it")
if let copy = try? JSONSerialization.jsonObject(with: Data(contentsOf: s.backupDir.appendingPathComponent("progress \(key(0)).json"))) as? [String: Any] {
    let d = copy["days"] as? [String: [String: Any]]
    check((d?[key(-1)]?["practice"] as? [String: Bool])?.count == 2, "the backup still has the practice marks")
}
check(s.streak == 3, "the streak counts the past days as before: \(s.streak)")
for (i, id) in order.filter({ !s.isStarted($0) }).prefix(32).enumerated() { s.mark(id, knew: i % 2 == 0, way: .understand) }
s.flush()
let reread = ProgressStore()
check(reread.startedCount == 8 + 32 && reread.todayLog.practised == 33, "many quick swipes are all on disk after leaving the app: \(reread.startedCount)")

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
replaced.prepare(content: content, progress: s, goal: goal)
if let round = replaced.next { replaced.finish(round, .clean) }
s.resetAll()
replaced.discard()
check(replaced.chunks.isEmpty && Session().chunks.isEmpty, "after a reset the old plan is gone, on disk too")
replaced.prepare(content: content, progress: s, goal: goal)
check(replaced.chunks(.review).isEmpty && !replaced.chunks(.fresh).isEmpty && replaced.doneRounds == 0, "the new plan starts with new words only")
s.flush()

print(failures == 0 ? "ALL \(total) PASSED" : "\(failures) of \(total) FAILED")
exit(failures == 0 ? 0 : 1)
