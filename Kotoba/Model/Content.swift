import Foundation
import Observation

struct Example: Codable, Hashable {
    /// Kana with spaces between phrases, for reading.
    let kana: String
    /// Normal mixed script, for the voice.
    let kanji: String
    let en: String
    /// The words of the app the sentence uses, worked out by Tools/sentence_words.py. Each is a list of
    /// alternatives: one of them met is enough. Nil when the sentence hasn't been looked at.
    var needs: [[String]]?
    /// How many of its words are in none of the lists. Nil for none.
    var outside: Int?

    /// The kana for a few big lines, see `String.inPhrases`.
    var kanaInPhrases: String { kana.inPhrases }

    /// How many words of the sentence haven't been met. A word outside the lists always counts.
    /// Nil when it isn't known which words the sentence uses.
    func unknown(met: (String) -> Bool) -> Int? {
        guard let needs else { return nil }
        return (outside ?? 0) + needs.filter { alternatives in !alternatives.contains(where: met) }.count
    }
}

extension String {
    /// Kana with spaces between phrases, for a few big lines: a line may only end at a space between
    /// phrases or after a comma or a full stop, never inside a word. A piece too long for one line is
    /// left to break where it has to.
    var inPhrases: String {
        split(separator: " ").map { phrase in
            var pieces: [String] = []
            var piece = ""
            for character in phrase {
                piece.append(character)
                if character == "、" || character == "。" {
                    pieces.append(piece)
                    piece = ""
                }
            }
            if !piece.isEmpty { pieces.append(piece) }
            return pieces.map { $0.count > 11 ? $0 : $0.map(String.init).joined(separator: "\u{2060}") }.joined()
        }.joined(separator: " ")
    }
}

/// One line of a listening episode, said by one speaker.
struct EpisodeLine: Codable, Hashable {
    /// The speaker's letter in the episode's file.
    let who: String
    /// Normal mixed script, as the voice read it.
    let text: String
    /// Kana with spaces between phrases, for reading.
    let kana: String
    let en: String
    /// The name of its recording in the app, without ".mp3".
    let audio: String
}

struct EpisodeSpeaker: Codable, Hashable {
    let id: String
    /// In kana.
    let name: String
    /// Who it is, in English.
    var en: String?
}

/// Something longer to listen to in Japanese only: a conversation, one recording per line
/// (Data/episodes). It is never locked. The app only says whether every word in it has been met.
struct Episode: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let kana: String
    var about: String?
    /// An SF Symbol.
    var symbol: String?
    var color: String?
    let speakers: [EpisodeSpeaker]
    let lines: [EpisodeLine]
    /// The words of the app it uses, as for an example sentence: each is a list of alternatives.
    /// Nil when that hasn't been worked out.
    var needs: [[String]]?
    /// How many of its words are in none of the lists. Nil for none.
    var outside: Int?
    /// How long it plays at the speakers' own pace. Nil until every line is recorded.
    var seconds: Int?
    /// How hard it is to follow by ear, 1 to `Episode.levels`: a rough mark the build works out from
    /// how many different words it uses and how long its lines are (Tools/build_content.py,
    /// episode_level). Nil when its words haven't been worked out.
    var level: Int?
    /// The kana in one of its lines, on average: the second thing the level comes from.
    var lineKana: Int?

    /// The highest level there is.
    static let levels = 3

    func speaker(_ id: String) -> EpisodeSpeaker? { speakers.first { $0.id == id } }

    /// Where a speaker comes in the episode, for a colour of their own.
    func place(of id: String) -> Int { speakers.firstIndex { $0.id == id } ?? 0 }

    /// One voice tells it: a story. Two: a conversation.
    var isStory: Bool { speakers.count == 1 }
    /// What to call it in a sentence.
    var kind: String { isStory ? "story" : "conversation" }
}

/// How Japanese text leaves the app, to paste into a translator or give to an AI.
enum CopyForm {
    /// As it is written in Japan, with kanji: what a translator reads best.
    case written
    /// Kana only, as the app shows it.
    case kana
    /// Written, kana and English, one under the other.
    case full
}

