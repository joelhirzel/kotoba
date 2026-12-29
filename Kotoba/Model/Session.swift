import Foundation
import Observation

/// About ten of today's words, on one page. Reviews are asked the one way they need, new words both ways.
/// The last page has all of them together.
struct SessionChunk: Codable, Identifiable, Hashable {
    enum Kind: String, Codable {
        /// Words with a side that is due.
        case review
        /// Words met for the first time today.
        case fresh
        /// Every word of the chunks before it once more, when there was more than one.
        case all
    }

    let id: String
    let kind: Kind
    /// In list order.
    let ids: [String]
    /// The way it is asked first.
    let first: Way

    var ways: [Way] { kind != .fresh ? [first] : [first, first == .understand ? .say : .understand] }
}

/// One chunk asked one way.
struct SessionRound: Hashable, Identifiable {
    let chunk: SessionChunk
    let way: Way

    var id: String { chunk.id + "|" + way.rawValue }
    var isFirst: Bool { way == chunk.first }
}

/// How a round ended today.
enum RoundEnd: String, Codable {
    /// A whole pass without a miss.
    case clean
    /// Moved on with words still missed.
    case left
}

private struct SessionFile: Codable {
    /// Counts up when the plan is made in a new way, so a day begun with the old rules is planned again.
    static let current = 2

    var rules: Int?
    var day: String
    var chunks: [SessionChunk]
    var ends: [String: RoundEnd]
    var known: Set<String>?
    var planned: Int?
}

/// Today's session: a small number of words, the same every day, and more whenever he likes.
///
/// It takes the due words that need it most and fills up with new ones. Whatever doesn't fit waits, so
/// a week off never comes back as one huge day. The plan is made once, when the day's first page opens,
/// and doesn't grow by itself after that.
///
/// A review is asked one way. Whoever misses words goes over just those, in their places, with the
/// others left open. New words are learned as a whole chunk, both ways, in a new order after each miss.
/// Only a side's first answer of the day counts for its plant (`ProgressStore.mark`).
///
/// In the end all words of the day come once more on one page. Right after its own chunk a word is still
/// fresh in mind; with the others in between it has to be remembered. A miss there brings it back tomorrow.
///
/// What is kept here is only today's plan and how far it got, so the session can be left and picked
/// up again. It is made again every morning from the progress file, which stays the one record.
@Observable
final class Session {
    /// The day these chunks were made for, as `ProgressStore.dayKey` writes it.
    private(set) var day = ""
    private(set) var chunks: [SessionChunk] = []
    /// How each finished round ended, by round id.
    private(set) var ends: [String: RoundEnd] = [:]
    /// New words he knew at first sight. They aren't asked.
    private(set) var known: Set<String> = []
    /// How many chunks the day began with. The rest came with "Keep going".
    private var planned = 0

    /// Words a day, chosen in Settings.
    static let dayKey = "day.words"
    static let daySizes = [10, 20, 30, 40]
    static let usualDay = 20
    /// How many of them may be new.
    static func freshLimit(_ words: Int) -> Int { max(words / 4, 1) }
    static let size = WordGroup.size

    private let fileURL: URL

    init() {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("session.json")
        if let data = try? Data(contentsOf: fileURL), let file = try? JSONDecoder().decode(SessionFile.self, from: data),
           file.rules == SessionFile.current {
            day = file.day
            chunks = file.chunks
            ends = file.ends
            known = file.known ?? []
            planned = file.planned ?? chunks.count
        }
    }

    // MARK: Reading

    /// Every chunk both ways, in the order they are gone through.
    var rounds: [SessionRound] {
        chunks.flatMap { chunk in chunk.ways.map { SessionRound(chunk: chunk, way: $0) } }
    }

    func end(of round: SessionRound) -> RoundEnd? { ends[round.id] }

    /// The first round that hasn't ended, nil when all have.
    var next: SessionRound? { rounds.first { ends[$0.id] == nil } }

    /// The round a chunk goes on with: the first way that hasn't ended, or the first way again.
    func round(in chunk: SessionChunk) -> SessionRound {
        let way = chunk.ways.first { ends[SessionRound(chunk: chunk, way: $0).id] == nil } ?? chunk.first
        return SessionRound(chunk: chunk, way: way)
    }

