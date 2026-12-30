import SwiftUI

/// Today is the garden: every started word as a plant on one hillside, a bed for each list (N5 lists in
/// front, the extra topic lists behind them) and a cherry tree for the kanji. Over it only the greeting
/// and the day's words with their button. A tap on a bed says which list it is.
struct TodayView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Session.self) private var session
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue
    @AppStorage(Session.dayKey) private var dayWords = Session.usualDay
    /// The list of the bed that was tapped.
    @State private var selected: String?
    @State private var opened = Date.now
    /// Where the onigiri stands. It catches up with the day when the garden is in sight again.
    @State private var walked: Double?
    @Environment(\.colorScheme) private var scheme

    /// Nothing moves while the garden is out of sight, or when the phone is set to reduce motion.
    private var still: Bool {
        reduceMotion || scenePhase != .active || router.tab != .today || !router.todayPath.isEmpty || router.playerOpen
    }

    /// How long the garden has been moving.
    private func time(at date: Date) -> Double { Still.isOn ? 0 : date.timeIntervalSince(opened) }

    private var goal: Goal? { Goal(on: goalOn, noon: goalDay, scope: goalScope) }

    var body: some View {
        // Read again when the app comes back, so the sky follows the time of day.
        _ = progress.clock
        let part = Daypart.now
        let garden = Garden(n5: content.n5Lists, more: content.moreLists, kanji: content.kanjiLists.first) { progress.topLevel($0) }
        return ZStack(alignment: .top) {
            picture(garden, part)
                .ignoresSafeArea()
            top(garden, part)
                .padding(.horizontal, 20)
                .padding(.top, -7)
        }
        .safeAreaInset(edge: .bottom) {
            card
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
        .toolbar(.hidden, for: .navigationBar)
        // The day's words are chosen when the page shows, and again after midnight.
        .onAppear {
            prepare()
            if walked == nil { walked = session.walked }
        }
        .onChange(of: progress.clock, prepare)
        .onChange(of: router.todayPath.isEmpty) { _, home in if home { walk() } }
        .onChange(of: session.day) { walk() }
    }

    private func prepare() {
        session.prepare(content: content, progress: progress, goal: goal, words: dayWords)
    }

    /// Once the page has slid back into place.
    private func walk() {
        let share = session.walked
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 2.2).delay(0.5)) { walked = share }
    }

    // MARK: The garden

    private func picture(_ garden: Garden, _ part: Daypart) -> some View {
        let night = scheme == .dark
        return GeometryReader { geo in
            let fit = GardenFit(geo.size)
            ZStack {
                GardenSky(part: part, night: night)
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { frame in
                    GardenClouds(time: time(at: frame.date), night: night)
                }
                GardenGround(garden: garden)
                    // Moonlight: the same hill, blue and dark.
                    .colorMultiply(Theme.overGarden)
                if night { GardenGlow(garden: garden) }
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { frame in
                    let time = time(at: frame.date)
                    ZStack {
                        GardenPlants(garden: garden, time: time, butterflies: part != .evening && !night, night: night)
                        if night { Fireflies(time: time) }
                    }
                }
                GardenMarkers(garden: garden, selected: selected)
                    .colorMultiply(Theme.overMarkers)
                Walker(share: walked ?? session.walked, fit: fit, night: night)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                let hit = pick(at: fit.onHill(tap.location), in: garden)
                withAnimation(.snappy(duration: 0.25)) { selected = hit == selected ? nil : hit }
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your garden: \(garden.planted) \(garden.planted == 1 ? "word" : "words") planted, \(garden.flowering) in flower")
    }

    /// The list whose bed, or the kanji list whose tree, is at this place on the hillside.
    private func pick(at p: CGPoint, in garden: Garden) -> String? {
        let beds = garden.beds
        if let bed = beds.first(where: { $0.plot.outline().contains(p) }) { return bed.id }
        // A finger is wider than the grass between two beds.
        let near = StrokeStyle(lineWidth: 12, lineJoin: .round)
        if let bed = beds.first(where: { $0.plot.outline().strokedPath(near).contains(p) }) { return bed.id }
        if let kanji = garden.kanji, Hillside.treeArea.contains(p) { return kanji.id }
        return nil
    }

    private func picked(_ garden: Garden) -> (list: WordList, planted: Int)? {
        guard let selected else { return nil }
        if let bed = garden.beds.first(where: { $0.id == selected }) { return (bed.list, bed.planted) }
        if let kanji = garden.kanji, kanji.id == selected { return (kanji, garden.blossoms.count) }
        return nil
    }

    // MARK: Over it

    private func greeting(_ part: Daypart) -> String {
        switch part {
        case .morning: "おはよう"
        case .day: "こんにちは"
        case .evening: "こんばんは"
        }
    }

    private func top(_ garden: Garden, _ part: Daypart) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if let pick = picked(garden) {
                Button {
                    router.open(.list(pick.list.id))
                } label: {
                    HStack(spacing: 10) {
                        ListIcon(list: pick.list, size: 32)
                        Text(pick.list.title)
                            .font(.rounded(16, .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("\(pick.planted)/\(pick.list.words.count)")
                            .font(.rounded(14, .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink2)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.ink3)
                    }
                    .padding(.leading, 7)
                    .padding(.trailing, 14)
                    .frame(height: 46)
                    .background(Capsule().fill(Theme.card.opacity(0.94)))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the list")
                .transition(.opacity)
            } else {
                Text(greeting(part))
                    .font(.kana(25))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .transition(.opacity)
                if progress.streak >= 2 {
                    Sticker(text: "\(progress.streak)-day streak")
                        .fixedSize()
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                button("chart.bar.xaxis", "Progress", .progress)
                button("gearshape", "Settings", .settings)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .frame(height: 46)
    }

    private func button(_ symbol: String, _ name: String, _ route: Route) -> some View {
        NavigationLink(value: route) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
    }

    /// The day's words and the one button. Once they are done it offers more.
    @ViewBuilder private var card: some View {
        let finished = session.next == nil
        let more = !finished || session.hasMore(content: content, progress: progress)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 9) {
                if finished {
                    Text("よくできました")
                        .font(.kana(19))
                        .foregroundStyle(Theme.ink)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(session.ids.count)").font(.rounded(30, .bold)).foregroundStyle(Theme.ink)
                        Text(session.ids.count == 1 ? "word" : "words").font(.rounded(17, .semibold)).foregroundStyle(Theme.ink2)
                    }
                    if session.share > 0 { ThinBar(value: session.share, color: Theme.ube) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if more {
                Button {
                    if finished { session.addMore(content: content, progress: progress, goal: goal) }
                    router.open(.session)
                } label: {
                    Text(finished ? "Keep going" : (session.share > 0 ? "Continue" : "Start"))
                        .font(.rounded(17, .bold))
                        .foregroundStyle(finished ? Theme.ubeDeep : Theme.onFill)
                        .padding(.horizontal, 26)
                        .frame(height: 52)
                        .background(Capsule().fill(finished ? Theme.ubeTint : Theme.ube))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 22)
        .padding(.trailing, 12)
        .frame(height: 76)
        .background(Capsule().fill(Theme.card.opacity(0.96)))
        .shadow(color: Theme.ink.opacity(0.14), radius: 14, y: 4)
    }
}
