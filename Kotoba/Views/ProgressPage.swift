import Charts
import SwiftUI

/// How far he is: the way through the words with the day it ends, how they have grown, and what the last four weeks were like.
struct ProgressPage: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(StudyTime.self) private var study
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue
    /// Going through every answer takes a moment, so it is done when the page opens and not for each frame.
    @State private var history: History?

    private static let weeks = 28

    private var goal: Goal? { Goal(on: goalOn, noon: goalDay, scope: goalScope) }
    /// The words the page is about: those of the goal, or N5.
    private var ids: [String] { goal?.scope == .all ? content.wordIDs : content.n5Path }

    var body: some View {
        ScrollView {
            if let history {
                VStack(alignment: .leading, spacing: 16) {
                    WayCard(title: goal?.scope == .all ? "All words" : "N5 words", history: history, outlook: Outlook(history, total: ids.count, goal: goal))
                    if history.days.count > 1, history.days.last!.started > 0 { GrowthCard(days: history.days) }
                    if !history.days.isEmpty || !study.days.isEmpty { lastWeeks(history) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .background(PageBackground())
        .navigationTitle("Progress")
        .onAppear(perform: read)
        .onChange(of: progress.clock, read)
    }

    private func read() { history = History(of: ids, in: progress) }

    private func lastWeeks(_ history: History) -> some View {
        // Someone who has only listened so far has no history yet.
        let calendar = Calendar.current
        let recent = history.recent(Self.weeks)
        let days = recent.isEmpty ? (0..<Self.weeks).map { History.Day(date: calendar.date(byAdding: .day, value: $0 - Self.weeks + 1, to: progress.today)!) } : recent
        let time = days.map { study.days[ProgressStore.dayKey($0.date)] ?? StudyTime.Day() }
        let right = days.reduce(0) { $0 + $1.right }, answered = right + days.reduce(0) { $0 + $1.missed }
        return Group {
            Text("Last 4 weeks")
                .font(.rounded(22, .bold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4)
                .padding(.top, 10)
            BarCard(title: "New words", value: "\(days.reduce(0) { $0 + $1.new })", days: days.map(\.date),
                    parts: [.init(name: "New", color: Theme.ube, values: days.map { Double($0.new) })])
            BarCard(title: "Study time", value: Self.time(time.reduce(0) { $0 + $1.total }), days: days.map(\.date),
                    parts: [.init(name: "Words", color: Theme.ube, values: time.map { $0.words / 60 }),
                            .init(name: "Listening", color: Palette.teal.fill, values: time.map { $0.listening / 60 })])
            BarCard(title: "Reviews", value: answered == 0 ? "0" : "\(Int((Double(right) / Double(answered) * 100).rounded()))% known", days: days.map(\.date),
                    parts: [.init(name: "Known", color: Palette.matcha.fill, values: days.map { Double($0.right) }),
                            .init(name: "Missed", color: Palette.persimmon.fill, values: days.map { Double($0.missed) })])
        }
    }

    /// "3 h 20 min", or "20 min".
    static func time(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

// MARK: The way

/// Every word from the first day on, and on at the pace of the last weeks to the day they are all learned.
/// With a goal date its flag stands there, so one sees which comes first.
private struct WayCard: View {
    let title: String
    let history: History
    let outlook: Outlook

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(15, .semibold)).foregroundStyle(Theme.ink2)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(outlook.started)").font(.rounded(34, .bold)).foregroundStyle(Theme.ink)
                        Text("of \(outlook.total.formatted())").font(.rounded(17, .semibold)).foregroundStyle(Theme.ink2)
                    }
                    .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                NavigationLink(value: Route.settings) { status }
                    .buttonStyle(.plain)
            }
            if let first = history.days.first?.date, outlook.started > 0 {
                chart(from: first)
            } else {
                ThinBar(value: 0, color: Theme.ube)
            }
        }
        .card()
    }

    /// Whether he is on track. A tap leads to the date.
    @ViewBuilder private var status: some View {
        switch outlook.status {
        case .onTrack: chip("On track", "checkmark", text: Palette.matcha.deep, fill: Palette.matcha.tint)
        case .behind(let days?) where days < 100: chip("\(days) \(days == 1 ? "day" : "days") behind", nil, text: Theme.sunInk, fill: Theme.sun)
        case .behind: chip("Behind", nil, text: Theme.sunInk, fill: Theme.sun)
        case nil: chip(outlook.goal.map { Self.label($0) } ?? "Set a date", outlook.goal == nil ? "flag" : "flag.fill", text: Theme.ubeDeep, fill: Theme.ubeTint)
        }
    }

    private func chip(_ name: String, _ symbol: String?, text: Color, fill: Color) -> some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
            Text(name).font(.rounded(14, .bold))
        }
        .foregroundStyle(text)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Capsule().fill(fill))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private struct Point: Identifiable {
        let date: Date
        let words: Double
        var id: Date { date }
    }

    private func chart(from first: Date) -> some View {
        let calendar = Calendar.current
        let today = history.days.last!.date
        let total = Double(outlook.total), started = Double(outlook.started)
        // At a very slow pace the end is years away. Then the line just leads out of the picture.
        let limit = max(calendar.date(byAdding: .year, value: 2, to: today)!, outlook.goal ?? today)
        let ready = outlook.ready.flatMap { $0 <= limit ? $0 : nil }
        var ahead: [Point] = []
        if let end = outlook.lastNew, end > today || outlook.started < outlook.total {
            let share = min(limit.timeIntervalSince(today) / max(end.timeIntervalSince(today), 86400), 1)
            ahead = [Point(date: today, words: started), Point(date: min(max(end, today), limit), words: started + (total - started) * share)]
            if let ready { ahead.append(Point(date: ready, words: total)) }
        }
        let end = max([ahead.last?.date, outlook.goal].compactMap { $0 }.max() ?? today, calendar.date(byAdding: .day, value: 7, to: first)!)
        return Chart {
            ForEach(history.days) { day in
                AreaMark(x: .value("Day", day.date), y: .value("Words", day.started))
                    .foregroundStyle(Theme.ubeTint)
                LineMark(x: .value("Day", day.date), y: .value("Words", day.started), series: .value("Line", "Started"))
                    .foregroundStyle(Theme.ube)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            ForEach(ahead) { point in
                LineMark(x: .value("Day", point.date), y: .value("Words", point.words), series: .value("Line", "Ahead"))
                    .foregroundStyle(Theme.ube)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [1, 6]))
            }
            if let goal = outlook.goal {
                RuleMark(x: .value("Goal", goal))
                    .foregroundStyle(Theme.ink3)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .annotation(position: .bottom, spacing: 5, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Label(Self.label(goal), systemImage: "flag.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.rounded(12, .bold))
                            .foregroundStyle(Theme.ink2)
                    }
            }
            PointMark(x: .value("Day", today), y: .value("Words", started))
                .foregroundStyle(Theme.ube)
                .symbolSize(70)
            if let ready {
                PointMark(x: .value("Day", ready), y: .value("Words", total))
                    .foregroundStyle(Theme.ube)
                    .symbolSize(70)
                    .annotation(position: .top, spacing: 5, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text(Self.label(ready))
                            .font(.rounded(12, .bold))
                            .foregroundStyle(Theme.ubeDeep)
                    }
            }
        }
        .chartXScale(domain: first...end)
        .chartYScale(domain: 0...total)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        // The top line is every word: that is where the way leads.
        .chartPlotStyle { plot in
            plot.overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .frame(height: 150)
        .padding(.trailing, 5)
        // The dates stand above and below the picture.
        .padding(.top, ready == nil ? 0 : 12)
        .padding(.bottom, outlook.goal == nil ? 0 : 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([
            "\(outlook.started) of \(outlook.total) words started",
            ready.map { "at this pace all learned by \(Self.label($0))" },
            outlook.goal.map { "goal \(Self.label($0))" },
        ].compactMap { $0 }.joined(separator: ", "))
    }

    /// A day, with its year when it isn't this one.
    private static func label(_ day: Date) -> String {
        Calendar.current.isDate(day, equalTo: .now, toGranularity: .year) ? Goal.label(day) : day.formatted(.dateTime.day().month(.abbreviated).year())
    }
}

// MARK: How they grow

/// The words started and those that have grown to a bud or a flower, from the first day until today.
private struct GrowthCard: View {
    let days: [History.Day]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 28) {
                number("Known", days.last!.known, Palette.matcha.fill)
                number("Started", days.last!.started, Theme.ube)
            }
            Chart(days) { day in
                AreaMark(x: .value("Day", day.date), y: .value("Started", day.started), series: .value("Kind", "Started"), stacking: .unstacked)
                    .foregroundStyle(Theme.ubeTint)
                LineMark(x: .value("Day", day.date), y: .value("Started", day.started), series: .value("Kind", "Started"))
                    .foregroundStyle(Theme.ube)
                AreaMark(x: .value("Day", day.date), y: .value("Known", day.known), series: .value("Kind", "Known"), stacking: .unstacked)
                    .foregroundStyle(Palette.matcha.tint)
                LineMark(x: .value("Day", day.date), y: .value("Known", day.known), series: .value("Kind", "Known"))
                    .foregroundStyle(Palette.matcha.fill)
            }
            .chartXScale(domain: days.first!.date...days.last!.date)
            .chartXAxis { dayAxis(days.count) }
            .chartYAxis { numberAxis() }
            .frame(height: 170)
            .accessibilityLabel("Known and started words, day by day")
        }
        .card()
    }

    private func number(_ name: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(name).font(.rounded(15, .semibold)).foregroundStyle(Theme.ink2)
            }
            Text("\(value)").font(.rounded(26, .bold)).monospacedDigit().foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Day by day

