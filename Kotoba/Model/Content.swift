import Foundation
import Observation

struct Example: Codable, Hashable {
    /// Kana with spaces between phrases, for reading.
    let kana: String
    /// Normal mixed script, for the voice.
    let kanji: String
    let en: String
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

    /// What the voice reads: kanji when there is one, so it picks the right pitch accent (箸 vs 橋).
    var speechText: String { say ?? kanji ?? kana }

    var hasKanji: Bool {
        guard let kanji else { return false }
        return kanji.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }
    }

    var isExtra: Bool { tags?.contains("extra") ?? false }
}

struct WordList: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let kana: String
    /// "n5" for the N5 topics, "more" for extra topics made from extra words.
    let section: String
    let symbol: String
    let color: String
    let words: [String]
    /// Where the extra words that aren't N5 start in `words`. Nil when there are none.
    var extrasFrom: Int?

    /// The N5 words of this list, without the extra words.
    var coreWords: ArraySlice<String> { words.prefix(extrasFrom ?? words.count) }
}

private struct ContentFile: Codable {
    let lists: [WordList]
    let words: [Word]
    /// Old word id → new id, for words whose kana or kanji changed (Data/renamed.tsv).
    var renamed: [String: String]?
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
    }

    var n5Lists: [WordList] { lists.filter { $0.section == "n5" } }
    var moreLists: [WordList] { lists.filter { $0.section != "n5" } }

    func list(_ id: String) -> WordList? { lists.first { $0.id == id } }

    func words(in list: WordList) -> [Word] {
        list.words.compactMap { wordsByID[$0] }
    }

    func words(_ ids: some Sequence<String>) -> [Word] {
        ids.compactMap { wordsByID[$0] }
    }
}
