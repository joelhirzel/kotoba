import Foundation

/// A date by which every word should be learned, and what that asks of each day.
///
/// New words have to end three weeks before the date. A word is reviewed 1, 2, 5 and 12 days after its
/// first meeting before it flowers, and a missed one starts over, so the last weeks are for review only.
/// The goal only sets a pace: it never limits what can be learned on a day.
struct Goal: Equatable {
    enum Scope: String, CaseIterable, Identifiable {
        /// The N5 words: rounds 1 to 3 of the N5 lists.
        case n5
        /// Every word list: the N5 lists with their extra words, and the extra topic lists. Kanji aren't counted.
        case all

        var id: String { rawValue }
    }

    /// Days before the date that are for review only.
    static let reviewDays = 21

    // Where Settings keeps the goal.
    static let onKey = "goal.on"
    static let dayKey = "goal.day"
    static let scopeKey = "goal.scope"

    /// Noon of the goal day. Noon, so that the day stays the same after a move between time zones.
    let noon: Date
    let scope: Scope

    /// The goal as saved in Settings, nil when none is set.
    init?(on: Bool, noon: Double, scope: String) {
        guard on, noon > 0 else { return nil }
        self.noon = Date(timeIntervalSinceReferenceDate: noon)
        self.scope = Scope(rawValue: scope) ?? .n5
    }

    /// The value to save for a day picked in Settings.
    static func noon(of day: Date, calendar: Calendar = .current) -> Double {
        calendar.startOfDay(for: day).addingTimeInterval(12 * 3600).timeIntervalSinceReferenceDate
    }

    /// Where things stand today.
    struct Plan: Equatable {
        /// The goal day.
        let day: Date
        /// The last day for new words: three weeks before the goal day.
        let lastNewDay: Date
        let total: Int
        /// Words not met yet.
        let left: Int
        /// Words of the goal met for the first time today.
        let newToday: Int
        /// Days for new words, today included. 0 once the last day has passed.
        let daysForNew: Int
        /// New words a day that get there, counted from this morning. 0 when there are no days left for them.
        let perDay: Int
        /// Days until the goal day. Negative once it has passed.
        let daysToGoal: Int
    }

    /// The pace for the words with these ids. It is worked out again every day from what is left,
    /// so a slow week raises it and a fast one lowers it.
    func plan(for ids: [String], in progress: ProgressStore, calendar: Calendar = .current) -> Plan {
        let today = progress.today
        let day = calendar.startOfDay(for: noon)
        let lastNewDay = calendar.date(byAdding: .day, value: -Self.reviewDays, to: day) ?? day
        var left = 0, newToday = 0
        for id in ids {
            if !progress.isStarted(id) {
                left += 1
            } else if progress.isNewToday(id) {
                newToday += 1
            }
        }
        let daysForNew = max(0, (calendar.dateComponents([.day], from: today, to: lastNewDay).day ?? 0) + 1)
        return Plan(
            day: day,
            lastNewDay: lastNewDay,
            total: ids.count,
            left: left,
            newToday: newToday,
            daysForNew: daysForNew,
            perDay: daysForNew > 0 ? (left + newToday + daysForNew - 1) / daysForNew : 0,
            daysToGoal: calendar.dateComponents([.day], from: today, to: day).day ?? 0
        )
    }

    /// A day as the app writes it: "11 Mar".
    static func label(_ day: Date) -> String {
        day.formatted(.dateTime.day().month(.abbreviated))
    }
}
