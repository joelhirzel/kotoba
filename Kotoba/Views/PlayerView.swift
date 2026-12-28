import SwiftUI

/// The player, opened from the bar above the tabs. What is being said is in the middle, the buttons
/// stay at the bottom, and pulling it down leaves it playing.
struct PlayerView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Session.self) private var session
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @AppStorage("listen.oneNew") private var oneNew = false
    /// A conversation with its lines to read along. Off: by ear only, a line shows when it is asked for.
    @AppStorage("listen.text") private var showText = true
    /// The sentence or line whose meaning is uncovered. It is covered again with the next one.
    @State private var meaning: String?
    /// The line that was uncovered while the text is hidden.
    @State private var uncovered: String?
    /// What was just copied, in a word or two. Shows for a moment.
    @State private var copied: String?

    private var palette: Palette { Palette.named(player.source?.color ?? "lavender") }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                if let episode = player.episode {
                    if showText { transcript(episode) } else { byEar(episode) }
                } else if player.sentencesOnly {
                    centred { sentence }
                } else {
                    centred { word }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls
        }
        // The colour of what is playing, fading into the page.
        .background {
            ZStack {
                PageBackground()
                if scheme == .dark {
                    // A light in that colour. The tint itself would turn muddy on the blue.
                    RadialGradient(colors: [palette.fill.opacity(0.42), palette.fill.opacity(0)], center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: 520)
                } else {
                    LinearGradient(colors: [palette.tint, palette.tint.opacity(0)], startPoint: .top, endPoint: .bottom)
                }
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .top) {
            if let copied {
                Label(copied, systemImage: "checkmark")
                    .font(.roundedText(.subheadline, .bold))
                    .foregroundStyle(Theme.card)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.ink))
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.success, trigger: copied) { _, now in now != nil }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onChange(of: player.hasQueue) { _, has in if !has { dismiss() } }
    }

    // MARK: Top

    private var header: some View {
        HStack(spacing: 12) {
            if let source = player.source {
                SourcePicture(source: source, size: 52, fill: Theme.card)
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.title).font(.roundedText(.title3, .heavy)).foregroundStyle(Theme.ink)
                    Text(source.kana).font(.kanaText(14, .subheadline)).foregroundStyle(palette.deep)
                }
                .lineLimit(2)
            }
            Spacer(minLength: 0)
            Menu {
                if let episode = player.episode {
                    Button("Words in this \(episode.kind)", systemImage: "square.grid.2x2") { openWords(episode) }
                    if let line = player.currentLine {
                        Menu("Copy this line", systemImage: "doc.on.doc") { copyChoices("Line") { episode.copyText(line, as: $0) } }
                    }
                    Menu("Copy everything", systemImage: "doc.on.clipboard") { copyChoices("Whole text") { episode.copyText(as: $0) } }
                } else if player.sentencesOnly, let ex = player.current?.ex {
                    Menu("Copy this sentence", systemImage: "doc.on.doc") { copyChoices("Sentence") { ex.copyText(as: $0) } }
                }
                Divider()
                Button("Stop and close", systemImage: "stop.fill", role: .destructive) { player.close() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.deep)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.card))
            }
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    private func openWords(_ episode: Episode) {
        dismiss()
        router.open(.episodeWords(episode.id))
    }

    // MARK: Middle

    /// In the middle of the free room, and scrolling when large text needs more than that.
    private func centred(@ViewBuilder _ inside: () -> some View) -> some View {
        let inside = inside()
        return GeometryReader { geo in
            ScrollView {
                inside
                    .padding(.horizontal, 28)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private var word: some View {
        if let word = player.current {
            VStack(spacing: 18) {
                Text(word.en)
                    .font(.roundedText(.title2, .bold))
                    .foregroundStyle(Theme.ink2)
                // The answer keeps its room while it is covered, so nothing jumps.
                Text(word.kana)
                    .font(.kanaText(word.kana.count > 7 ? 38 : 52, .largeTitle))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(player.hidesAnswer ? .clear : Theme.ink)
                    .overlay {
                        if player.hidesAnswer { Capsule().fill(Theme.card).padding(.vertical, 6) }
                    }
                    // One element of its own: a see-through text alone would be skipped by VoiceOver.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(player.hidesAnswer ? "Answer hidden until it is spoken" : word.kana)
                if player.withExamples, let ex = word.ex {
                    Text(ex.kanaInPhrases)
                        .font(.kanaText(17))
                        .foregroundStyle(Theme.ink2)
                        .opacity(player.step == .example ? 1 : 0)
                        .accessibilityHidden(player.step != .example)
                }
            }
            .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var sentence: some View {
        if let word = player.current, let ex = word.ex {
            VStack(spacing: 20) {
                Text(ex.kanaInPhrases)
                    .accessibilityLabel(ex.kana)
                    .font(.kanaText(26, .title))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(8)
                meaningButton(word.id, ex.en)
            }
            .multilineTextAlignment(.center)
        }
    }

    /// The English of a line, covered until it is asked for.
    private func meaningButton(_ key: String, _ en: String) -> some View {
        Button {
            meaning = meaning == key ? nil : key
        } label: {
            if meaning == key {
                Text(en)
                    .font(.roundedText(.body, .medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(minHeight: 32)
            } else {
                Label("Meaning", systemImage: "eye")
                    .font(.roundedText(.footnote, .bold))
                    .foregroundStyle(palette.deep)
                    .frame(minHeight: 32)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(meaning == key ? en : "Show the meaning")
    }

    /// Every line, following along. A tap says a line and carries on from there, holding one copies it.
    private func transcript(_ episode: Episode) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(episode.lines.enumerated()), id: \.offset) { i, line in
                        transcriptLine(i, line, in: episode).id(i)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onAppear { proxy.scrollTo(player.index, anchor: .center) }
            .onChange(of: player.index) { _, now in
                withAnimation(.snappy(duration: 0.35)) { proxy.scrollTo(now, anchor: .center) }
            }
        }
    }

    private func transcriptLine(_ i: Int, _ line: EpisodeLine, in episode: Episode) -> some View {
        let now = i == player.index
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                player.hear(line: i)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    if !episode.isStory { nameTag(line.who, in: episode) }
                    Text(line.kana.inPhrases)
                        .font(.kanaText(20, .title3))
                        .foregroundStyle(now ? Theme.ink : Theme.ink2)
                        .lineSpacing(6)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Section("Copy this line") { copyChoices("Line") { episode.copyText(line, as: $0) } }
            }
            .accessibilityLabel("\(episode.speaker(line.who)?.name ?? ""): \(line.kana)")
            .accessibilityHint("Plays from this line")
            .accessibilityAddTraits(now ? .isSelected : [])
            if now { meaningButton("\(episode.id):\(i)", line.en) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(now ? Theme.card : .clear))
    }

    /// The text is off: only the line that is being said, covered until it is asked for.
    private func byEar(_ episode: Episode) -> some View {
        centred {
            if let line = player.currentLine {
                let key = "\(episode.id):\(player.index)"
                VStack(spacing: 20) {
                    if !episode.isStory { nameTag(line.who, in: episode) }
                    if uncovered == key {
                        Text(line.kana.inPhrases)
                            .accessibilityLabel(line.kana)
                            .font(.kanaText(26, .title))
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(8)
                        meaningButton(key, line.en)
                    } else {
                        Button("Show this line", systemImage: "eye") { uncovered = key }
                            .buttonStyle(PillButtonStyle(fill: Theme.card, text: palette.deep))
                    }
                    Button("Say it again", systemImage: "arrow.counterclockwise") { player.hear(line: player.index) }
                        .font(.roundedText(.subheadline, .bold))
                        .foregroundStyle(palette.deep)
                        .frame(minHeight: 44)
                }
                .multilineTextAlignment(.center)
            }
        }
    }

    /// Who is speaking, in the speaker's own colour.
    private func nameTag(_ who: String, in episode: Episode) -> some View {
        Text(episode.speaker(who)?.name ?? who)
            .font(.kanaText(13, .footnote))
            .foregroundStyle(episode.palette(of: who).deep)
    }

    // MARK: Bottom

    private var controls: some View {
        @Bindable var player = player
        return VStack(spacing: 16) {
            VStack(spacing: 6) {
                ThinBar(value: Double(player.index + 1) / Double(max(player.count, 1)), color: palette.deep, track: palette.deep.opacity(0.18))
                Text("\(player.index + 1) of \(player.count)")
                    .font(.roundedText(.caption, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
            }
            HStack(spacing: 32) {
                transport("backward.fill", label: "Previous \(player.unit)") { player.previous() }
                Button {
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.onFill)
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(Theme.ube))
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                transport("forward.fill", label: "Next \(player.unit)") { player.next() }
            }
            if player.isDrill {
                Picker("Mode", selection: $player.mode) {
                    ForEach(PodcastPlayer.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            HStack(alignment: .top, spacing: 0) { options }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func transport(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 60, height: 60)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder private var options: some View {
        @Bindable var player = player
        if player.episode != nil {
            Menu {
                Picker("Speed", selection: $player.episodeSpeed) {
                    Text("Slow · 0.75×").tag(0.75)
                    Text("Calm · 0.85×").tag(0.85)
                    Text("As spoken · 1×").tag(1.0)
                }
            } label: {
                option(player.episodeSpeed == 1 ? "1×" : String(format: "%.2f×", player.episodeSpeed), symbol: "gauge.with.dots.needle.33percent")
            }
            .accessibilityLabel("Speed")
            toggle("Text", symbol: "text.quote", on: showText) {
                showText.toggle()
                uncovered = nil
            }
            toggle("Repeat", symbol: "repeat", on: player.repeats) { player.repeats.toggle() }
        } else if player.sentencesOnly {
            toggle("One new word", symbol: "plus", on: oneNew, action: toggleOneNew)
                .accessibilityLabel("Also sentences with one new word")
        } else {
            Menu {
                Picker("Speed", selection: $player.speed) {
                    Text("Slow · 0.7×").tag(0.7)
                    Text("Calm · 0.8×").tag(0.8)
                    Text("Normal · 0.9×").tag(0.9)
                    Text("Quick · 1×").tag(1.0)
                }
            } label: {
                option(String(format: "%.1f×", player.speed), symbol: "gauge.with.dots.needle.33percent")
            }
            .accessibilityLabel("Speed")
            if player.mode == .chores {
                Menu {
                    Picker("Time to answer", selection: $player.answerGap) {
                        Text("1 second").tag(1.0)
                        Text("3 seconds").tag(3.0)
                        Text("5 seconds").tag(5.0)
                    }
                } label: {
                    option("\(Int(player.answerGap)) s pause", symbol: "hourglass")
                }
                .accessibilityLabel("Time to answer")
            }
            toggle("Examples", symbol: "text.bubble", on: player.withExamples) { player.withExamples.toggle() }
            if !Music.styles.isEmpty {
                Menu {
                    Picker("Music", selection: $player.music) {
                        ForEach([.off] + Music.styles) { Text($0.label).tag($0) }
                    }
                } label: {
                    option("Music", symbol: "music.note", on: player.music != .off)
                }
                .accessibilityLabel("Music, \(player.music.label)")
            }
        }
        // For everything that plays: a timer set for words also stops a story, so it shows there too.
        Menu {
            Button("Off") { player.setSleepTimer(minutes: nil) }
            Button("15 minutes") { player.setSleepTimer(minutes: 15) }
            Button("30 minutes") { player.setSleepTimer(minutes: 30) }
            Button("60 minutes") { player.setSleepTimer(minutes: 60) }
        } label: {
            option(timerLabel, symbol: "moon.zzz", on: player.sleepEnd != nil)
        }
        .accessibilityLabel("Sleep timer, \(player.sleepEnd == nil ? "off" : timerLabel)")
    }

    private var timerLabel: String {
        guard let end = player.sleepEnd else { return "Timer" }
        return "\(max(Int((end.timeIntervalSinceNow / 60).rounded(.up)), 1)) min"
    }

    private func toggle(_ text: String, symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { option(text, symbol: symbol, on: on) }
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func option(_ text: String, symbol: String, on: Bool = false) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(on ? Theme.onFill : palette.deep)
                .frame(width: 44, height: 34)
                .background(Capsule().fill(on ? palette.deep : .clear))
            Text(text)
                .font(.roundedText(.caption, .bold))
                .foregroundStyle(palette.deep)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(Rectangle())
    }

    /// Without the extra word there may be no sentence left: then there is nothing to play.
    private func toggleOneNew() {
        oneNew.toggle()
        let words = ListenSources(content: content, progress: progress, session: session).sentences(oneNew: oneNew).shuffled()
        guard !words.isEmpty else { return player.close() }
        player.load(ListenSources.sentenceSource(words), words: words, autoplay: player.isPlaying)
    }

    // MARK: Copying

    /// Puts text on the clipboard and says so for a moment.
    private func copy(_ text: String, note: String) {
        UIPasteboard.general.string = text
        withAnimation(.snappy(duration: 0.25)) { copied = note }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if copied == note { withAnimation(.snappy(duration: 0.25)) { copied = nil } }
        }
    }

    /// The three ways text leaves the app, and the share sheet for apps that take it directly.
    /// `text` gives the text in a form. `what` names it: "Line", "Sentence", "Whole text".
    @ViewBuilder private func copyChoices(_ what: String, text: @escaping (CopyForm) -> String) -> some View {
        Button("Japanese, as written", systemImage: "doc.on.doc") { copy(text(.written), note: "\(what) copied") }
        Button("Kana only", systemImage: "textformat") { copy(text(.kana), note: "\(what) copied in kana") }
        Button("With English", systemImage: "text.justify.left") { copy(text(.full), note: "\(what) copied with English") }
        Divider()
        ShareLink(item: text(.full)) { Label("Share…", systemImage: "square.and.arrow.up") }
    }
}
