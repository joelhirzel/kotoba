import SwiftUI

/// One list, top to bottom, in groups of about ten. Hide a side, peek, swipe right or left.
/// "Again" under a group hides it for another round. Nothing has to be added first.
struct WordListView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @Environment(Router.self) private var router

    let listID: String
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

    var body: some View {
        if let list = content.list(listID) {
            page(list)
        } else {
            ContentUnavailableView("List not found", systemImage: "questionmark.folder")
        }
    }

    private func page(_ list: WordList) -> some View {
        let pal = list.palette
        let all = content.words(in: list)
        let core = WordGroup.split(Array(list.coreWords))
        let extras = WordGroup.split(Array(list.words.dropFirst(list.coreWords.count)))
        let fresh = all.filter { !progress.isStarted($0.id) }
        let anyOpen = list.words.contains { pass.isOpen($0) }

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    header(list, words: all)
                    VStack(spacing: 0) {
                        if progress.startedCount < 30 {
                            Text("Tap a hidden word to peek. Swipe right if you knew it, left if you missed it. Tap an open word for its example sentence.")
                                .font(.rounded(13, .medium))
                                .foregroundStyle(Theme.ink3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.bottom, 8)
                        }
                        LazyVStack(spacing: 0) {
                            ForEach(core) { group in
                                groupView(group, palette: pal, proxy: proxy)
                            }
                            if !extras.isEmpty {
                                if !core.isEmpty { extrasDivider }
                                ForEach(extras) { group in
                                    groupView(group, palette: pal, proxy: proxy)
                                }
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
                DirectionMenu(facing: $facing)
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
                    Toggle("Say words aloud", systemImage: "speaker.wave.2", isOn: $sound)
                    Button("Listen to this list", systemImage: "headphones") { listen(list, words: all) }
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
        .confirmationDialog("Mark the \(fresh.count) words you haven't started as known?", isPresented: $confirmKnown, titleVisibility: .visible) {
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
            // Answers from earlier today stay visible, so it's clear where you stopped.
            let ids = Set(list.words)
            pass.begin(marks: progress.todayLog.results.filter { ids.contains($0.key) })
        }
        .onChange(of: facing) { pass.restart() }
        .onChange(of: shuffled) { _, on in
            withAnimation(.snappy(duration: 0.3)) {
                mixed = on ? Dictionary(uniqueKeysWithValues: (core + extras).map { ($0.id, $0.mixed(after: nil)) }) : [:]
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
                WordRow(word: word, palette: palette, facing: facing, pass: pass, onReveal: revealed) { detail = $0 }
                if i < words.count - 1 { DashedDivider() }
            }
            GroupFooter(ids: ids, pass: pass, palette: palette) {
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

    /// Between the N5 words and the extra words.
    private var extrasDivider: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Theme.line).frame(height: 1)
            Text("MORE WORDS · BEYOND N5")
                .font(.rounded(11, .heavy))
                .tracking(1)
                .foregroundStyle(Theme.ink3)
                .fixedSize()
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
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
                Text(statLine(total: words.count, due: due, started: started))
                    .font(.rounded(14, .semibold))
                    .foregroundStyle(Theme.ink2)
                    .padding(.top, 2)
                Button {
                    listen(list, words: words)
                } label: {
                    Label("Listen", systemImage: "headphones")
                }
                .buttonStyle(PillButtonStyle(fill: .white, text: pal.deep))
                .padding(.top, 8)
            }
            Spacer(minLength: 12)
            Image(systemName: list.symbol)
                .font(.system(size: 46, weight: .medium))
                .foregroundStyle(pal.fill)
                .frame(width: 96, height: 96)
                .background(Circle().fill(.white.opacity(0.55)))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 48)
    }

    private func statLine(total: Int, due: Int, started: Int) -> String {
        var parts = ["\(total) words"]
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
            Text("This round: \(pass.knewCount) known, \(pass.missed.count) missed")
                .font(.rounded(15, .semibold))
                .foregroundStyle(Theme.ink2)
                .padding(.top, 22)
        }
    }
}
