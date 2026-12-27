import Foundation
import Observation

/// About ten of today's words, learned as one piece: asked one way until a whole pass has no miss,
/// then the other way.
struct SessionChunk: Codable, Identifiable, Hashable {
    enum Kind: String, Codable {
        /// Words with a side that is due.
        case review
        /// Words met for the first time today.
        case fresh
    }

    let id: String
    let kind: Kind
    /// In list order.
    let ids: [String]
    /// The way it is asked first.
    let first: Way

    var ways: [Way] { [first, first == .understand ? .say : .understand] }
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
    var day: String
    var chunks: [SessionChunk]
    var ends: [String: RoundEnd]
}

/// Today's session: the words to know by tonight, in chunks of ten.
///
/// It holds every word with a side that is due and the new words the goal's pace asks for today
/// (ten when no goal is set). Each chunk is asked both ways, and each way is gone through until one
/// whole pass has no miss: the first pass in list order, every later one in a new order, so a missed
/// word comes back among the others and never last. Only a side's first answer of the day moves its
/// plant (`ProgressStore.mark`), everything after that is drilling.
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

    /// New words a day when no goal sets a pace.
    static let paceWithoutGoal = 10
    static let size = WordGroup.size

    private let fileURL: URL

    init() {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("session.json")
        if let data = try? Data(contentsOf: fileURL), let file = try? JSONDecoder().decode(SessionFile.self, from: data) {
            day = file.day
            chunks = file.chunks
            ends = file.ends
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

    func words(_ kind: SessionChunk.Kind) -> Int {
        chunks.filter { $0.kind == kind }.reduce(0) { $0 + $1.ids.count }
    }

    func chunks(_ kind: SessionChunk.Kind) -> [SessionChunk] { chunks.filter { $0.kind == kind } }

    // MARK: Planning

    /// Makes today's chunks, or adds to them. Chunks that exist never change, so the session looks
    /// the same every time it is opened. Words are only ever added: one that became due meanwhile,
    /// one met in a list today, or more new words when the pace went up.
    func prepare(content: Content, progress: ProgressStore, goal: Goal?) {
        let today = ProgressStore.dayKey(.now)
        var changed = false
        if day != today {
            day = today
            chunks = []
            ends = [:]
            changed = true
        }
        var included = Set(chunks.flatMap(\.ids))

        // Reviews: every word with a side that is due, in the order of the lists. Kanji get chunks of their own.
        let due = content.inListOrder(progress.dueIDs.subtracting(included))
        for part in [due.filter { content.wordsByID[$0]?.isKanji != true }, due.filter { content.wordsByID[$0]?.isKanji == true }] where !part.isEmpty {
            add(.review, part, progress)
            included.formUnion(part)
            changed = true
        }

        // New words: the ones met today, and the next ones on the way through the lists up to today's pace.
        let scope: Set<String>? = goal.map { Set($0.scope == .n5 ? content.n5Path : content.wordIDs) }
        let pace = goal.map { $0.plan(for: $0.scope == .n5 ? content.n5Path : content.wordIDs, in: progress).perDay } ?? Self.paceWithoutGoal
        let inScope: (String) -> Bool = { scope?.contains($0) ?? true }
        let planned = Set(chunks(.fresh).flatMap(\.ids))
        let metToday = content.learningOrder.filter { progress.isNewToday($0) }
        let have = planned.union(metToday).filter(inScope).count
        var picked = Set(metToday).subtracting(included)
        var need = pace - have
        if need > 0 {
            for id in content.learningOrder where inScope(id) && !progress.isStarted(id) && !included.contains(id) {
                picked.insert(id)
                need -= 1
                if need == 0 { break }
            }
        }
        if !picked.isEmpty {
            add(.fresh, content.learningOrder.filter(picked.contains), progress)
            changed = true
        }
        if changed { save() }
    }

    /// The next new words on the way through the lists, beyond today's pace. Returns how many were added.
    @discardableResult
    func addFresh(_ count: Int = Session.size, content: Content, progress: ProgressStore) -> Int {
        let included = Set(chunks.flatMap(\.ids))
        let ids = Array(content.learningOrder.lazy.filter { !progress.isStarted($0) && !included.contains($0) }.prefix(count))
        guard !ids.isEmpty else { return 0 }
        add(.fresh, ids, progress)
        save()
        return ids.count
    }

    private func add(_ kind: SessionChunk.Kind, _ ids: [String], _ progress: ProgressStore) {
        var number = chunks(kind).count
        for part in Self.parts(ids) {
            number += 1
            chunks.append(SessionChunk(id: "\(kind.rawValue)-\(number)", kind: kind, ids: part, first: Self.firstWay(kind, part, progress)))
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

    /// The way a chunk is asked first, which is the way it is asked cold. New words: あ → A, after
    /// reading them. Due words: the way more of them are due, and A → あ when it is even. Saying a
    /// word is the harder way, so it is the one to be tested before the word has been seen that day.
    private static func firstWay(_ kind: SessionChunk.Kind, _ ids: [String], _ progress: ProgressStore) -> Way {
        guard kind == .review else { return .understand }
        let understand = ids.filter { progress.isDue($0, .understand) }.count
        let say = ids.filter { progress.isDue($0, .say) }.count
        return understand > say ? .understand : .say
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
        save()
    }

    /// Notes how a round ended. Nil takes the note back.
    func finish(_ round: SessionRound, _ end: RoundEnd?) {
        guard ends[round.id] != end else { return }
        ends[round.id] = end
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(SessionFile(day: day, chunks: chunks, ends: ends)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
