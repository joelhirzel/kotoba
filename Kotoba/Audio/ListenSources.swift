import Foundation

extension PodcastPlayer.Source {
    /// The word loop over one list.
    init(_ list: WordList) {
        self.init(title: list.title, kana: list.kana, color: list.color, wordIDs: list.words,
                  key: "list:\(list.id)", symbol: list.symbol)
    }
}

extension PodcastPlayer {
    /// Plays these words. When they are what is loaded already, it carries on where it was.
    func start(_ source: Source, words: [Word]) {
        if self.source?.key == source.key, self.source.map({ Set($0.wordIDs) }) == Set(source.wordIDs) {
            if !isPlaying { play() }
        } else {
            load(source, words: words)
        }
    }

    /// The same for an episode.
    func start(_ episode: Episode) {
        if self.episode?.id == episode.id {
            if !isPlaying { play() }
        } else {
            load(episode)
        }
    }
}

/// What can be played besides lists and episodes, worked out from the words he has met.
struct ListenSources {
    let content: Content
    let progress: ProgressStore
    let session: Session

    /// The words of today's session and whatever else was answered today.
    var today: [Word] { ordered(progress.answeredTodayIDs.union(session.ids)) }
    var learning: [Word] { ordered(progress.startedIDs) }

    /// The words whose sentence can be followed: every word in it has been met, or all but one.
    func sentences(oneNew: Bool) -> [Word] {
        content.followable(slack: oneNew ? 1 : 0) { progress.isStarted($0) }
    }

    static func todaySource(_ words: [Word]) -> PodcastPlayer.Source {
        .init(title: "Today's words", kana: "きょうの ことば", color: "yuzu", wordIDs: words.map(\.id), key: "today", symbol: "sun.max.fill")
    }

    static func learningSource(_ words: [Word]) -> PodcastPlayer.Source {
        .init(title: "Everything I'm learning", kana: "べんきょうちゅう", color: "matcha", wordIDs: words.map(\.id), key: "learning", symbol: "leaf.fill")
    }

    static func sentenceSource(_ words: [Word]) -> PodcastPlayer.Source {
        .init(title: "Japanese only", kana: "にほんごだけ", color: "sky", wordIDs: words.map(\.id), style: .sentences, key: "sentences", symbol: "headphones")
    }

    /// About how long a round of that many sentences takes. A sentence is two and a half seconds on average.
    static func minutes(_ count: Int) -> Int {
        max(Int((Double(count) * (2.5 + PodcastPlayer.sentenceGap) / 60).rounded()), 1)
    }

    /// In the order of the lists. Kanji are for reading, there is nothing to listen to: they stay out of every mix.
    private func ordered(_ ids: Set<String>) -> [Word] {
        content.words(content.inListOrder(ids)).filter { !$0.isKanji }
    }
}
