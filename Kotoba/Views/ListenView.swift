import SwiftUI

struct ListenView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player

    /// Japanese only: also sentences with one word that hasn't been met.
    @AppStorage("listen.oneNew") private var oneNew = false
    /// The sentence whose meaning is uncovered, by the id of its word.
    @State private var meaning: String?

    private var palette: Palette { Palette.named(player.source?.color ?? "lavender") }

    var body: some View {
        @Bindable var player = player
        ScrollView {
            VStack(spacing: 18) {
                topBar
                if player.sentencesOnly {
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
        .toolbar(.hidden, for: .navigationBar)
        .animation(.snappy(duration: 0.25), value: player.index)
    }

    // MARK: Top

    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(!player.hasQueue ? "Listen" : (player.sentencesOnly ? "Japanese only" : (player.mode == .sleep ? "Sleep mix" : "Chores mix")))
                    .font(.rounded(30, .heavy))
                    .foregroundStyle(Theme.ink)
                sourceMenu
            }
            Spacer()
            Onigiri(size: 64, headphones: true, sleepy: player.mode == .sleep && !player.sentencesOnly)
        }
        .padding(.top, 12)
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
            Button("Japanese only", systemImage: "waveform") { loadSentences() }
                .disabled(sentences.isEmpty)
            if player.hasQueue {
                Divider()
                Button("Stop and close", systemImage: "stop.fill", role: .destructive) { player.close() }
            }
        } label: {
            HStack(spacing: 6) {
                Text(player.sentencesOnly ? "Sentences" : (player.source?.title ?? "Choose words"))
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
            roundButton("backward.fill", label: player.sentencesOnly ? "Previous sentence" : "Previous word", size: 56) { player.previous() }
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
            roundButton("forward.fill", label: player.sentencesOnly ? "Next sentence" : "Next word", size: 56) { player.next() }
        }
        .padding(.vertical, 4)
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
            Text("Or Japanese only: example sentences at normal speed, made of words you have met.")
                .font(.rounded(16, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            let count = sentences.count
            sourceButton("Japanese only", detail: count == 0 ? "no sentence yet, it needs more words" : "\(count) \(count == 1 ? "sentence" : "sentences") · about \(Self.minutes(count)) min", picture: "🎧", palette: .sky) { loadSentences() }
                .disabled(count == 0)
                .opacity(count == 0 ? 0.5 : 1)
        }
        .padding(.top, 6)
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
