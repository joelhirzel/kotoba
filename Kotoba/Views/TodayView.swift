import SwiftUI

struct TodayView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                reviewCard
                newWordsCard
                listsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .background(Theme.cream)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }

    // MARK: Greeting

    private func greeting(_ part: Daypart) -> (kana: String, en: String) {
        switch part {
        case .morning: ("おはよう", "Good morning, Joel")
        case .day: ("こんにちは", "Hello, Joel")
        case .evening: ("こんばんは", "Good evening, Joel")
        }
    }

    private var header: some View {
        let part = Daypart.now
        let greeting = greeting(part)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text(greeting.kana)
                    .font(.kana(32))
                    .foregroundStyle(Theme.ink)
                Text(greeting.en)
                    .font(.rounded(17, .semibold))
                    .foregroundStyle(Theme.ink2)
                if progress.streak >= 2 {
                    Sticker(text: "\(progress.streak)-day streak")
                        .padding(.top, 6)
                }
            }
            Spacer()
            Onigiri(size: 92)
                .rotationEffect(.degrees(5))
        }
        .padding(.top, 8)
        .padding(.bottom, Sky.ground)
        .background {
            // Edge to edge, and up behind the status bar.
            Sky(part: part)
                .padding(.horizontal, -20)
                .padding(.top, -Sky.rise)
        }
    }

    // MARK: Review

    private var doneToday: Int { progress.reviewedToday.count }
    private var dueNow: Int { progress.dueIDs.count }
    private var totalToday: Int { doneToday + dueNow }

    /// Once nothing is due: on to the words of the coming days that are far enough along.
    private func aheadLink(_ early: Int) -> some View {
        NavigationLink(value: Route.reviewAhead) {
            Text("Review ahead")
        }
        .buttonStyle(PillButtonStyle(fill: .white.opacity(0.2), text: .white))
        .accessibilityHint("\(early) words of the coming days can be reviewed now")
    }

    private var reviewCard: some View {
        // Only asked for once today's words are done.
        let early = dueNow == 0 ? progress.early.count : 0
        return VStack(alignment: .leading, spacing: 14) {
            Text("TODAY'S REVIEW")
                .font(.rounded(13, .heavy))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.75))
            if totalToday == 0, early > 0 {
                Text("Nothing due today")
                    .font(.rounded(26, .heavy))
                    .foregroundStyle(.white)
                Text("\(early) \(early == 1 ? "word" : "words") of the coming days can be reviewed now.")
                    .font(.rounded(15, .medium))
                    .foregroundStyle(.white.opacity(0.85))
                aheadLink(early)
                    .padding(.top, 4)
            } else if totalToday == 0 {
                let planted = progress.startedCount > 0
                Text(planted ? "Nothing due today" : "Nothing to review yet")
                    .font(.rounded(26, .heavy))
                    .foregroundStyle(.white)
                Text(planted ? "Your words come back on their days. New words are always open."
                             : "Open a list and mark a few words. They come back here tomorrow.")
                    .font(.rounded(15, .medium))
                    .foregroundStyle(.white.opacity(0.85))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(doneToday)")
                        .font(.rounded(44, .heavy))
                    Text("/ \(totalToday) words")
                        .font(.rounded(20, .bold))
                        .opacity(0.8)
                    Spacer()
                    if dueNow == 0 {
                        Text("All done")
                            .font(.rounded(15, .bold))
                            .foregroundStyle(Theme.sunInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Theme.sun))
                    }
                }
                .foregroundStyle(.white)
                if dueNow > 0 {
                    Text("\(dueNow) to go")
                        .font(.rounded(14, .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.top, -8)
                }
                ProgressPills(done: doneToday, total: totalToday)
                HStack(spacing: 8) {
                    NavigationLink(value: Route.todayReview) {
                        Text(dueNow == 0 ? (early > 0 ? "Look back" : "Look back at today") : (doneToday == 0 ? "Start review" : "Continue"))
                    }
                    .buttonStyle(PillButtonStyle())
                    if early > 0 { aheadLink(early) }
                }
                .padding(.top, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.ube, Color(hex: 0x5B3BD6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                // Two soft bubbles, so the card isn't a flat block.
                GeometryReader { geo in
                    Circle().fill(.white.opacity(0.09))
                        .frame(width: 190, height: 190)
                        .position(x: geo.size.width - 40, y: 10)
                    // A little sun coming up in the corner.
                    Circle().fill(Theme.sun)
                        .frame(width: 92, height: 92)
                        .position(x: geo.size.width - 34, y: geo.size.height + 12)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: Theme.ube.opacity(0.28), radius: 14, y: 8)
        }
    }

    // MARK: Next words

    /// The next group on the way through N5: round 1 of every list first, then round 2, then round 3.
    /// After N5 it goes on with the extra words.
    private var nextGroup: WordGroup? {
        let fresh: (WordGroup) -> Bool = { $0.ids.contains { !progress.isStarted($0) } }
        return content.path.first(where: fresh) ?? content.beyondPath.first(where: fresh)
    }

    private var goal: Goal? { Goal(on: goalOn, noon: goalDay, scope: goalScope) }

    /// The goal date and what it asks of today. Only a pace: nothing here limits what can be learned.
    private func goalBlock(_ goal: Goal) -> some View {
        let plan = goal.plan(for: goal.scope == .n5 ? content.n5Path : content.wordIDs, in: progress)
        let words = goal.scope == .n5 ? "N5 word" : "word"
        let day = Goal.label(plan.day)
        let text: String
        if plan.daysToGoal < 0 {
            text = "This date has passed. Set a new one in Settings."
        } else if plan.left == 0 {
            text = plan.daysToGoal == 0 ? "Today is the day. Every \(words) is planted." : "Every \(words) is planted. Review only until \(day)."
        } else if plan.daysForNew == 0 {
            text = "The three weeks before \(day) are for review. \(plan.left) \(plan.left == 1 ? "word is" : "words are") still new and may not flower in time."
        } else if plan.newToday >= plan.perDay {
            text = "Today's \(plan.perDay) are done. More is fine, and lowers the coming days."
        } else {
            text = "\(plan.perDay) new \(plan.perDay == 1 ? "word" : "words") a day until \(Goal.label(plan.lastNewDay)), then three weeks of review."
        }
        return VStack(alignment: .leading, spacing: 6) {
            DashedDivider()
                .padding(.bottom, 4)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("🎯").font(.system(size: 13))
                Text("\(goal.scope == .n5 ? "N5" : "All words") by \(day)".uppercased())
                    .font(.rounded(12, .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.ubeDeep)
                Spacer()
                if plan.perDay > 0 {
                    Text("\(plan.newToday) / \(plan.perDay) today")
                        .font(.rounded(13, .bold))
                        .monospacedDigit()
                        .foregroundStyle(plan.newToday >= plan.perDay ? Theme.knew : Theme.ink2)
                }
            }
            Text(text)
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var nextList: WordList? { nextGroup.flatMap { content.list($0.listID) } }

    private var newWordsCard: some View {
        let addedToday = progress.todayLog.added
        let tomorrow = progress.dueTomorrowCount
        return VStack(alignment: .leading, spacing: 12) {
            if let group = nextGroup, let list = nextList {
                let round = group.stage == nil
                    ? Array(Set(content.beyondPath.flatMap(\.ids)))
                    : content.path.filter { $0.stage == group.stage }.flatMap(\.ids)
                let started = round.filter { progress.isStarted($0) }.count
                let fresh = group.ids.filter { !progress.isStarted($0) }.count
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(RoundsCard.pictures[group.stage ?? 0] ?? "").font(.system(size: 14))
                    Text(Stage.title(group.stage).uppercased())
                        .font(.rounded(12, .heavy))
                        .tracking(1)
                        .foregroundStyle(Theme.ubeDeep)
                    Spacer()
                    Text("\(started) / \(round.count)")
                        .font(.rounded(13, .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink2)
                }
                .accessibilityElement(children: .combine)
                ThinBar(value: Double(started) / Double(max(round.count, 1)), color: Theme.ube)
                NavigationLink(value: Route.list(list.id, focus: group.id)) {
                    HStack(alignment: .center, spacing: 14) {
                        ListIcon(list: list, size: 50)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Next: \(list.title)")
                                .font(.rounded(17, .bold))
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Text(fresh == group.ids.count ? "\(fresh) new words" : "\(group.ids.count) words, \(fresh) new")
                                .font(.rounded(14, .medium))
                                .foregroundStyle(Theme.ink2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.ink3)
                    }
                    .padding(.top, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("You've met every word. すごい!")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
            }
            if let goal { goalBlock(goal) }
            if addedToday > 0 || tomorrow > 0 {
                // What today's new words cost: they are all in tomorrow's review.
                Text(addedToday > 0 ? "\(addedToday) new today. Tomorrow's review: \(tomorrow) so far."
                     : "Tomorrow's review: \(tomorrow) \(tomorrow == 1 ? "word" : "words") so far.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            } else if progress.startedCount < 60 {
                Text("Each round takes the next most useful words of every list, so all topics grow side by side.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    // MARK: Lists

    private var startedN5: Int { content.n5Path.filter { progress.isStarted($0) }.count }

    /// Lists with due words first, then lists in progress, then the next one.
    private var featuredLists: [WordList] {
        let lists = content.n5Lists
        let due = lists.filter { $0.words.contains { progress.isDue($0) } }
        let inProgress = lists.filter { l in
            !due.contains(l) && l.words.contains { progress.isStarted($0) } && l.words.contains { !progress.isStarted($0) }
        }
        var picked = due + inProgress
        if let next = nextList, !picked.contains(next) { picked.append(next) }
        for l in lists where picked.count < 4 && !picked.contains(l) { picked.append(l) }
        return Array(picked.prefix(4))
    }

    private var listsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Your lists", detail: "N5 · \(startedN5) of \(content.n5Path.count) words")
            ListGrid(lists: featuredLists)
            Button {
                router.tab = .lists
            } label: {
                HStack {
                    Text("All lists")
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                }
                .font(.rounded(16, .bold))
                .foregroundStyle(Theme.ube)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
            }
        }
    }
}