extension Episode {
    /// One line as plain text. With `named` it starts with who says it, which a story doesn't need.
    func copyText(_ line: EpisodeLine, as form: CopyForm, named: Bool = false) -> String {
        let name = named && !isStory ? (speaker(line.who).map { "\($0.name): " } ?? "") : ""
        switch form {
        case .written: return name + line.text
        case .kana: return name + line.kana
        case .full:
            // A line that is kana anyway isn't written twice.
            let same = line.kana.replacingOccurrences(of: " ", with: "") == line.text
            return ([name + line.text] + (same ? [] : [line.kana]) + [line.en]).joined(separator: "\n")
        }
    }

    /// Every line, each on its own, with the speakers' names in a conversation.
    func copyText(as form: CopyForm) -> String {
        lines.map { copyText($0, as: form, named: true) }.joined(separator: form == .full ? "\n\n" : "\n")
    }
}

extension Example {
    func copyText(as form: CopyForm) -> String {
        switch form {
        case .written: kanji
        case .kana: kana
        case .full: [kanji, kana, en].joined(separator: "\n")
        }
    }
}

/// A word that shows a kanji in use, on the kanji's sheet.
struct Use: Codable, Hashable {
    /// How the word is written.
    let kanji: String
    let kana: String
    let en: String
    /// What the voice reads: the same text as for the word itself, so its recording is found.
    let say: String
}

struct Word: Codable, Identifiable, Hashable {
    let id: String
    let kana: String
    /// The usual written form, when it differs from the kana.
    let kanji: String?
    let en: String
    let pos: String?
    let ex: Example?
    let tags: [String]?
    /// Set when the kanji alone could be read several ways (方: ほう or かた), so the voice reads the kana.
    let say: String?
    /// The round an N5 word belongs to (Data/stages.tsv): 1 essentials, 2 everyday, 3 the rest. Nil beyond N5.
    var stage: Int?
    /// "kanji" for an entry of the kanji list (Data/kanji_n5.tsv): `kanji` is the character,
    /// `kana` its readings, `en` its meaning. Nil for words.
    var kind: String?
    /// Words that use the kanji, for a kanji entry.
    var uses: [Use]?

    /// One character to read, not a word: shown kanji first, and left out of Listen.
    var isKanji: Bool { kind == "kanji" }

    /// What the voice reads: kanji when there is one, so it picks the right pitch accent (箸 vs 橋).
    var speechText: String { say ?? kanji ?? kana }

    var hasKanji: Bool {
        guard let kanji else { return false }
        return kanji.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }
    }

    var isExtra: Bool { tags?.contains("extra") ?? false }

    /// The polite form of a verb in kana (たべる → たべます), made by rule from its type. Nil for other words.
    var polite: String? { Self.polite(kana, pos: pos) }

    /// The polite form as the voice reads it: from the written form, like `speechText`.
    var politeSpeech: String? { Self.polite(say ?? kanji ?? kana, pos: pos) }

    /// ます in place of the plain ending. The lists give each verb's type: one-step verbs drop る,
    /// five-step verbs change their last kana to the い row, する and くる go their own way.
    static func polite(_ plain: String, pos: String?) -> String? {
        guard let pos, let last = plain.last else { return nil }
        let stem = String(plain.dropLast())
        switch pos {
        case "verb-ru":
            return last == "る" ? stem + "ます" : nil
        case "verb-u":
            let row: [Character: String] = ["う": "い", "く": "き", "ぐ": "ぎ", "す": "し", "つ": "ち", "ぬ": "に", "ぶ": "び", "む": "み", "る": "り"]
            return row[last].map { stem + $0 + "ます" }
        case "verb-irr":
            if plain.hasSuffix("する") { return plain.dropLast(2) + "します" }
            if plain.hasSuffix("くる") { return plain.dropLast(2) + "きます" }
            if plain.hasSuffix("来る") { return plain.dropLast(2) + "来ます" }
            return nil
        default:
            return nil
        }
    }
}

