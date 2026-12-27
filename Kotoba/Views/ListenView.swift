import SwiftUI

/// Everything there is to listen to. The page never changes while something plays: a tap on a row
/// plays it in the bar above the tabs, and a tap on the row that is playing opens the player.
struct ListenView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router

    /// Japanese only: also sentences with one word that hasn't been met. Switched in the player.
    @AppStorage("listen.oneNew") private var oneNew = false

    var body: some View {
        let sources = ListenSources(content: content, progress: progress)
        let today = sources.today
        let learning = sources.learning
        let sentences = sources.sentences(oneNew: oneNew)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                section("Your words", note: "English, a pause, then the Japanese twice") {
                    let todaySource = ListenSources.todaySource(today)
                    row(todaySource, detail: today.isEmpty ? "Nothing due or answered yet today" : Self.count(today.count), enabled: !today.isEmpty) {
                        player.start(todaySource, words: today)
                    }
                    line
                    let learningSource = ListenSources.learningSource(learning)
                    row(learningSource, detail: learning.isEmpty ? "No words started yet" : Self.count(learning.count), enabled: !learning.isEmpty) {
                        player.start(learningSource, words: learning)
                    }
                    line
                    NavigationLink(value: Route.listenTopics) {
                        ListenRow(picture: "🗂️", color: "lavender", title: "One topic", trailing: .chevron) {
                            Text("Choose from your lists")
                        }
                    }
                    .buttonStyle(.plain)
                }
                section("Japanese only", note: "At normal speed") {
                    ForEach(content.episodes) { episode in
                        episodeRow(episode)
                        line
                    }
                    let source = ListenSources.sentenceSource(sentences)
                    row(source, title: "Sentences you can follow",
                        detail: sentences.isEmpty ? "None yet, they need more words" : "\(sentences.count) \(sentences.count == 1 ? "sentence" : "sentences") · \(ListenSources.minutes(sentences.count)) min",
                        enabled: !sentences.isEmpty) {
                        // In a new order every time: it should be listening, not remembering what comes next.
                        player.start(source, words: sentences.shuffled())
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.cream)
        // The title is in the header. This one names the back button of the topics.
        .navigationTitle("Listen")
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Listen")
                .font(.roundedText(.largeTitle, .heavy))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Onigiri(size: 56, headphones: true)
        }
        .padding(.top, 12)
    }

    private func section(_ title: String, note: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.roundedText(.title2, .heavy)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(note).font(.roundedText(.subheadline, .medium)).foregroundStyle(Theme.ink2)
            }
            VStack(spacing: 0, content: rows)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
        }
    }

    private var line: some View { ListenRow<Text>.line }

    static func count(_ words: Int) -> String { words == 1 ? "1 word" : "\(words) words" }

    /// Plays, or opens the player when it is this row that is playing.
    private func tap(_ key: String, play: () -> Void) {
        if player.source?.key == key, player.isPlaying {
            router.playerOpen = true
        } else {
            play()
        }
    }

    private func row(_ source: PodcastPlayer.Source, title: String? = nil, detail: String, enabled: Bool, play: @escaping () -> Void) -> some View {
        Button {
            tap(source.key, play: play)
        } label: {
            ListenRow(picture: source.picture, color: source.color, title: title ?? source.title, trailing: .play(source.key)) {
                Text(detail)
            }
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }

    /// An episode on the shelf: its name, whether he is ready for it, how long and how hard it is.
    private func episodeRow(_ episode: Episode) -> some View {
        let toGo = content.wordsToGo(for: episode) { progress.isStarted($0) }.count
        return Button {
            tap("episode:\(episode.id)") { player.start(episode) }
        } label: {
            ListenRow(picture: episode.emoji ?? "💬", color: episode.color ?? "yuzu", title: episode.title, trailing: .play("episode:\(episode.id)")) {
                HStack(spacing: 6) {
                    Text(Episode.readiness(toGo))
                        .fontWeight(.bold)
                        .foregroundStyle(toGo == 0 ? Palette.matcha.deep : Palette.persimmon.deep)
                    Text("· " + episode.length)
                    if let level = episode.level {
                        LevelBars(level: level).padding(.leading, 4)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Words in this \(episode.kind)", systemImage: "square.grid.2x2") { router.open(.episodeWords(episode.id)) }
        }
    }
}

/// The lists, to play one of them.
struct ListenTopicsView: View {
    @Environment(Content.self) private var content
    @Environment(PodcastPlayer.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                section("N5 topics", lists: content.n5Lists)
                if !content.moreLists.isEmpty { section("More topics", lists: content.moreLists) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Theme.cream)
        .navigationTitle("One topic")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, lists: [WordList]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.roundedText(.title2, .heavy)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(lists) { list in
                    let source = PodcastPlayer.Source(list)
                    Button {
                        if player.source?.key == source.key, player.isPlaying {
                            router.playerOpen = true
                        } else {
                            player.start(source, words: content.words(in: list))
                        }
                    } label: {
                        ListenRow(picture: source.picture, color: list.color, title: list.title, trailing: .play(source.key)) {
                            Text(ListenView.count(list.words.count))
                        }
                    }
                    .buttonStyle(.plain)
                    if list.id != lists.last?.id { ListenRow<Text>.line }
                }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
        }
    }
}

/// One thing to play: picture, name, a line about it, and at the end whether it is playing.
struct ListenRow<Detail: View>: View {
    enum Trailing: Equatable {
        /// The key of what the row plays.
        case play(String)
        case chevron
    }

    @Environment(PodcastPlayer.self) private var player
    let picture: String
    let color: String
    let title: String
    let trailing: Trailing
    @ViewBuilder let detail: Detail

    private var isCurrent: Bool { player.source.map { trailing == .play($0.key) } ?? false }

    var body: some View {
        HStack(spacing: 14) {
            Text(picture)
                .font(.system(size: 26))
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.named(color).tint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.roundedText(.body, .bold))
                    .foregroundStyle(isCurrent ? Theme.ube : Theme.ink)
                detail
                    .font(.roundedText(.subheadline, .medium))
                    .foregroundStyle(Theme.ink2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Group {
                if trailing == .chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink3)
                } else if isCurrent {
                    Image(systemName: "waveform")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.ube)
                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                        .accessibilityLabel(player.isPlaying ? "Playing" : "Paused")
                }
            }
            .frame(width: 24)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The line between two rows, from the text on.
    static var line: some View {
        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 76)
    }
}

extension Episode {
    static func readiness(_ toGo: Int) -> String {
        toGo == 0 ? "Ready" : (toGo == 1 ? "1 word to go" : "\(toGo) words to go")
    }

    /// The minutes to the nearest half once every line is recorded, the number of lines before that.
    var length: String {
        guard let seconds else { return "\(lines.count) lines" }
        let halves = max(Int((Double(seconds) / 30).rounded()), 1)
        return (halves / 2 == 0 ? "½" : "\(halves / 2)" + (halves % 2 == 1 ? "½" : "")) + " min"
    }
}

/// The picture of what is playing, on its colour.
struct SourcePicture: View {
    let source: PodcastPlayer.Source
    let size: CGFloat
    var fill: Color?

    var body: some View {
        Text(source.picture)
            .font(.system(size: size * 0.55))
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(fill ?? Palette.named(source.color).tint))
            .accessibilityHidden(true)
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
