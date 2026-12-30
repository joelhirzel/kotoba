import SwiftUI

/// Every list as one calm row: its symbol, its name and how much of it is started.
struct ListsView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                VStack(spacing: 0) {
                    NavigationLink(value: Route.allWords) {
                        ListRow(symbol: "rectangle.stack.fill", palette: .lavender, title: "All words", kana: "ぜんぶの ことば")
                    }
                    .buttonStyle(.plain)
                    if !content.kanjiLists.isEmpty {
                        ListRow.line
                        rows(content.kanjiLists)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
                section("N5", ids: content.n5Path, parts: Stage.all.map { stage in
                    let ids = content.path.filter { $0.stage == stage }.flatMap(\.ids)
                    return StageBar.Part(done: ids.filter { progress.isStarted($0) }.count, total: ids.count)
                }, lists: content.n5Lists)
                if !content.moreLists.isEmpty {
                    let ids = Array(Set(content.moreLists.flatMap(\.words)))
                    section("More", ids: ids, parts: [], lists: content.moreLists)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(PageBackground())
        // The title is in the header. This one names the back button of a list.
        .navigationTitle("Lists")
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lists")
                    .font(.rounded(32, .bold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("リスト")
                    .font(.kana(15))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            NavigationLink(value: Route.search) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.card))
            }
            .accessibilityLabel("Search")
        }
        .padding(.top, 8)
    }

    /// The bar has a piece for each round, so it shows which round the words are in.
    private func section(_ title: String, ids: [String], parts: [StageBar.Part], lists: [WordList]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(title).font(.rounded(22, .bold)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if parts.isEmpty { Spacer() } else { StageBar(parts: parts, color: Theme.ube, height: 6) }
                Text("\(ids.filter { progress.isStarted($0) }.count)/\(ids.count)")
                    .font(.rounded(14, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 0) { rows(lists) }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
        }
    }

    private func rows(_ lists: [WordList]) -> some View {
        ForEach(lists) { list in
            NavigationLink(value: Route.list(list.id)) {
                ListRow(symbol: list.symbol, palette: list.palette, title: list.title, kana: list.kana,
                        share: Double(list.words.filter { progress.isStarted($0) }.count) / Double(max(list.words.count, 1)))
            }
            .buttonStyle(.plain)
            if list.id != lists.last?.id { ListRow.line }
        }
    }
}

struct ListRow: View {
    let symbol: String
    let palette: Palette
    let title: String
    let kana: String
    /// How much of it is started, 0 to 1. Nil for a page that isn't a list.
    var share: Double?

    var body: some View {
        HStack(spacing: 14) {
            SymbolTile(symbol: symbol, palette: palette, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.rounded(17, .semibold)).foregroundStyle(Theme.ink)
                Text(kana).font(.kana(13)).foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if let share {
                ProgressRing(value: share, color: palette.fill)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink3)
                    .frame(width: 24)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 68)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The line between two rows, from the text on.
    static var line: some View {
        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 74)
    }
}

/// A symbol on its softly tinted tile: the picture of a list, an episode or anything that plays.
struct SymbolTile: View {
    let symbol: String
    let palette: Palette
    var size: CGFloat = 46
    var fill: Color?

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(palette.deep)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(fill ?? palette.tint))
            .accessibilityHidden(true)
    }
}

struct ListIcon: View {
    let list: WordList
    var size: CGFloat = 46

    var body: some View { SymbolTile(symbol: list.symbol, palette: list.palette, size: size) }
}

struct ProgressRing: View {
    let value: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 3.5)
            Circle().trim(from: 0, to: value)
                .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(value > 0 ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .accessibilityElement()
        .accessibilityLabel("\(Int((value * 100).rounded())) percent started")
    }
}

/// Finds a word by its English, its kana, its kanji or typed in Latin letters (taberu), and lists by name.
struct SearchView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var text = ""
    @State private var typing = true
    @State private var pass = Pass()
    @State private var detail: Word?

    var body: some View {
        let lists = foundLists
        let words = foundWords
        ScrollView {
            VStack(spacing: 20) {
                if !lists.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(lists) { list in
                            NavigationLink(value: Route.list(list.id)) {
                                ListRow(symbol: list.symbol, palette: list.palette, title: list.title, kana: list.kana,
                                        share: Double(list.words.filter { progress.isStarted($0) }.count) / Double(max(list.words.count, 1)))
                            }
                            .buttonStyle(.plain)
                            if list.id != lists.last?.id { ListRow.line }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
                }
                if !words.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(words) { word in
                            WordRow(word: word, palette: content.homeList[word.id]?.palette ?? .lavender, way: nil, pass: pass, onDetail: { detail = $0 })
                            if word.id != words.last?.id { RowDivider() }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                if !query.isEmpty, lists.isEmpty, words.isEmpty { nothing }
            }
            // With nothing in it the page would be as narrow as its padding, and the background with it.
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(PageBackground())
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, isPresented: $typing, placement: .navigationBarDrawer(displayMode: .always))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .sheet(item: $detail) { WordDetail(word: $0, palette: content.homeList[$0.id]?.palette ?? .lavender) }
    }

    private var nothing: some View {
        VStack(spacing: 10) {
            Onigiri(size: 72)
            Text("Nothing found")
                .font(.roundedText(.subheadline, .medium))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 48)
    }

    private var query: String { text.trimmingCharacters(in: .whitespaces).lowercased() }

    private var foundLists: [WordList] {
        let q = query
        return q.isEmpty ? [] : content.lists.filter { $0.title.lowercased().contains(q) || $0.kana.contains(q) }
    }

    /// Words that begin with it come first.
    private var foundWords: [Word] {
        let q = query
        guard !q.isEmpty else { return [] }
        let kana = (q.applyingTransform(.latinToHiragana, reverse: false) ?? q).replacingOccurrences(of: " ", with: "")
        func rank(_ w: Word) -> Int? {
            let en = w.en.lowercased(), own = w.kana.replacingOccurrences(of: " ", with: "")
            let hira = own.applyingTransform(.hiraganaToKatakana, reverse: true) ?? own
            if own == kana || hira == kana || w.kanji == q || en == q || en == "to " + q { return 0 }
            if en.hasPrefix(q) || en.hasPrefix("to " + q) || own.hasPrefix(kana) || hira.hasPrefix(kana) { return 1 }
            if en.contains(q) || w.kanji?.contains(q) == true || (kana.count > 1 && hira.contains(kana)) { return 2 }
            return nil
        }
        return content.wordIDs.compactMap { content.wordsByID[$0] }.enumerated()
            .compactMap { place, word in rank(word).map { (rank: $0, place: place, word: word) } }
            .sorted { ($0.rank, $0.place) < ($1.rank, $1.place) }
            .prefix(60).map(\.word)
    }
}
