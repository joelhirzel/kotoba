import SwiftUI

/// Every word due today, grouped by list and kept in list order, so each word keeps its place.
/// This is the review: the only place where an answer moves a plant.
/// Each word is asked the way that is due; when both ways are due it is A → あ, and that answer counts for both.
struct TodayReviewView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker

    @AppStorage("list.sound") private var sound = true
    @State private var pass = Pass(review: true)
    @State private var detail: Word?
    @State private var ids: [String] = []
    /// The way each word is asked, fixed when the page opens.
    @State private var ways: [String: Way] = [:]
    @State private var groups: [(list: WordList, words: [Word])] = []
    @State private var built = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summary
                ForEach(groups, id: \.list.id) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 10) {
                            ListIcon(list: group.list, size: 30)
                            Text(group.list.title).font(.rounded(16, .bold)).foregroundStyle(Theme.ink)
                            Text(group.list.kana).font(.kana(13)).foregroundStyle(group.list.palette.deep)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                        ForEach(Array(group.words.enumerated()), id: \.element.id) { i, word in
                            WordRow(word: word, palette: group.list.palette, way: ways[word.id] ?? .understand, pass: pass, onReveal: revealed) { detail = $0 }
                            if i < group.words.count - 1 { DashedDivider() }
                        }
                    }
                    .padding(.bottom, 6)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                footer
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 40)
        }
        .background(Theme.cream)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .navigationTitle("Today's review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !ids.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Toggle("Say words aloud", systemImage: sound ? "speaker.wave.2.fill" : "speaker.slash.fill", isOn: $sound)
                }
            }
        }
        .sheet(item: $detail) { word in
            WordDetail(word: word, palette: content.homeList[word.id]?.palette ?? .lavender)
        }
        .onAppear(perform: build)
    }

    /// The words are fixed when the page opens, so rows stay put while they are answered.
    private func build() {
        guard !built else { return }
        built = true
        let earlier = progress.reviewedToday
        let all = progress.dueIDs.union(earlier.keys)
        pass.begin(marks: earlier)
        var byList: [String: [(Int, Word)]] = [:]
        for id in all {
            guard let word = content.wordsByID[id], let list = content.homeList[id],
                  let position = list.words.firstIndex(of: id) else { continue }
            byList[list.id, default: []].append((position, word))
        }
        groups = content.lists.compactMap { list in
            guard let items = byList[list.id] else { return nil }
            return (list, items.sorted { $0.0 < $1.0 }.map(\.1))
        }
        ids = groups.flatMap { $0.words.map(\.id) }
        ways = Dictionary(uniqueKeysWithValues: ids.map {
            ($0, progress.dueWay($0) ?? progress.reviewedWayToday($0) ?? .understand)
        })
    }

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
    }

    private var left: Int { ids.filter { progress.isDue($0) }.count }

    private var summary: some View {
        let total = ids.count
        let done = total - left
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(done) / \(total)")
                    .font(.rounded(28, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("words").font(.rounded(17, .bold)).foregroundStyle(Theme.ink2)
                Spacer()
            }
            ProgressPills(done: done, total: total, on: Theme.ube, off: Theme.line)
            if total > 0 {
                Text("Each word is asked the way that is due. This is where plants grow.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 10)
    }

    @ViewBuilder private var footer: some View {
        if ids.isEmpty {
            ContentUnavailableView("Nothing due today", systemImage: "leaf", description: Text("Open a list and mark a few words. They come back here tomorrow."))
        } else if left == 0 {
            let missed = ids.filter { pass.marks[$0] == false }
            VStack(spacing: 12) {
                Onigiri(size: 70)
                Text(missed.isEmpty ? "All done. よくできました!" : "Done for today. \(missed.count) missed come back tomorrow.")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                if !missed.isEmpty {
                    Button("Go over the \(missed.count) missed again") {
                        pass.cover(missed)
                    }
                    .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        }
    }
}