/// One bar for each day.
private struct BarCard: View {
    struct Part: Identifiable {
        let name: String
        let color: Color
        let values: [Double]
        var id: String { name }
    }

    let title: String
    let value: String
    let days: [Date]
    let parts: [Part]

    var body: some View {
        let top = days.indices.map { i in parts.reduce(0) { $0 + $1.values[i] } }.max() ?? 0
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.rounded(17, .semibold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text(value).font(.rounded(17, .bold)).monospacedDigit().foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .combine)
            Chart {
                ForEach(parts) { part in
                    ForEach(days.indices, id: \.self) { i in
                        BarMark(x: .value("Day", days[i], unit: .day), y: .value(title, part.values[i]), width: .ratio(0.7))
                            .foregroundStyle(part.color)
                            .cornerRadius(2)
                    }
                }
            }
            // A few single words don't fill the card.
            .chartYScale(domain: 0...max(top, 5))
            .chartXAxis { dayAxis(days.count) }
            .chartYAxis { numberAxis() }
            .frame(height: 110)
            .accessibilityLabel("\(title), day by day")
            if parts.count > 1 {
                HStack(spacing: 16) {
                    ForEach(parts) { part in
                        HStack(spacing: 6) {
                            Circle().fill(part.color).frame(width: 9, height: 9)
                            Text(part.name).font(.rounded(13, .semibold)).foregroundStyle(Theme.ink2)
                        }
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .card()
    }
}

/// A few dates under the days.
@AxisContentBuilder private func dayAxis(_ count: Int) -> some AxisContent {
    AxisMarks(values: .automatic(desiredCount: min(count, 4))) { _ in
        AxisValueLabel(format: .dateTime.day().month(.abbreviated), collisionResolution: .greedy)
            .font(.rounded(12, .medium))
            .foregroundStyle(Theme.ink2)
    }
}

/// Two or three numbers on the right, each with its line. They are equally wide, so the same day is at the same place in every chart.
@AxisContentBuilder private func numberAxis() -> some AxisContent {
    AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
        AxisGridLine().foregroundStyle(Theme.line)
        AxisValueLabel {
            // A nought would stand on the last date.
            if let number = value.as(Double.self), number > 0 {
                Text("\(Int(number))").font(.rounded(12, .medium)).monospacedDigit().foregroundStyle(Theme.ink2)
                    .frame(width: 32, alignment: .leading)
            }
        }
    }
}

private extension View {
    func card() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
    }
}
