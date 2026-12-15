import SwiftUI

/// One list, top to bottom, in groups of about ten. Hide a side, peek, swipe right or left.
/// This is practice: a swipe plants a new word and never moves a plant (that happens in Today's session).
/// Under a group, "Missed" hides the words just missed and "All" hides the whole group for another go.
struct WordListView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @Environment(Router.self) private var router

    let listID: String
    /// A group to open at, when coming from "Next" on Today.
    var focus: String?
    @AppStorage("list.facing") private var facing: Facing = .japanese
    @AppStorage("list.sound") private var sound = true
    @State private var pass = Pass()
    @State private var shuffled = false
    /// While shuffle is on: the mixed order inside each group, by group id. Words never leave their group.
    @State private var mixed: [String: [String]] = [:]
    @State private var detail: Word?
    @State private var confirmKnown = false
    @State private var begun = false
    @State private var rounds = 0
    @State private var focused = false
    /// Whether the how-to line shows, decided when the list opens: it must not vanish
    /// (and move every row up) while he is in the middle of a group.
    @State private var hintAtOpen: Bool?

    var body: some View {
        if let list = content.list(listID) {
            page(list)
        } else {
            ContentUnavailableView("List not found", systemImage: "questionmark.folder")
        }
    }

    private func page(_ list: WordList) -> some View {
        let pal = list.palette
        // A kanji list: characters instead of words, and nothing to listen to.
        let kanji = list.section == "kanji"
        let all = content.words(in: list)
        let groups = content.groups[list.id] ?? []
        let fresh = all.filter { !progress.isStarted($0.id) }
        let anyOpen = list.words.contains { pass.isOpen($0) }

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    header(list, words: all)
                    VStack(spacing: 0) {
                        if hintAtOpen ?? (progress.startedCount < 30) {
                            Text(kanji
                                 ? "Tap a hidden side to peek. Swipe right if you knew it, left if you missed it. On an open row, tap the kanji to hear it and the right side for words that use it."
                                 : "Tap a hidden word to peek. Swipe right if you knew it, left if you missed it. On an open word, tap the Japanese to hear it and the English for its example sentence.")
                                .font(.rounded(13, .medium))
                                .foregroundStyle(Theme.ink3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.bottom, 8)
                        }
                        LazyVStack(spacing: 0) {
                            ForEach(Array(groups.enumerated()), id: \.element.id) { i, group in
                                // N5 lists run in rounds: a title where each round begins.
                                if list.section == "n5", i == 0 || groups[i - 1].stage != group.stage {
                                    roundTitle(group.stage, groups: groups, palette: pal)
                                }
                                groupView(group, palette: pal, proxy: proxy)
                            }
                        }
                        footer
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 40)
                    .background(
                        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                            .fill(.white)
                    )
                    .padding(.top, -26)
                }
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .onAppear { if hintAtOpen == nil { hintAtOpen = progress.startedCount < 30 } }
            .task {
                guard let focus, !focused else { return }
                focused = true
                // Once the rows are laid out.
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(focus, anchor: .top)
            }
        }
        .background {
            VStack(spacing: 0) {
                pal.tint
                Color.white
            }
            .ignoresSafeArea()
        }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The big title in the header is enough.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
            ToolbarItemGroup(placement: .topBarTrailing) {
                DirectionMenu(facing: $facing, kanji: kanji)
                Toggle("Shuffle inside each group", systemImage: "shuffle", isOn: $shuffled)
                Button {
                    if anyOpen { pass.restart() } else { pass.revealAll(list.words) }
                    rounds += 1
                } label: {
                    Image(systemName: anyOpen ? "eye.slash" : "eye")
                }
                .accessibilityLabel(anyOpen ? "Hide all words again" : "Show all words")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle(kanji ? "Say readings aloud" : "Say words aloud", systemImage: "speaker.wave.2", isOn: $sound)
                    if !kanji {
                        Button("Listen to this list", systemImage: "headphones") { listen(list, words: all) }
                    }
                    if !fresh.isEmpty {
                        Button("I already know these…", systemImage: "checkmark.seal") {
                            confirmKnown = true
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .confirmationDialog("Mark the \(fresh.count) \(kanji ? "kanji" : "words") you haven't started as known?", isPresented: $confirmKnown, titleVisibility: .visible) {
            Button("Mark as known") { progress.markKnown(fresh.map(\.id)) }
        } message: {
            Text("They start as buds and come back for a check in a week.")
        }
        .sheet(item: $detail) { word in
            WordDetail(word: word, palette: pal)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: rounds)
        .onAppear {
            guard !begun else { return }
            begun = true
            if facing == .open { facing = .japanese }
            // Practice answers given this way earlier today stay visible, so it's clear where you stopped.
            let ids = Set(list.words)
            pass.begin(marks: progress.practiceToday(facing.fixedWay).filter { ids.contains($0.key) })
        }
        .onChange(of: facing) { pass.restart() }
        .onChange(of: shuffled) { _, on in
            withAnimation(.snappy(duration: 0.3)) {
                mixed = on ? Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0.mixed(after: nil)) }) : [:]
            }
            pass.restart()
        }
    }

    /// Ten rows and their footer. The whole group fits on the screen, so a round needs no scrolling.
    private func groupView(_ group: WordGroup, palette: Palette, proxy: ScrollViewProxy) -> some View {
        let ids = mixed[group.id] ?? group.ids
        let words = content.words(ids)
        return VStack(spacing: 0) {
            ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                WordRow(word: word, palette: palette, way: facing.way(word.id, in: progress), pass: pass, onReveal: revealed) { detail = $0 }
                if i < words.count - 1 { DashedDivider() }
            }
            GroupFooter(ids: ids, pass: pass, palette: palette, retryMissed: {
                // Only the missed ones go under cover again, in the same places.
                pass.cover(ids.filter { pass.marks[$0] == false })
                rounds += 1
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(group.id, anchor: .top) }
            }) {
                if shuffled {
                    withAnimation(.snappy(duration: 0.3)) { mixed[group.id] = group.mixed(after: mixed[group.id]) }
                }
                pass.cover(group.ids)
                rounds += 1
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(group.id, anchor: .top) }
            }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
        }
        .padding(.bottom, 8)
        .id(group.id)
    }

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
    }

    private func listen(_ list: WordList, words: [Word]) {
        player.load(.init(title: list.title, kana: list.kana, color: list.color, wordIDs: list.words), words: words)
        router.tab = .listen
    }

    /// Where a round begins: its name and how many of its words are started.
    /// The last one marks the extra words, beyond N5.
    private func roundTitle(_ stage: Int?, groups: [WordGroup], palette: Palette) -> some View {
        let ids = groups.filter { $0.stage == stage }.flatMap(\.ids)
        let started = ids.filter { progress.isStarted($0) }.count
        return HStack(spacing: 8) {
            if let stage {
                Text(RoundsCard.pictures[stage] ?? "").font(.system(size: 13))
            }
            Text(Stage.title(stage).uppercased())
                .font(.rounded(12, .heavy))
                .tracking(1)
                .foregroundStyle(stage == nil ? Theme.ink3 : palette.deep)
                .fixedSize()
            Rectangle().fill(Theme.line).frame(height: 1)
            Text("\(started)/\(ids.count)")
                .font(.rounded(12, .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink3)
        }
        .padding(.leading, 34)
        .padding(.trailing, 16)
        .frame(height: 40)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Header

    private func header(_ list: WordList, words: [Word]) -> some View {
        let pal = list.palette
        let due = words.filter { progress.isDue($0.id) }.count
        let started = words.filter { progress.isStarted($0.id) }.count
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(list.title)
                    .font(.rounded(32, .heavy))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(list.kana)
                    .font(.kana(18))
                    .foregroundStyle(pal.deep)
                Text(statLine(total: words.count, due: due, started: started, noun: list.section == "kanji" ? "kanji" : "words"))
                    .font(.rounded(14, .semibold))
                    .foregroundStyle(Theme.ink2)
                    .padding(.top, 2)
                if list.section != "kanji" {
                    Button {
                        listen(list, words: words)
                    } label: {
                        Label("Listen", systemImage: "headphones")
                    }
                    .buttonStyle(PillButtonStyle(fill: .white, text: pal.deep))
                    .padding(.top, 8)
                }
            }
            Spacer(minLength: 12)
            ListPicture(list: list, size: 54)
                .rotationEffect(.degrees(6))
                .frame(width: 96, height: 96)
                .background(Circle().fill(.white.opacity(0.6)))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 48)
    }

    private func statLine(total: Int, due: Int, started: Int, noun: String) -> String {
        var parts = ["\(total) \(noun)"]
        if started == total && total > 0 {
            parts.append("all started")
        } else if started > 0 {
            parts.append("\(started) started")
        }
        if due > 0 { parts.append("\(due) due") }
        return parts.joined(separator: " · ")
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        if !pass.marks.isEmpty {
            VStack(spacing: 4) {
                Text("Practice in this list: \(pass.knewCount) known, \(pass.missed.count) missed")
                    .font(.rounded(15, .semibold))
                    .foregroundStyle(Theme.ink2)
                Text("Practice plants new words. Plants grow in Today's session.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.top, 22)
        }
    }
}