    var doneRounds: Int { rounds.filter { ends[$0.id] != nil }.count }

    /// Every round has ended. False while there is nothing to do.
    var isDone: Bool { !chunks.isEmpty && next == nil }

    /// Every word of today, in the order of the chunks.
    var ids: [String] { chunks.filter { $0.kind != .all }.flatMap(\.ids) }

    /// How much of today is done, 0 to 1.
    var share: Double { rounds.isEmpty ? 0 : Double(doneRounds) / Double(rounds.count) }

    /// How much of the words the day began with is done, 0 to 1. Keeping going never takes any of it back.
    var walked: Double {
        let own = chunks.prefix(planned).flatMap { chunk in chunk.ways.map { SessionRound(chunk: chunk, way: $0) } }
        return own.isEmpty ? 0 : Double(own.filter { ends[$0.id] != nil }.count) / Double(own.count)
    }

    func chunks(_ kind: SessionChunk.Kind) -> [SessionChunk] { chunks.filter { $0.kind == kind } }

    /// The words of a chunk that are asked: all but the new ones he knew at first sight.
    func asked(in chunk: SessionChunk) -> [String] { chunk.ids.filter { !known.contains($0) } }

    /// The way a word is asked on a page. On the last page that is the way it was asked today, and for
    /// a new word A → あ, the harder one.
    func way(of id: String, in round: SessionRound) -> Way {
        guard round.chunk.kind == .all, let own = chunks.first(where: { $0.kind != .all && $0.ids.contains(id) }) else { return round.way }
        return own.ways.last ?? round.way
    }

    // MARK: Planning

    /// Makes today's chunks, once a day: at most `words` words, the due ones first. New words fill what
    /// is left, up to `freshLimit`, and wait while more is due than fits into the day.
    func prepare(content: Content, progress: ProgressStore, goal: Goal?, words: Int) {
        let today = ProgressStore.dayKey(.now)
        guard day != today else { return }
        day = today
        chunks = []
        ends = [:]
        known = []
        let due = progress.dueIDs
        let picked = Self.mostUrgent(due, words, day: today, progress)
        addReviews(picked, content, progress) { progress.dueWay($0) }
        if due.count <= words {
            // What he met in a list today counts as new, too.
            let metToday = progress.startedIDs.filter { progress.isNewToday($0) }.count
            addFresh(min(words - picked.count, Self.freshLimit(words) - metToday), content, progress, goal)
        }
        addAll(since: 0, content)
        planned = chunks.count
        save()
    }

    /// "Keep going": about ten more. What is still due comes first, then a few new words, then words of
    /// the coming days that are far enough along. Returns how many there were.
    @discardableResult
    func addMore(content: Content, progress: ProgressStore, goal: Goal?) -> Int {
        let before = ids.count, pages = chunks.count
        let due = Self.mostUrgent(progress.dueIDs.subtracting(ids), Self.size, day: day, progress)
        addReviews(due, content, progress) { progress.dueWay($0) }
        addFresh(min(Self.size - due.count, Self.freshLimit(Self.usualDay)), content, progress, goal)
        let room = Self.size - (ids.count - before)
        if room > 0 {
            let planned = Set(ids)
            let soonest = progress.early.filter { !planned.contains($0.key) }.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
            addReviews(soonest.prefix(room).map(\.key), content, progress) { progress.earlyWay($0) }
        }
        addAll(since: pages, content)
        save()
        return ids.count - before
    }

    /// Whether "Keep going" would find anything.
    func hasMore(content: Content, progress: ProgressStore) -> Bool {
        let planned = Set(ids)
        return content.learningOrder.contains { !progress.isStarted($0) && !planned.contains($0) }
            || !progress.dueIDs.isSubset(of: planned)
            || progress.early.keys.contains { !planned.contains($0) }
    }

