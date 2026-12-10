import SwiftUI

/// One list, top to bottom. Hide a side, peek, swipe right or left in any order; nothing has to be added first.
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
    /// The shuffled order while shuffle is on: N5 words and extra words are mixed separately.
    @State private var order: (core: [String], extras: [String])?
    @State private var detail: Word?
    @State private var confirmKnown = false
    @State private var begun = false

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
        let core = content.words(order?.core ?? Array(list.coreWords))
        let extras = content.words(order?.extras ?? Array(list.words.dropFirst(list.coreWords.count)))
        let fresh = all.filter { !progress.isStarted($0.id) }

        return ScrollView {
            VStack(spacing: 0) {
                header(list, words: all)
                VStack(spacing: 0) {
                    PassControls(facing: $facing, shuffled: $shuffled, sound: $sound, palette: pal)
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                    if progress.startedCount < 30 {
                        Text("Tap a hidden word to peek. Swipe right if you knew it, left if you missed it. Tap an open word for its example sentence.")
                            .font(.rounded(13, .medium))
                            .foregroundStyle(Theme.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 6)
                    }
                    LazyVStack(spacing: 0) {
                        rows(core, palette: pal)
                        if !extras.isEmpty {
                            if !core.isEmpty { extrasDivider }
                            rows(extras, palette: pal)
                        }
                    }
                    footer(pal)
                }
                .padding(.bottom, 40)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                        .fill(.white)
                )
                .padding(.top, -26)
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
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Cover all again", systemImage: "arrow.counterclockwise") { pass.restart() }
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
        .onAppear {
            guard !begun else { return }
            begun = true
            // Answers from earlier today stay visible, so it's clear where you stopped.
            let ids = Set(list.words)
            pass.begin(marks: progress.todayLog.results.filter { ids.contains($0.key) })
        }
        .onChange(of: facing) { pass.restart() }
        .onChange(of: shuffled) { _, on in
            order = on ? (list.coreWords.shuffled(), list.words.dropFirst(list.coreWords.count).shuffled()) : nil
            pass.restart()
        }
    }

    private func rows(_ words: [Word], palette: Palette) -> some View {
        ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
            WordRow(word: word, palette: palette, facing: facing, pass: pass, onReveal: revealed) { detail = $0 }
            if i < words.count - 1 { DashedDivider() }
        }
    }

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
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
                    player.load(.init(title: list.title, kana: list.kana, color: list.color, wordIDs: list.words), words: words)
                    router.tab = .listen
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

    @ViewBuilder private func footer(_ pal: Palette) -> some View {
        if !pass.marks.isEmpty || !pass.revealed.isEmpty {
            VStack(spacing: 12) {
                if !pass.marks.isEmpty {
                    Text("This pass: \(pass.knewCount) known, \(pass.missed.count) missed")
                        .font(.rounded(15, .semibold))
                        .foregroundStyle(Theme.ink2)
                }
                Button("Cover all again") { pass.restart() }
                    .buttonStyle(PillButtonStyle(fill: pal.tint, text: pal.deep))
            }
            .padding(.top, 26)
        }
    }
}
