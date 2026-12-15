import SwiftUI

/// Words of the coming days, reviewed early: ten at a time, the soonest first.
/// For days when today's session is done and there is time for more.
/// Each word is asked one way here, A → あ when that side is far enough along.
///
/// An answer here counts like a review (`ProgressStore.mark` with `early`): the plant grows or goes back
/// to seed, and the next wait starts today. Only words that have waited at least half their time are
/// offered, and never one that was answered or practised today (`ProgressStore.early`).
struct ReviewAheadView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker

    @AppStorage("list.sound") private var sound = true
    @State private var pass = Pass(review: true, early: true)
    @State private var detail: Word?
    /// Each ten that was brought up. Earlier ones stay on the page, so rows keep their place.
    @State private var batches: [Batch] = []
    /// The way each word is asked, fixed when it is brought up.
    @State private var ways: [String: Way] = [:]
    @State private var built = false

    static let size = 10

    struct Batch: Identifiable {
        let id: Int
        /// When these words would have come up by themselves, e.g. "Due in 1–3 days".
        let label: String
        let cards: [Card]
    }

    /// The words of one list within a batch, in list order.
    struct Card: Identifiable {
        let id: String
        let list: WordList
        let words: [Word]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summary
                ForEach(batches) { batch in
                    Text(batch.label.uppercased())
                        .font(.rounded(12, .heavy))
                        .tracking(1)
                        .foregroundStyle(Theme.ink3)
                        .padding(.horizontal, 10)
                        .padding(.bottom, -8)
                    ForEach(batch.cards) { card in
                        ReviewCard(list: card.list, words: card.words, ways: ways, pass: pass, onReveal: revealed) { detail = $0 }
                    }
                }
                footer
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 40)
        }
        .background(Theme.cream)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .navigationTitle("Review ahead")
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
        .onAppear {
            guard !built else { return }
            built = true
            more()
        }
    }

    private var ids: [String] { batches.flatMap { $0.cards.flatMap { $0.words.map(\.id) } } }

    /// Words that could be brought up next: far enough along, and not on the page yet.
    private var waiting: Int {
        let shown = Set(ids)
        return progress.early.keys.filter { !shown.contains($0) }.count
    }

    /// Brings up the next ten: the words that would come up soonest, shown list by list.
    private func more() {
        let shown = Set(ids)
        let listIndex = Dictionary(content.lists.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        var items: [(days: Int, list: Int, position: Int, word: Word)] = []
        for (id, due) in progress.early where !shown.contains(id) {
            guard let word = content.wordsByID[id], let list = content.homeList[id],
                  let index = listIndex[list.id], let position = list.words.firstIndex(of: id) else { continue }
            let days = Calendar.current.dateComponents([.day], from: progress.today, to: due).day ?? 1
            items.append((days, index, position, word))
        }
        items.sort { ($0.days, $0.list, $0.position) < ($1.days, $1.list, $1.position) }
        let picked = Array(items.prefix(Self.size))
        guard let first = picked.first, let last = picked.last else { return }

        let cards = Dictionary(grouping: picked, by: \.list).sorted { $0.key < $1.key }.map { index, items in
            Card(id: "\(batches.count)-\(content.lists[index].id)", list: content.lists[index],
                 words: items.sorted { $0.position < $1.position }.map(\.word))
        }
        for item in picked {
            ways[item.word.id] = progress.earlyWay(item.word.id) ?? .understand
        }
        let label = first.days == last.days
            ? (first.days == 1 ? "Due tomorrow" : "Due in \(first.days) days")
            : "Due in \(first.days)–\(last.days) days"
        batches.append(Batch(id: batches.count, label: label, cards: cards))
    }

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
    }

    private var summary: some View {
        let all = ids
        let done = all.filter { pass.marks[$0] != nil }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(done) / \(all.count)")
                    .font(.rounded(28, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("words").font(.rounded(17, .bold)).foregroundStyle(Theme.ink2)
                Spacer()
            }
            ProgressPills(done: done, total: all.count, on: Theme.ube, off: Theme.line)
            if !all.isEmpty {
                Text("These would come up in the next days. An answer counts like a review: the plant grows, and its next wait starts today.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 10)
    }

    @ViewBuilder private var footer: some View {
        let all = ids
        if all.isEmpty {
            ContentUnavailableView("Nothing to review ahead", systemImage: "leaf", description: Text("A word opens up once half of its wait has passed, and not on a day it was already answered."))
        } else {
            let left = all.filter { pass.marks[$0] == nil }.count
            let missed = all.filter { pass.marks[$0] == false }
            let waiting = waiting
            VStack(spacing: 12) {
                if left == 0 {
                    Onigiri(size: 70)
                    Text(missed.isEmpty ? "\(all.count) reviewed ahead. よくできました!"
                         : "\(all.count) reviewed ahead. \(missed.count == 1 ? "The missed one comes" : "The \(missed.count) missed come") back tomorrow.")
                        .font(.rounded(17, .bold))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                    if !missed.isEmpty {
                        Button(missed.count == 1 ? "Go over the missed one again" : "Go over the \(missed.count) missed again") {
                            pass.cover(missed)
                        }
                        .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                    }
                }
                if waiting > 0 {
                    Button(waiting >= Self.size ? "Ten more" : "\(waiting) more") {
                        more()
                    }
                    .buttonStyle(PillButtonStyle(fill: Theme.ube, text: .white))
                    Text("\(waiting) more \(waiting == 1 ? "word" : "words") can be reviewed ahead.")
                        .font(.rounded(13, .medium))
                        .foregroundStyle(Theme.ink3)
                } else if left == 0 {
                    Text("That is everything for today. The other words haven't waited long enough yet.")
                        .font(.rounded(13, .medium))
                        .foregroundStyle(Theme.ink3)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        }
    }
}

/// The words of one list on a review page, in list order.
struct ReviewCard: View {
    let list: WordList
    let words: [Word]
    let ways: [String: Way]
    let pass: Pass
    var onReveal: (Word) -> Void = { _ in }
    var onDetail: (Word) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                ListIcon(list: list, size: 30)
                Text(list.title).font(.rounded(16, .bold)).foregroundStyle(Theme.ink)
                Text(list.kana).font(.kana(13)).foregroundStyle(list.palette.deep)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 4)
            ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                WordRow(word: word, palette: list.palette, way: ways[word.id] ?? .understand, pass: pass, onReveal: onReveal, onDetail: onDetail)
                if i < words.count - 1 { DashedDivider() }
            }
        }
        .padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}