struct WordList: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let kana: String
    /// "n5" for the N5 topics, "more" for extra topics made from extra words, "kanji" for kanji lists.
    let section: String
    /// An SF Symbol, the list's picture everywhere.
    let symbol: String
    let color: String
    /// N5 words in round order (essentials first), then the extra words.
    let words: [String]
    /// Where the extra words that aren't N5 start in `words`. Nil when there are none.
    var extrasFrom: Int?

    /// The N5 words of this list, without the extra words.
    var coreWords: ArraySlice<String> { words.prefix(extrasFrom ?? words.count) }
}

/// The rounds through N5. Every list is learned in parallel: round 1 of each list, then round 2, then round 3.
enum Stage {
    static let all = [1, 2, 3]

    static func name(_ stage: Int?) -> String {
        switch stage {
        case 1: "Essentials"
        case 2: "Everyday"
        case 3: "Rest of N5"
        default: "Beyond N5"
        }
    }

    static func title(_ stage: Int?) -> String {
        stage.map { "Round \($0) · \(name($0))" } ?? "More words · Beyond N5"
    }
}

/// About ten words that are practised as one round, top to bottom, until they sit.
struct WordGroup: Identifiable, Hashable {
    let id: String
    let listID: String
    /// 1, 2 or 3 for N5 words, nil for the words beyond N5.
    let stage: Int?
    /// In list order.
    let ids: [String]

    static let size = 10

    /// Tens, with a short tail joining the group before it.
    static func split(_ ids: [String], listID: String, stage: Int?) -> [WordGroup] {
        var parts = stride(from: 0, to: ids.count, by: size).map { Array(ids[$0..<min($0 + size, ids.count)]) }
        if parts.count > 1, let last = parts.last, last.count <= 3 {
            parts.removeLast()
            parts[parts.count - 1] += last
        }
        return parts.map { WordGroup(id: "group:" + $0[0], listID: listID, stage: stage, ids: $0) }
    }

    /// A new order that differs from the one on screen.
    func mixed(after current: [String]?) -> [String] {
        guard ids.count > 1 else { return ids }
        var next = ids.shuffled()
        while next == (current ?? ids) { next = ids.shuffled() }
        return next
    }
}

private struct ContentFile: Codable {
    let lists: [WordList]
    let words: [Word]
    /// Old word id → new id, for words whose kana or kanji changed (Data/renamed.tsv).
    var renamed: [String: String]?
    var episodes: [Episode]?
}

/// The bundled word lists. Read-only; progress lives in `ProgressStore`.
@Observable
final class Content {
    let lists: [WordList]
    let wordsByID: [String: Word]
    /// Every N5 word once, in list order. New words are added from here.
    let n5Path: [String]
    /// For each word, the first list it appears in.
    let homeList: [String: WordList]
    /// Old word id → new id, so progress follows a corrected word.
    let renamed: [String: String]
    /// Each list cut into groups of about ten, round by round, by list id.
    let groups: [String: [WordGroup]]
    /// The way through N5: round 1 of every list in list order, then round 2, then round 3.
    let path: [WordGroup]
    /// What comes after N5: the extra words of each N5 list, then the extra topic lists.
    let beyondPath: [WordGroup]
    /// Every word of the word lists once, N5 and beyond. Kanji aren't in here.
    let wordIDs: [String]
    /// The listening episodes, in the order they were written for.
    let episodes: [Episode]
    /// Where each word comes on the way through the lists: round 1 of every list, round 2, round 3, the rest.
    let learningPlace: [String: Int]
    /// Every word of the word lists once, in the order they are learned (`learningPlace`).
    let learningOrder: [String]

