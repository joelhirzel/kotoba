import SwiftUI

/// Every word of the word lists on one page, with what the app has counted for it.
/// Filter to the words that need work, sort them, and practise right here: rows work as in a list,
/// so a swipe is practice and never moves a plant.
///
/// The words on the page are fixed when the filter, the order or the list is chosen. They don't
/// change while he practises, so no row moves or disappears under his finger.
///
/// With an episode it is the same page for the words of that conversation only, opened on the
/// ones he hasn't met: a swipe plants a word, and with the last one the episode is ready.
struct AllWordsView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @Environment(Router.self) private var router

    /// The listening episode whose words are shown. Nil for every word.
    private let episodeID: String?

    @AppStorage("list.facing") private var facing: Facing = .japanese
    @AppStorage("list.sound") private var sound = true
    /// An episode's page keeps its own filter and order, so the All words page stays as he left it.
    @AppStorage private var filter: WordFilter
    @AppStorage private var sort: WordSort
    /// One list, or every word list when empty.
    @AppStorage("book.list") private var listID = ""
    @State private var pass = Pass()
    /// The words on the page, cut into the pieces that are shown. Nil until the page has opened.
    @State private var parts: [Part]?
    @State private var detail: Word?
    @State private var rounds = 0

    init(episodeID: String? = nil) {
        self.episodeID = episodeID
        _filter = AppStorage(wrappedValue: .all, episodeID == nil ? "book.filter" : "episode.filter")
        _sort = AppStorage(wrappedValue: .list, episodeID == nil ? "book.sort" : "episode.sort")
    }

    private var episode: Episode? { episodeID.flatMap { id in content.episodes.first { $0.id == id } } }
    private var palette: Palette { episode?.palette ?? .lavender }

    /// A run of words under one title: a list in list order, everything in the other orders.
    private struct Part: Identifiable {
        let id: String
        let list: WordList?
        let groups: [WordGroup]
        var count: Int { groups.reduce(0) { $0 + $1.ids.count } }
    }

    var body: some View {
        let records = progress.records
        let counts = WordBook.counts(scope, records: records)
        let ids = shownIDs
        let anyOpen = ids.contains { pass.isOpen($0) }

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    header(counts, ids: ids)
                    VStack(spacing: 0) {
                        controls(counts, shown: ids.count)
                        if ids.isEmpty {
                            empty
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(parts ?? []) { part in
                                    if let list = part.list {
                                        listTitle(list, count: part.count)
                                    }
                                    ForEach(part.groups) { group in
                                        groupView(group, records: records, proxy: proxy)
                                    }
                                }
                            }
                            footer
                        }
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 40)
                    .frame(maxWidth: .infinity)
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
                palette.tint
                Color.white
            }
            .ignoresSafeArea()
        }
        .navigationTitle(episode?.title ?? "All words")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The big title in the header is enough.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
            ToolbarItemGroup(placement: .topBarTrailing) {
                DirectionMenu(facing: $facing)
                Button {
                    if anyOpen { pass.restart() } else { pass.revealAll(ids) }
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
                    Button("Listen to these words", systemImage: "headphones") { listen(ids) }
                        .disabled(ids.isEmpty)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .sheet(item: $detail) { word in
            WordDetail(word: word, palette: content.homeList[word.id]?.palette ?? palette)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: rounds)
        .onAppear {
            if facing == .open { facing = .japanese }
            guard parts == nil else { return }
            if let episode {
                // Opened for the words still to meet. With none left, for all of them.
                let toGo = content.wordsToGo(for: episode) { progress.isStarted($0) }
                let start: WordFilter = toGo.isEmpty ? .all : .fresh
                // Changing them rebuilds the page. Unchanged, nothing does: build it here.
                if filter == start, sort == .list { rebuild() }
                filter = start
                sort = .list
            } else {
                rebuild()
            }
        }
        .onChange(of: filter) { rebuild() }
        .onChange(of: sort) { rebuild() }
        .onChange(of: listID) { rebuild() }
        .onChange(of: facing) { pass.restart() }
    }

    // MARK: What is shown

    /// The chosen list. Nil for every word list, and for a list that is gone.
    private var list: WordList? {
        guard episode == nil, let list = content.list(listID), list.section != "kanji" else { return nil }
        return list
    }

    /// The words the filter chooses from, in the order of the lists.
    private var scope: [String] {
        if let episode { return content.words(of: episode) { progress.isStarted($0) } }
        return list?.words ?? content.wordIDs
    }

    private var shownIDs: [String] { (parts ?? []).flatMap { $0.groups.flatMap(\.ids) } }

    /// Chooses the words again. Only when the filter, the order or the list changes, and when the page opens.
    private func rebuild() {
        let ids = WordBook.ids(scope, filter: filter, sort: sort, records: progress.records)
        var out: [Part] = []
        if sort == .list {
            // In list order the words stay under the name of their list.
            var run: [String] = []
            var home: WordList?
            func close() {
                if let home, !run.isEmpty {
                    out.append(Part(id: home.id, list: home, groups: WordGroup.split(run, listID: home.id, stage: nil)))
                }
                run = []
            }
            for id in ids {
                let next = content.homeList[id]
                if next?.id != home?.id {
                    close()
                    home = next
                }
                run.append(id)
            }
            close()
        } else if !ids.isEmpty {
            out = [Part(id: "all", list: nil, groups: WordGroup.split(ids, listID: "all", stage: nil))]
        }
        parts = out
        pass.restart()
    }

    // MARK: Header

    private func header(_ counts: [WordFilter: Int], ids: [String]) -> some View {
        let total = counts[.all] ?? 0
        let started = total - (counts[.fresh] ?? 0)
        let hard = counts[.hard] ?? 0
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(episode?.title ?? "All words")
                    .font(.rounded(32, .heavy))
                    .foregroundStyle(Theme.ink)
                Text(episode.map { "\($0.kana)の ことば" } ?? "ぜんぶの ことば")
                    .font(.kana(18))
                    .foregroundStyle(palette.deep)
                Text("\(total) words · \(started) started · \(hard) hard")
                    .font(.rounded(14, .semibold))
                    .foregroundStyle(Theme.ink2)
                    .padding(.top, 2)
                Button {
                    listen(ids)
                } label: {
                    Label("Listen to these", systemImage: "headphones")
                }
                .buttonStyle(PillButtonStyle(fill: .white, text: palette.deep))
                .disabled(ids.isEmpty)
                .opacity(ids.isEmpty ? 0.5 : 1)
                .padding(.top, 8)
            }
            Spacer(minLength: 12)
            Text(episode?.emoji ?? "🗂️")
                .font(.system(size: 54))
                .rotationEffect(.degrees(6))
                .frame(width: 96, height: 96)
                .background(Circle().fill(.white.opacity(0.6)))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 48)
    }

    // MARK: Filter and order

    private func controls(_ counts: [WordFilter: Int], shown: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WordFilter.allCases) { f in
                        Button {
                            filter = f
                        } label: {
                            chip(f, count: counts[f] ?? 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == f ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 8) {
                // An episode's words are few: no list to choose.
                if episode == nil { listMenu }
                Menu {
                    Picker("Order", selection: $sort) {
                        ForEach(WordSort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    menuLabel(sort.title, symbol: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Order: \(sort.title)")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            Text(caption(shown))
                .font(.rounded(13, .medium))
                .foregroundStyle(Theme.ink3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }

    private var listMenu: some View {
        Menu {
            Picker("List", selection: $listID) {
                Text("All lists").tag("")
                Section("N5 topics") {
                    ForEach(content.n5Lists) { Text($0.title).tag($0.id) }
                }
                if !content.moreLists.isEmpty {
                    Section("More topics") {
                        ForEach(content.moreLists) { Text($0.title).tag($0.id) }
                    }
                }
            }
        } label: {
            menuLabel(list?.title ?? "All lists", symbol: "square.grid.2x2")
        }
        .accessibilityLabel("List: \(list?.title ?? "all lists")")
    }

    private func chip(_ f: WordFilter, count: Int) -> some View {
        let on = filter == f
        return HStack(spacing: 6) {
            Text(f.title)
            Text("\(count)")
                .monospacedDigit()
                .opacity(on ? 0.8 : 0.6)
        }
        .font(.rounded(14, .bold))
        .foregroundStyle(on ? .white : palette.deep)
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Capsule().fill(on ? palette.fill : palette.tint))
        .contentShape(Capsule())
    }

    private func menuLabel(_ text: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .font(.rounded(14, .bold))
        .foregroundStyle(Theme.ink2)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().stroke(Theme.line, lineWidth: 1.5))
        .contentShape(Capsule())
    }

    /// What is on the page, and for "Hard" what the word means here.
    private func caption(_ shown: Int) -> String {
        let words = shown == 1 ? "1 word" : "\(shown.formatted()) words"
        switch filter {
        case .hard: return "\(words) missed twice or more in review and not a bud again yet."
        case .small: return "\(words): seeds, sprouts and young plants."
        case .grown: return "\(words): buds, flowers and full blooms."
        case .fresh: return episode == nil
            ? "\(words) you haven't met. A swipe plants one."
            : "\(words) of this \(episode?.kind ?? "conversation") you haven't met. A swipe plants one, and with the last one it is ready."
        case .all: return words + "."
        }
    }

    // MARK: Rows

    /// The name of a list above its words, in list order.
    private func listTitle(_ list: WordList, count: Int) -> some View {
        HStack(spacing: 8) {
            ListPicture(list: list, size: 14)
            Text(list.title.uppercased())
                .font(.rounded(12, .heavy))
                .tracking(1)
                .foregroundStyle(list.palette.deep)
                .lineLimit(1)
                // The line beside it takes what is left, not the other way round.
                .layoutPriority(1)
            Rectangle().fill(Theme.line).frame(height: 1)
            Text("\(count)")
                .font(.rounded(12, .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink3)
        }
        .padding(.leading, 34)
        .padding(.trailing, 16)
        .frame(height: 40)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Ten rows and their footer, as in a list.
    private func groupView(_ group: WordGroup, records: [String: WordRecord], proxy: ScrollViewProxy) -> some View {
        let words = content.words(group.ids)
        return VStack(spacing: 0) {
            ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                let note = WordBook.note(records[word.id], filter: filter, sort: sort)
                WordRow(word: word, palette: content.homeList[word.id]?.palette ?? palette,
                        way: facing.way(word.id, in: progress), pass: pass,
                        note: note?.text, noteWarns: note?.warns ?? false, onReveal: revealed) { detail = $0 }
                if i < words.count - 1 { DashedDivider() }
            }
            GroupFooter(ids: group.ids, pass: pass, palette: palette, retryMissed: {
                pass.cover(group.ids.filter { pass.marks[$0] == false })
                rounds += 1
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(group.id, anchor: .top) }
            }) {
                pass.cover(group.ids)
                rounds += 1
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(group.id, anchor: .top) }
            }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
        }
        .padding(.bottom, 8)
        .id(group.id)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Onigiri(size: 72)
            Text(emptyText)
                .font(.rounded(15, .medium))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity)
    }

    private var emptyText: String {
        switch filter {
        case .hard: "No hard words here. A word lands on this page when you miss it twice in review, and leaves when it is a bud again."
        case .small: "No seeds or sprouts here."
        case .grown: "No buds or flowers here yet. A word is a bud after three reviews in a row that you knew."
        case .fresh: episode == nil ? "You have met every word here." : "You have met every word of this \(episode?.kind ?? "conversation"). It is ready to listen to."
        case .all: "No words here."
        }
    }

    @ViewBuilder private var footer: some View {
        if !pass.marks.isEmpty {
            VStack(spacing: 4) {
                Text("Practice on this page: \(pass.knewCount) known, \(pass.missed.count) missed")
                    .font(.rounded(15, .semibold))
                    .foregroundStyle(Theme.ink2)
                Text("Practice plants new words. Plants grow in Today's session.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.top, 22)
        }
    }

    // MARK: Sound

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
    }

    private func listen(_ ids: [String]) {
        let words = content.words(ids)
        guard !words.isEmpty else { return }
        let place = episode?.title ?? list?.title
        let title = filter == .all ? (place ?? "All words") : "\(filter.title) · \(place ?? "all lists")"
        player.load(.init(title: title, kana: filter.kana, color: episode?.color ?? "lavender", wordIDs: ids), words: words)
        // Opened from the Listen tab, this page lies on top of the player: go back to it.
        router.listenPath = []
        router.tab = .listen
    }
}
