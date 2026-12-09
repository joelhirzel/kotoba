import SwiftUI

/// Every word due today, grouped by list and kept in list order, so each word keeps its place.
struct TodayReviewView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var session = ReviewSession()
    @State private var expanded: String?
    @State private var groups: [(list: WordList, words: [(Int, Word)])] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary
                ForEach(groups, id: \.list.id) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 10) {
                            ListIcon(list: group.list, size: 30)
                            Text(group.list.title).font(.rounded(16, .bold)).foregroundStyle(Theme.ink)
                            Text(group.list.kana).font(.kana(13)).foregroundStyle(group.list.palette.deep)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                        ForEach(Array(group.words.enumerated()), id: \.element.1.id) { i, item in
                            WordRow(number: item.0, word: item.1, palette: group.list.palette, mode: .review, session: session, expanded: $expanded)
                            if i < group.words.count - 1 { DashedDivider() }
                        }
                    }
                    .padding(.bottom, 6)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                footer
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(Theme.cream.ignoresSafeArea())
        .navigationTitle("Today's review")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: build)
    }

    private func build() {
        guard groups.isEmpty else { return }
        let earlier = progress.todayLog.results
        let ids = progress.dueIDs.union(earlier.keys)
        session.begin(due: ids, earlier: earlier)
        var byList: [String: [(Int, Word)]] = [:]
        for id in ids {
            guard let word = content.wordsByID[id], let list = content.homeList[id],
                  let position = list.words.firstIndex(of: id) else { continue }
            byList[list.id, default: []].append((position + 1, word))
        }
        groups = content.lists.compactMap { list in
            guard let items = byList[list.id] else { return nil }
            return (list, items.sorted { $0.0 < $1.0 })
        }
    }

    private var summary: some View {
        let total = session.covered.count
        let done = total - session.open
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(done) / \(total)")
                    .font(.rounded(28, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("words").font(.rounded(17, .bold)).foregroundStyle(Theme.ink2)
                Spacer()
            }
            ProgressPills(done: done, total: total, on: Theme.ube, off: Theme.line)
            Text("Tap a word to peek, then say if you knew it.")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var footer: some View {
        if session.open == 0 && !session.covered.isEmpty {
            let missed = session.missed.count
            VStack(spacing: 12) {
                Onigiri(size: 70)
                Text(missed == 0 ? "All done. よくできました!" : "Done for today. \(missed) missed come back tomorrow.")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                if missed > 0 {
                    Button("Go over the \(missed) missed again") {
                        withAnimation { session.goOverMissed() }
                    }
                    .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        } else if session.covered.isEmpty {
            ContentUnavailableView("Nothing due today", systemImage: "leaf", description: Text("Add new words on the Today screen."))
        }
    }
}