    init() {
        let url = Bundle.main.url(forResource: "content", withExtension: "json")
        let file: ContentFile
        if let url, let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(ContentFile.self, from: data) {
            file = decoded
        } else {
            file = ContentFile(lists: [], words: [])
        }
        lists = file.lists
        renamed = file.renamed ?? [:]
        episodes = file.episodes ?? []
        wordsByID = Dictionary(file.words.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var seen = Set<String>()
        var path: [String] = []
        var home: [String: WordList] = [:]
        for list in file.lists {
            for id in list.words {
                if home[id] == nil { home[id] = list }
                if list.section == "n5", list.coreWords.contains(id), seen.insert(id).inserted { path.append(id) }
            }
        }
        n5Path = path
        homeList = home

        var groups: [String: [WordGroup]] = [:]
        let stageOf = Dictionary(file.words.map { ($0.id, $0.stage ?? 3) }, uniquingKeysWith: { a, _ in a })
        for list in file.lists {
            var out: [WordGroup] = []
            if list.section == "n5" {
                for stage in Stage.all {
                    let ids = list.coreWords.filter { stageOf[$0] == stage }
                    out += WordGroup.split(Array(ids), listID: list.id, stage: stage)
                }
                out += WordGroup.split(Array(list.words.dropFirst(list.coreWords.count)), listID: list.id, stage: nil)
            } else {
                out = WordGroup.split(list.words, listID: list.id, stage: nil)
            }
            groups[list.id] = out
        }
        self.groups = groups
        let n5 = file.lists.filter { $0.section == "n5" }
        self.path = Stage.all.flatMap { stage in
            n5.flatMap { list in (groups[list.id] ?? []).filter { $0.stage == stage } }
        }
        let more = file.lists.filter { $0.section != "n5" && $0.section != "kanji" }
        beyondPath = (n5 + more).flatMap { list in (groups[list.id] ?? []).filter { $0.stage == nil } }
        var all = Set<String>()
        wordIDs = (n5 + more).flatMap(\.words).filter { all.insert($0).inserted }
        var place: [String: Int] = [:]
        var order: [String] = []
        for id in (self.path + beyondPath).flatMap(\.ids) where place[id] == nil {
            place[id] = place.count
            order.append(id)
        }
        learningPlace = place
        learningOrder = order
    }

    var n5Lists: [WordList] { lists.filter { $0.section == "n5" } }
    var kanjiLists: [WordList] { lists.filter { $0.section == "kanji" } }
    var moreLists: [WordList] { lists.filter { $0.section != "n5" && $0.section != "kanji" } }

    func list(_ id: String) -> WordList? { lists.first { $0.id == id } }

    func words(in list: WordList) -> [Word] {
        list.words.compactMap { wordsByID[$0] }
    }

    func words(_ ids: some Sequence<String>) -> [Word] {
        ids.compactMap { wordsByID[$0] }
    }

    /// These words once each, in the order of the lists: list by list, top to bottom.
    func inListOrder(_ ids: Set<String>) -> [String] {
        var seen = Set<String>()
        return lists.flatMap(\.words).filter { ids.contains($0) && seen.insert($0).inserted }
    }

    /// The words an episode uses, each once, in the order of the lists. Of words that sound the same
    /// (私 as わたし or わたくし) it is the one that has been met, else the one that comes first on the
    /// way through the lists. A kanji that stands for a word comes last.
    func words(of episode: Episode, met: (String) -> Bool) -> [String] {
        let chosen = Set((episode.needs ?? []).compactMap { alternatives in
            alternatives.first(where: met)
                ?? alternatives.min { (learningPlace[$0] ?? .max) < (learningPlace[$1] ?? .max) }
        })
        return (wordIDs + kanjiLists.flatMap(\.words)).filter(chosen.contains)
    }

    /// The words of an episode that haven't been met. None left: ready to listen.
    func wordsToGo(for episode: Episode, met: (String) -> Bool) -> [String] {
        words(of: episode, met: met).filter { !met($0) }
    }

    /// The words whose example sentence can be followed by ear, in list order: at most `slack` of the
    /// sentence's words haven't been met. A word with a twin (速い and 早い, both はやい) counts as met
    /// when either is, so a sentence can be offered before its own word has come up.
    func followable(slack: Int = 0, met: (String) -> Bool) -> [Word] {
        wordIDs.compactMap { wordsByID[$0] }.filter { word in
            guard let unknown = word.ex?.unknown(met: met) else { return false }
            return unknown <= slack
        }
    }
}