    /// The due words that need it most (`ProgressStore.urgency`). Between equals the day decides, so it
    /// isn't always the first list that gets the place.
    private static func mostUrgent(_ ids: Set<String>, _ count: Int, day: String, _ progress: ProgressStore) -> [String] {
        func turn(_ id: String) -> UInt64 {
            (day + id).utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        }
        return ids.map { (id: $0, urgency: progress.urgency($0), turn: turn($0)) }
            .sorted { $0.urgency != $1.urgency ? $0.urgency > $1.urgency : $0.turn < $1.turn }
            .prefix(count).map(\.id)
    }

    /// Reviews by the way they are asked, A → あ first, in the order of the lists. Kanji get chunks of their own.
    private func addReviews(_ ids: [String], _ content: Content, _ progress: ProgressStore, way: (String) -> Way?) {
        let ordered = content.inListOrder(Set(ids))
        for kanji in [false, true] {
            for side in [Way.say, .understand] {
                add(.review, ordered.filter { (content.wordsByID[$0]?.isKanji == true) == kanji && way($0) == side }, side)
            }
        }
    }

    /// The next words on the way through the lists. With a goal for N5 it stays with the N5 words while there are any.
    private func addFresh(_ count: Int, _ content: Content, _ progress: ProgressStore, _ goal: Goal?) {
        guard count > 0 else { return }
        let planned = Set(ids)
        let new = content.learningOrder.filter { !progress.isStarted($0) && !planned.contains($0) }
        let n5 = goal?.scope == .n5 ? Set(content.n5Path) : []
        let first = new.filter(n5.contains)
        add(.fresh, Array((first.isEmpty ? new : first).prefix(count)), .understand)
    }

    /// The page with everything together. A single chunk was only just gone through: it gets none.
    private func addAll(since start: Int, _ content: Content) {
        let own = chunks[start...]
        guard own.count > 1 else { return }
        chunks.append(SessionChunk(id: "all-\(chunks(.all).count + 1)", kind: .all, ids: content.inListOrder(Set(own.flatMap(\.ids))), first: .say))
    }

    private func add(_ kind: SessionChunk.Kind, _ ids: [String], _ first: Way) {
        var number = chunks(kind).count
        for part in Self.parts(ids) {
            number += 1
            chunks.append(SessionChunk(id: "\(kind.rawValue)-\(number)", kind: kind, ids: part, first: first))
        }
    }

    /// At most ten in a chunk, cut into equal parts: twelve words are six and six, not ten and two.
    /// So every round fits on one screen, and no chunk is too short for other words to come in between.
    static func parts(_ ids: [String]) -> [[String]] {
        guard !ids.isEmpty else { return [] }
        let count = (ids.count + size - 1) / size
        let base = ids.count / count
        let longer = ids.count % count
        var out: [[String]] = []
        var at = 0
        for i in 0..<count {
            let n = base + (i < longer ? 1 : 0)
            out.append(Array(ids[at..<at + n]))
            at += n
        }
        return out
    }

    /// The same words in an order that differs from the one on screen, and from list order when there
    /// are enough words for that. Two words only have two orders: they simply change places.
    static func mixed(_ ids: [String], after shown: [String]) -> [String] {
        guard ids.count > 1 else { return ids }
        if ids.count == 2 {
            let turned = Array(ids.reversed())
            return shown == turned ? ids : turned
        }
        var next = ids.shuffled()
        while next == ids || next == shown { next = ids.shuffled() }
        return next
    }

    // MARK: Changing

    /// Forgets today's plan, after progress was reset or restored: the chunks belong to what was there
    /// before. The next `prepare` makes them again.
    func discard() {
        day = ""
        chunks = []
        ends = [:]
        known = []
        planned = 0
        save()
    }

    /// A new word he knows already, seen while reading through the new words. `progress` keeps it as a
    /// bud, back in a week. The same again takes it back.
    func toggleKnown(_ id: String, progress: ProgressStore) {
        if known.remove(id) != nil {
            progress.forget(id)
        } else {
            known.insert(id)
            progress.markKnown([id])
        }
        save()
    }

    /// Notes how a round ended. Nil takes the note back.
    func finish(_ round: SessionRound, _ end: RoundEnd?) {
        guard ends[round.id] != end else { return }
        ends[round.id] = end
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(SessionFile(rules: SessionFile.current, day: day, chunks: chunks, ends: ends, known: known, planned: planned)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
