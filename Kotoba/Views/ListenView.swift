import SwiftUI

struct ListenView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @Environment(Router.self) private var router

    /// Japanese only: also sentences with one word that hasn't been met.
    @AppStorage("listen.oneNew") private var oneNew = false
    /// A conversation with its lines to read along. Off: by ear only, a line shows when it is asked for.
    @AppStorage("listen.text") private var showText = true
    /// The sentence whose meaning is uncovered, by the id of its word. For a conversation, by its line.
    @State private var meaning: String?
    /// The line that was uncovered while the text is hidden.
    @State private var uncovered: String?
    /// What was just copied, in a word or two. Shows for a moment at the bottom.
    @State private var copied: String?

    private var palette: Palette { Palette.named(player.source?.color ?? "lavender") }

    var body: some View {
        @Bindable var player = player
        ScrollView {
            VStack(spacing: 18) {
                topBar
                if let episode = player.episode {
                    lineCard(episode)
                    controls
                    episodeOptions
                    readiness(episode)
                    if showText { script(episode) }
                } else if player.sentencesOnly {
                    sentenceCard
                    controls
                    sentenceOptions
                } else if player.hasQueue {
                    wordCard
                    controls
                    Picker("Mode", selection: $player.mode) {
                        ForEach(PodcastPlayer.Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 4)
                    options
                    upNext
                } else {
                    emptyState
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(palette.tint.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let copied {
                Label(copied, systemImage: "checkmark")
                    .font(.rounded(15, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.ink))
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .sensoryFeedback(.success, trigger: copied) { _, now in now != nil }
        .toolbar(.hidden, for: .navigationBar)
        .animation(.snappy(duration: 0.25), value: player.index)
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

    /// The round button on a card that opens the copy choices.
    private var copyButton: some View {
        Image(systemName: "doc.on.doc")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(palette.deep)
            .frame(width: 36, height: 36)
            .background(Circle().fill(palette.tint))
    }

    // MARK: Top

    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(heading)
                    .font(.rounded(30, .heavy))
                    .foregroundStyle(Theme.ink)
                sourceMenu
            }
            Spacer()
            Onigiri(size: 64, headphones: true, sleepy: player.mode == .sleep && player.isDrill)
        }
        .padding(.top, 12)
    }

    private var heading: String {
        if let episode = player.episode { return episode.title }
        if !player.hasQueue { return "Listen" }
        if player.sentencesOnly { return "Japanese only" }
        return player.mode == .sleep ? "Sleep mix" : "Chores mix"
    }

    private var sourceMenu: some View {
        Menu {
            Button("Today's words", systemImage: "sun.max") { loadToday() }
                .disabled(todayIDs.isEmpty)
            Button("Everything I'm learning", systemImage: "leaf") { loadLearning() }
                .disabled(learningIDs.isEmpty)
            Menu("N5 topics") {
                ForEach(content.n5Lists) { list in
                    Button(list.title) { load(list) }
                }
            }
            if !content.moreLists.isEmpty {
                Menu("More topics") {
                    ForEach(content.moreLists) { list in
                        Button(list.title) { load(list) }
                    }
                }
            }
            Divider()
            if !content.episodes.isEmpty {
                Menu("Conversations & stories") {
                    ForEach(content.episodes) { episode in
                        Button(episode.title, systemImage: episode.isStory ? "book" : "bubble.left.and.bubble.right") { load(episode) }
                    }
                }
            }
            Button("Japanese only", systemImage: "waveform") { loadSentences() }
                .disabled(sentences.isEmpty)
            if player.hasQueue {
                Divider()
                Button("Stop and close", systemImage: "stop.fill", role: .destructive) { player.close() }
            }
        } label: {
            HStack(spacing: 6) {
                Text(player.episode.map { $0.isStory ? "Story" : "Conversation" } ?? (player.sentencesOnly ? "Sentences" : (player.source?.title ?? "Choose words")))
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
            }
            .font(.rounded(16, .bold))
            .foregroundStyle(palette.deep)
            .frame(minHeight: 32)
        }
    }

    // MARK: Card

    private var wordCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(player.source?.kana ?? "")
                    .font(.kana(15))
                    .foregroundStyle(palette.deep)
                Spacer()
                Chip(text: "\(player.index + 1) / \(player.queue.count)", color: palette.deep, fill: palette.tint)
                    .monospacedDigit()
            }
            if let word = player.current {
                VStack(alignment: .leading, spacing: 8) {
                    Text(word.en)
                        .font(.rounded(22, .bold))
                        .foregroundStyle(Theme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    if hidesAnswer {
                        // Chores mode is a quiz: the answer appears when it is spoken.
                        Capsule()
                            .fill(palette.tint)
                            .frame(width: CGFloat(min(word.kana.count * 40, 230)), height: 44)
                            .padding(.vertical, 12)
                            .accessibilityLabel("Answer hidden until it is spoken")
                    } else {
                        Text(word.kana)
                            .font(.kana(word.kana.count > 7 ? 40 : 56))
                            .foregroundStyle(Theme.ink)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                    }
                    if player.step == .example, let ex = word.ex {
                        Text(ex.kanaInPhrases)
                            .accessibilityLabel(ex.kana)
                            .font(.kana(16))
                            .foregroundStyle(Theme.ink2)
                            .transition(.opacity)
                    }
                }
                // Room for two lines of English and the example, so the buttons below don't jump.
                .frame(maxWidth: .infinity, minHeight: 136, alignment: .topLeading)
                .id(word.id)
                .transition(.opacity)
            }
            steps
            ThinBar(value: Double(player.index + 1) / Double(max(player.queue.count, 1)), color: palette.fill, track: palette.tint)
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.white))
    }

    /// Japanese only: the sentence in kana. Its meaning stays covered until it is asked for,
    /// and is covered again with the next sentence.
    private var sentenceCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(player.source?.kana ?? "")
                    .font(.kana(15))
                    .foregroundStyle(palette.deep)
                Spacer()
                Chip(text: "\(player.index + 1) / \(player.queue.count)", color: palette.deep, fill: palette.tint)
                    .monospacedDigit()
                if let ex = player.current?.ex {
                    Menu {
                        Section("Copy this sentence") {
                            copyChoices("Sentence") { ex.copyText(as: $0) }
                        }
                    } label: {
                        copyButton
                    }
                    .accessibilityLabel("Copy this sentence")
                }
            }
            if let word = player.current, let ex = word.ex {
                VStack(alignment: .leading, spacing: 14) {
                    Text(ex.kanaInPhrases)
                        .accessibilityLabel(ex.kana)
                        .font(.kana(24))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        meaning = meaning == word.id ? nil : word.id
                    } label: {
                        if meaning == word.id {
                            Text(ex.en)
                                .font(.rounded(16, .medium))
                                .foregroundStyle(Theme.ink2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Label("Meaning", systemImage: "eye")
                                .font(.rounded(13, .bold))
                                .foregroundStyle(palette.deep)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(palette.tint))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(meaning == word.id ? ex.en : "Show the meaning")
                }
                // Room for three lines of kana and the meaning, so the buttons below don't jump.
                .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
                .id(word.id)
                .transition(.opacity)
            }
            ThinBar(value: Double(player.index + 1) / Double(max(player.queue.count, 1)), color: palette.fill, track: palette.tint)
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.white))
    }

    // MARK: Conversation

    /// The line that is being said: who says it, the kana, and its meaning when asked for.
    private func lineCard(_ episode: Episode) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(episode.kana)
                    .font(.kana(15))
                    .foregroundStyle(palette.deep)
                Spacer()
                Chip(text: "\(player.index + 1) / \(episode.lines.count)", color: palette.deep, fill: palette.tint)
                    .monospacedDigit()
            }
            if let line = player.currentLine {
                let key = "\(episode.id):\(player.index)"
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        nameTag(line.who, in: episode)
                        Spacer()
                        Menu {
                            Section("Copy this line") {
                                copyChoices("Line") { episode.copyText(line, as: $0) }
                            }
                        } label: {
                            copyButton
                        }
                        .accessibilityLabel("Copy this line")
                        Button {
                            player.hear(line: player.index)
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(palette.deep)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(palette.tint))
                        }
                        .accessibilityLabel("Say this line again")
                    }
                    if showText || uncovered == key {
                        Text(line.kana.inPhrases)
                            .accessibilityLabel(line.kana)
                            .font(.kana(22))
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(7)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        // By ear: the line stays covered until it is asked for.
                        Button {
                            uncovered = key
                        } label: {
                            Capsule()
                                .fill(palette.tint)
                                .frame(width: CGFloat(min(line.kana.count * 12, 250)), height: 40)
                                .overlay(Image(systemName: "eye").font(.system(size: 14, weight: .bold)).foregroundStyle(palette.deep))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show this line")
                    }
                    Button {
                        meaning = meaning == key ? nil : key
                    } label: {
                        if meaning == key {
                            Text(line.en)
                                .font(.rounded(16, .medium))
                                .foregroundStyle(Theme.ink2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Label("Meaning", systemImage: "eye")
                                .font(.rounded(13, .bold))
                                .foregroundStyle(palette.deep)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(palette.tint))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(meaning == key ? line.en : "Show the meaning")
                }
                // Room for the longest line and its meaning, so the buttons below don't jump.
                .frame(maxWidth: .infinity, minHeight: 236, alignment: .topLeading)
                .id(key)
                .transition(.opacity)
            }
            ThinBar(value: Double(player.index + 1) / Double(max(episode.lines.count, 1)), color: palette.fill, track: palette.tint)
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.white))
    }

    /// Who is speaking, in the speaker's own colour.
    private func nameTag(_ who: String, in episode: Episode, small: Bool = false) -> some View {
        let colors = episode.palette(of: who)
        return Text(episode.speaker(who)?.name ?? who)
            .font(.kana(small ? 12 : 14))
            .foregroundStyle(colors.deep)
            .padding(.horizontal, small ? 8 : 12)
            .frame(height: small ? 24 : 30)
            .background(Capsule().fill(colors.tint))
    }

    /// A conversation can be slowed down, go round, and be heard without its text.
    private var episodeOptions: some View {
        @Bindable var player = player
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Speed", selection: $player.episodeSpeed) {
                        Text("Slow · 0.75×").tag(0.75)
                        Text("Calm · 0.85×").tag(0.85)
                        Text("As spoken · 1×").tag(1.0)
                    }
                } label: {
                    optionChip(player.episodeSpeed == 1 ? "1×" : String(format: "%.2f×", player.episodeSpeed), symbol: "gauge.with.dots.needle.33percent")
                }
                .accessibilityLabel("Speed")
                Button {
                    player.repeats.toggle()
                } label: {
                    optionChip("Repeat", symbol: player.repeats ? "checkmark" : "repeat", on: player.repeats)
                }
                .accessibilityAddTraits(player.repeats ? .isSelected : [])
                Button {
                    showText.toggle()
                    uncovered = nil
                } label: {
                    optionChip("Text", symbol: showText ? "checkmark" : "eye.slash", on: showText)
                }
                .accessibilityLabel("Show the text")
                .accessibilityAddTraits(showText ? .isSelected : [])
            }
            if let about = player.episode?.about {
                Text(about)
                    .font(.rounded(14, .medium))
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let episode = player.episode, let level = episode.level {
                levelLine(episode, level: level)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Level 2 of 3 · 53 words · about 22 kana a line": the mark, and the two counts it comes from.
    private func levelLine(_ episode: Episode, level: Int) -> some View {
        let counts = [episode.needs.map { "\($0.count) words" }, episode.lineKana.map { "about \($0) kana a line" }]
            .compactMap { $0 }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            LevelBars(level: level)
            Text("Level \(level) of \(Episode.levels)").font(.rounded(14, .bold)).foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
            if !counts.isEmpty {
                Text("· " + counts.joined(separator: " · ")).font(.rounded(14, .medium)).foregroundStyle(Theme.ink2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Ready, or the words still to meet. It is never locked: this only says what to expect.
    private func readiness(_ episode: Episode) -> some View {
        let all = content.words(of: episode) { progress.isStarted($0) }
        let toGo = content.words(all.filter { !progress.isStarted($0) })
        let shown = toGo.prefix(6)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: toGo.isEmpty ? "checkmark.circle.fill" : "leaf.fill")
                    .foregroundStyle(toGo.isEmpty ? Palette.matcha.fill : Palette.persimmon.fill)
                Text(Self.readinessTitle(toGo.count))
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
            }
            Text(toGo.isEmpty
                 ? "You have met all \(all.count) words in this \(episode.kind)."
                 : "of the \(all.count) words in this \(episode.kind). You can listen anyway.")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
            if !toGo.isEmpty {
                VStack(spacing: 0) {
                    ForEach(shown) { word in
                        Button {
                            speaker.say(word.speechText)
                        } label: {
                            HStack(spacing: 12) {
                                Text(word.kana).font(.kana(17)).foregroundStyle(Theme.ink)
                                Text(word.en).font(.rounded(15, .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(word.kana), \(word.en)")
                    }
                    if toGo.count > shown.count {
                        Text("and \(toGo.count - shown.count) more")
                            .font(.rounded(14, .medium))
                            .foregroundStyle(Theme.ink3)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    }
                }
            }
            Button {
                router.open(.episodeWords(episode.id))
            } label: {
                Label(toGo.isEmpty ? "Its words" : (toGo.count == 1 ? "Practise this word" : "Practise these words"), systemImage: "square.grid.2x2")
            }
            .buttonStyle(PillButtonStyle(fill: palette.tint, text: palette.deep))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
    }

    private static func readinessTitle(_ toGo: Int) -> String {
        toGo == 0 ? "Ready" : (toGo == 1 ? "1 word to go" : "\(toGo) words to go")
    }

    /// Every line to read along. A tap says a line again and carries on from there.
    private func script(_ episode: Episode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Text")
                    .font(.rounded(17, .bold))
                    .foregroundStyle(Theme.ink)
                Text("hold a line to copy it")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    Section("Copy the whole \(episode.kind)") {
                        copyChoices("Whole text") { episode.copyText(as: $0) }
                    }
                } label: {
                    Label("Copy all", systemImage: "doc.on.doc")
                        .font(.rounded(13, .bold))
                        .foregroundStyle(palette.deep)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(palette.tint))
                }
                .accessibilityLabel("Copy the whole \(episode.kind)")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
            ForEach(Array(episode.lines.enumerated()), id: \.offset) { i, line in
                Button {
                    player.hear(line: i)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        if !episode.isStory {
                            nameTag(line.who, in: episode, small: true)
                                .frame(width: 62, alignment: .leading)
                        }
                        Text(line.kana.inPhrases)
                            .font(.kana(15))
                            .foregroundStyle(i == player.index ? Theme.ink : Theme.ink2)
                            .lineSpacing(4)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(i == player.index ? palette.tint : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Section("Copy this line") {
                        copyChoices("Line") { episode.copyText(line, as: $0) }
                    }
                } preview: {
                    // The line by itself on white, so it reads while the menu is open.
                    VStack(alignment: .leading, spacing: 8) {
                        Text(line.kana.inPhrases)
                            .font(.kana(18))
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(5)
                        Text(line.en)
                            .font(.rounded(15, .medium))
                            .foregroundStyle(Theme.ink2)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(18)
                    .frame(width: 320, alignment: .leading)
                    .background(.white)
                }
                .accessibilityLabel("\(episode.speaker(line.who)?.name ?? ""): \(line.kana)")
                .accessibilityHint("Says this line again")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
    }

    /// Japanese only has no speed and no pause to set: a timer, and how strict "words you have met" is.
    private var sentenceOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Menu {
                    Button("Off") { player.setSleepTimer(minutes: nil) }
                    Button("15 minutes") { player.setSleepTimer(minutes: 15) }
                    Button("30 minutes") { player.setSleepTimer(minutes: 30) }
                    Button("60 minutes") { player.setSleepTimer(minutes: 60) }
                } label: {
                    optionChip(sleepLabel, symbol: "moon.zzz")
                }
                Button {
                    oneNew.toggle()
                    // Without the extra word there may be no sentence left: then there is nothing to play.
                    if sentences.isEmpty { player.close() } else { loadSentences(autoplay: player.isPlaying) }
                } label: {
                    optionChip("One new word", symbol: oneNew ? "checkmark" : "plus", on: oneNew)
                }
                .accessibilityLabel("Also sentences with one new word")
                .accessibilityAddTraits(oneNew ? .isSelected : [])
            }
            Text(oneNew
                 ? "Example sentences at normal speed. At most one word in each is one you haven't met."
                 : "Example sentences at normal speed, made only of words you have met. They grow with your lists.")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hidesAnswer: Bool {
        player.mode == .chores && player.isPlaying && (player.step == .english || player.step == .answerGap)
    }

    private var steps: some View {
        HStack(spacing: 6) {
            stepPill("English", active: player.step == .english)
            stepPill("pause", active: player.step == .answerGap)
            stepPill("にほんご", active: player.step == .japanese(1))
            stepPill("にほんご", active: player.step == .japanese(2))
        }
        .accessibilityHidden(true)
    }

    private func stepPill(_ text: String, active: Bool) -> some View {
        Text(text)
            .font(.rounded(12, .bold))
            .foregroundStyle(active ? .white : Theme.ink3)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(active ? palette.fill : Theme.badge))
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 28) {
            roundButton("backward.fill", label: "Previous \(unit)", size: 56) { player.previous() }
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 80, height: 80)
                    .background(Circle().fill(Theme.ube))
                    .shadow(color: Theme.ube.opacity(0.3), radius: 10, y: 5)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            roundButton("forward.fill", label: "Next \(unit)", size: 56) { player.next() }
        }
        .padding(.vertical, 4)
    }

    /// What the arrows step through.
    private var unit: String {
        player.episode != nil ? "line" : (player.sentencesOnly ? "sentence" : "word")
    }

    private func roundButton(_ symbol: String, label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(.white))
        }
        .accessibilityLabel(label)
    }

    private var options: some View {
        @Bindable var player = player
        return HStack(spacing: 8) {
            Menu {
                Picker("Speed", selection: $player.speed) {
                    Text("Slow · 0.7×").tag(0.7)
                    Text("Calm · 0.8×").tag(0.8)
                    Text("Normal · 0.9×").tag(0.9)
                    Text("Quick · 1×").tag(1.0)
                }
            } label: {
                optionChip(String(format: "%.1f×", player.speed), symbol: "gauge.with.dots.needle.33percent")
            }
            if player.mode == .chores {
                Menu {
                    Picker("Time to answer", selection: $player.answerGap) {
                        Text("1 second").tag(1.0)
                        Text("3 seconds").tag(3.0)
                        Text("5 seconds").tag(5.0)
                    }
                } label: {
                    optionChip("\(Int(player.answerGap)) s", symbol: "hourglass")
                }
            }
            Menu {
                Button("Off") { player.setSleepTimer(minutes: nil) }
                Button("15 minutes") { player.setSleepTimer(minutes: 15) }
                Button("30 minutes") { player.setSleepTimer(minutes: 30) }
                Button("60 minutes") { player.setSleepTimer(minutes: 60) }
            } label: {
                optionChip(sleepLabel, symbol: "moon.zzz")
            }
            Button {
                player.withExamples.toggle()
            } label: {
                optionChip("Examples", symbol: player.withExamples ? "checkmark" : "plus", on: player.withExamples)
            }
        }
    }

    private var sleepLabel: String {
        guard let end = player.sleepEnd else { return "Timer" }
        let minutes = max(Int((end.timeIntervalSinceNow / 60).rounded(.up)), 1)
        return "\(minutes) min"
    }

    private func optionChip(_ text: String, symbol: String, on: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(text).lineLimit(1)
        }
        .font(.rounded(13, .bold))
        .foregroundStyle(on ? .white : palette.deep)
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(Capsule().fill(on ? palette.fill : .white))
    }

    @ViewBuilder private var upNext: some View {
        if let next = player.upNext, player.queue.count > 1 {
            HStack(spacing: 12) {
                Text("NEXT")
                    .font(.rounded(12, .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.ink3)
                Text(next.kana).font(.kana(17)).foregroundStyle(Theme.ink)
                Text(next.en).font(.rounded(15, .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.7)))
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("English first, a moment to answer, then the Japanese twice. Works with the screen locked, for chores or falling asleep.")
                .font(.rounded(16, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
            sourceButton("Today's words", detail: todayIDs.isEmpty ? "nothing due or answered yet today" : "what you answered or have due today", picture: "☀️", palette: .yuzu) { loadToday() }
                .disabled(todayIDs.isEmpty)
                .opacity(todayIDs.isEmpty ? 0.5 : 1)
            sourceButton("Everything I'm learning", detail: learningIDs.isEmpty ? "no words started yet" : "every word you've started", picture: "🌱", palette: .matcha) { loadLearning() }
                .disabled(learningIDs.isEmpty)
                .opacity(learningIDs.isEmpty ? 0.5 : 1)
            if let first = content.n5Lists.first {
                sourceButton("A whole list", detail: "e.g. \(first.title), or pick one above", picture: first.emoji ?? "📚", palette: first.palette) { load(first) }
            }
            Text("Or Japanese only, at normal speed: a conversation or a story, or example sentences made of words you have met.")
                .font(.rounded(16, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            ForEach(content.episodes) { episode in
                episodeButton(episode)
            }
            let count = sentences.count
            sourceButton("Japanese only", detail: count == 0 ? "no sentence yet, it needs more words" : "\(count) \(count == 1 ? "sentence" : "sentences") · about \(Self.minutes(count)) min", picture: "🎧", palette: .sky) { loadSentences() }
                .disabled(count == 0)
                .opacity(count == 0 ? 0.5 : 1)
        }
        .padding(.top, 6)
    }

    /// A conversation on the shelf: its name, whether he is ready for it, how long and how hard it is.
    private func episodeButton(_ episode: Episode) -> some View {
        let toGo = content.wordsToGo(for: episode) { progress.isStarted($0) }.count
        let mark = toGo == 0 ? Palette.matcha.deep : Palette.persimmon.deep
        return Button {
            load(episode)
        } label: {
            HStack(spacing: 14) {
                Text(episode.emoji ?? "💬")
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(episode.palette.tint))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(episode.title).font(.rounded(17, .bold)).foregroundStyle(Theme.ink).lineLimit(1).layoutPriority(1)
                        Text(episode.kana).font(.kana(13)).foregroundStyle(Theme.ink3).lineLimit(1)
                    }
                    HStack(spacing: 5) {
                        if toGo == 0 {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.matcha.fill)
                        }
                        Text(Self.readinessTitle(toGo)).font(.rounded(14, .bold)).foregroundStyle(mark).lineLimit(1).layoutPriority(1)
                        Text("· " + Self.length(episode, lines: episode.level == nil)).font(.rounded(14, .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                        if let level = episode.level {
                            Spacer(minLength: 6)
                            LevelBars(level: level)
                            Text("Level \(level)").font(.rounded(13, .bold)).foregroundStyle(Theme.ink2).lineLimit(1).fixedSize()
                                .accessibilityHidden(true)
                        }
                    }
                }
                // The whole width between picture and arrow, so the level sits at the same place in every row.
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.fill").foregroundStyle(Theme.ube)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// "24 lines · 1½ min": the minutes to the nearest half, once every line is recorded. Without
    /// `lines` only the minutes, where the row needs its width for the level.
    private static func length(_ episode: Episode, lines: Bool = true) -> String {
        let count = "\(episode.lines.count) lines"
        guard let seconds = episode.seconds else { return count }
        let halves = max(Int((Double(seconds) / 30).rounded()), 1)
        let minutes = (halves / 2 == 0 ? "½" : "\(halves / 2)" + (halves % 2 == 1 ? "½" : "")) + " min"
        return lines ? "\(count) · \(minutes)" : minutes
    }

    private func sourceButton(_ title: String, detail: String, picture: String, palette: Palette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(picture)
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.tint))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(17, .bold)).foregroundStyle(Theme.ink)
                    Text(detail).font(.rounded(14, .medium)).foregroundStyle(Theme.ink2)
                }
                Spacer()
                Image(systemName: "play.fill").foregroundStyle(Theme.ube)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white))
        }
        .buttonStyle(.plain)
    }

    // MARK: Sources

    private func ordered(_ ids: Set<String>) -> [Word] {
        var seen = Set<String>()
        var out: [Word] = []
        for list in content.lists {
            for id in list.words where ids.contains(id) && seen.insert(id).inserted {
                if let w = content.wordsByID[id] { out.append(w) }
            }
        }
        return out
    }

    /// Kanji are for reading, there is nothing to listen to: they stay out of every mix.
    private func spoken(_ ids: Set<String>) -> Set<String> {
        ids.filter { content.wordsByID[$0]?.isKanji != true }
    }

    private var todayIDs: Set<String> { spoken(progress.dueIDs.union(progress.answeredTodayIDs)) }
    private var learningIDs: Set<String> { spoken(progress.startedIDs) }

    private func loadToday() {
        let ids = todayIDs
        let words = ordered(ids)
        // Nothing due and nothing answered yet: keep whatever is playing.
        guard !words.isEmpty else { return }
        player.load(.init(title: "Today's words", kana: "きょうの ことば", color: "lavender", wordIDs: words.map(\.id)), words: words)
    }

    private func loadLearning() {
        let words = ordered(learningIDs)
        guard !words.isEmpty else { return }
        player.load(.init(title: "Everything I'm learning", kana: "べんきょうちゅう", color: "matcha", wordIDs: words.map(\.id)), words: words)
    }

    private func load(_ list: WordList) {
        let words = content.words(in: list)
        player.load(.init(title: list.title, kana: list.kana, color: list.color, wordIDs: list.words), words: words)
    }

    private func load(_ episode: Episode) {
        meaning = nil
        uncovered = nil
        player.load(episode)
    }

    /// The words whose sentence can be followed: every word in it has been met, or all but one.
    private var sentences: [Word] {
        content.followable(slack: oneNew ? 1 : 0) { progress.isStarted($0) }
    }

    /// About how long a round of that many sentences takes. A sentence is two and a half seconds on average.
    private static func minutes(_ count: Int) -> Int {
        max(Int((Double(count) * (2.5 + PodcastPlayer.sentenceGap) / 60).rounded()), 1)
    }

    /// In a new order every time: it should be listening, not remembering what comes next.
    private func loadSentences(autoplay: Bool = true) {
        let words = sentences.shuffled()
        guard !words.isEmpty else { return }
        meaning = nil
        player.load(.init(title: "Japanese only", kana: "にほんごだけ", color: "sky", wordIDs: words.map(\.id), style: .sentences), words: words, autoplay: autoplay)
    }
}

/// How hard an episode is to follow by ear, as rising bars: one filled for the easiest.
struct LevelBars: View {
    let level: Int
    var height: CGFloat = 13

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(1...Episode.levels, id: \.self) { step in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(step <= level ? Theme.ink2 : Theme.ink3.opacity(0.3))
                    .frame(width: 4.5, height: height * CGFloat(step + 1) / CGFloat(Episode.levels + 1))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Level \(level) of \(Episode.levels)")
    }
}
