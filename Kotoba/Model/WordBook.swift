import Foundation

/// What the app has counted for one word, both ways (あ → A and A → あ) together.
/// Nothing in here is saved by itself: it is read from the plants in `ProgressStore`.
struct WordRecord: Equatable {
    /// Review answers so far. Practice in a list isn't counted.
    let reviews: Int
    /// Of those, missed.
    let misses: Int
    /// The weaker of the sides that are started.
    let level: Int
    /// Whole days since the word was last answered or practised. 0: today.
    let daysSinceSeen: Int
    /// Whole days until the next review, whichever side comes first. 0 or less: due.
    let daysUntilDue: Int
    /// Missed at least `hardMisses` times in the last three reviews of one way. Known twice in a row it
    /// isn't hard any more.
    let isHard: Bool

    static let hardMisses = 2
    /// Bud: from here on a word counts as grown.
    static let grownLevel = 3
}

/// Which words the All words page shows.
enum WordFilter: String, CaseIterable, Identifiable {
    case all, hard, small, grown, fresh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .hard: "Hard"
        case .small: "Seeds & sprouts"
        case .grown: "Buds & flowers"
        case .fresh: "Not started"
        }
    }

    /// For the Listen tab, which names its source in kana too.
    var kana: String {
        switch self {
        case .all: "ぜんぶの ことば"
        case .hard: "むずかしい ことば"
        case .small: "たねと め"
        case .grown: "つぼみと はな"
        case .fresh: "あたらしい ことば"
        }
    }

    /// Seeds, sprouts and young plants are small. Buds, flowers and full blooms are grown.
    func holds(_ record: WordRecord?) -> Bool {
        switch self {
        case .all: true
        case .hard: record?.isHard == true
        case .small: record.map { $0.level < WordRecord.grownLevel } ?? false
        case .grown: record.map { $0.level >= WordRecord.grownLevel } ?? false
        case .fresh: record == nil
        }
    }
}

/// The order of the All words page.
enum WordSort: String, CaseIterable, Identifiable {
    case list, missed, unseen, due

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: "List order"
        case .missed: "Most missed"
        case .unseen: "Longest not seen"
        case .due: "Due soonest"
        }
    }
}

enum WordBook {
    /// The words of `ordered` that pass the filter, in the chosen order. `ordered` is the order of the
    /// lists: it is kept as it is for "List order" and settles every tie in the other orders, so words
    /// that haven't been started always come last, in the order of their lists.
    static func ids(_ ordered: [String], filter: WordFilter, sort: WordSort, records: [String: WordRecord]) -> [String] {
        let kept = ordered.filter { filter.holds(records[$0]) }
        guard sort != .list else { return kept }
        let rows = kept.enumerated().map { (place: $0.offset, id: $0.element, record: records[$0.element]) }
        return rows.sorted { a, b in
            switch (a.record, b.record) {
            case (nil, nil): return a.place < b.place
            case (nil, _): return false
            case (_, nil): return true
            case let (x?, y?):
                switch sort {
                case .missed:
                    if x.misses != y.misses { return x.misses > y.misses }
                    // The same number of misses in fewer reviews is the weaker word.
                    if x.misses > 0, x.reviews != y.reviews { return x.reviews < y.reviews }
                case .unseen:
                    if x.daysSinceSeen != y.daysSinceSeen { return x.daysSinceSeen > y.daysSinceSeen }
                case .due:
                    if x.daysUntilDue != y.daysUntilDue { return x.daysUntilDue < y.daysUntilDue }
                case .list:
                    break
                }
                return a.place < b.place
            }
        }.map(\.id)
    }

    /// How many words of `ordered` each filter holds.
    static func counts(_ ordered: [String], records: [String: WordRecord]) -> [WordFilter: Int] {
        var out: [WordFilter: Int] = [:]
        for id in ordered {
            let record = records[id]
            for filter in WordFilter.allCases where filter.holds(record) {
                out[filter, default: 0] += 1
            }
        }
        return out
    }

    /// The few characters under a word's plant: what the chosen order or filter is about.
    /// Misses for "Hard" and "Most missed", days for the two orders by date.
    static func note(_ record: WordRecord?, filter: WordFilter, sort: WordSort) -> (text: String, warns: Bool)? {
        guard let record else { return nil }
        switch sort {
        case .unseen:
            return (record.daysSinceSeen <= 0 ? "today" : "\(record.daysSinceSeen)d", false)
        case .due:
            return (record.daysUntilDue <= 0 ? "due" : "\(record.daysUntilDue)d", false)
        case .missed, .list:
            guard sort == .missed || filter == .hard, record.misses > 0 else { return nil }
            return ("\(record.misses)×", true)
        }
    }
}
