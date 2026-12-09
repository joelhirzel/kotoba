import SwiftUI

struct TodayView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private let newBatch = 10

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
        .background(Theme.cream.ignoresSafeArea())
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

    private var greeting: (kana: String, en: String) {
        switch Calendar.current.component(.hour, from: .now) {
        case 4..<11: ("おはよう", "Good morning, Joel")
        case 11..<18: ("こんにちは", "Hello, Joel")
        default: ("こんばんは", "Good evening, Joel")
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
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
            Onigiri(size: 76)
        }
        .padding(.top, 8)
    }

    // MARK: Review

    private var doneToday: Int { progress.todayLog.results.count }
    private var dueNow: Int { progress.dueIDs.count }
    private var totalToday: Int { doneToday + dueNow }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("TODAY'S REVIEW")
                .font(.rounded(13, .heavy))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.75))
            if totalToday == 0 {
                Text("Nothing to review yet")
                    .font(.rounded(26, .heavy))
                    .foregroundStyle(.white)
                Text("Add a few new words below to get started.")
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
                ProgressPills(done: doneToday, total: totalToday)
                NavigationLink(value: Route.todayReview) {
                    Text(dueNow == 0 ? "Look back at today" : (doneToday == 0 ? "Start review" : "Continue"))
                }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Theme.ube, Color(hex: 0x5B3BD6)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }

    // MARK: New words

    private var nextList: WordList? {
        content.n5Lists.first { list in list.words.contains { !progress.isStarted($0) } }
    }

    private var newWordsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let list = nextList {
                let fresh = list.words.filter { !progress.isStarted($0) }
                HStack(alignment: .center, spacing: 14) {
                    ListIcon(list: list, size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Learn new words")
                            .font(.rounded(17, .bold))
                            .foregroundStyle(Theme.ink)
                        Text("Next up: \(list.title)")
                            .font(.rounded(14, .medium))
                            .foregroundStyle(Theme.ink2)
                    }
                    Spacer()
                    Button {
                        let ids = Array(fresh.prefix(newBatch))
                        progress.start(ids)
                        router.open(.list(list.id))
                    } label: {
                        Text("+ \(min(newBatch, fresh.count))")
                    }
                    .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                    .accessibilityLabel("Add \(min(newBatch, fresh.count)) new words from \(list.title)")
                }
                Text("Each new word comes back about 3 times in its first week.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            } else {
                Text("You've started every N5 word. すごい!")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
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
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(featuredLists) { list in
                    NavigationLink(value: Route.list(list.id)) {
                        ListCard(list: list)
                    }
                    .buttonStyle(.plain)
                }
            }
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
