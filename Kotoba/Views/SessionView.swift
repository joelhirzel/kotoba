import SwiftUI

/// Today's session, one page of about ten words after the other.
///
/// Reviews: every word is asked once, in the order of the lists. "Again" covers only the missed ones,
/// in their places, until all are known or he moves on. New words are shown open first, then asked both
/// ways as a whole chunk, in a new order after each miss. The first answer of the day counts for the
/// plant, everything after it is practice (`ProgressStore.mark`). The last page has all words of the day
/// together, in a new order. Nothing is locked: the line at the top has a piece for each page, and a tap
/// opens it.
struct SessionView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Session.self) private var session
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue
    @AppStorage(Session.dayKey) private var dayWords = Session.usualDay
    @AppStorage("list.sound") private var sound = true

    @State private var pass = Pass(session: true)
    /// The round that is open.
    @State private var active: SessionRound?
    /// Its words in the order of this go.
    @State private var order: [String] = []
    /// New words are shown open before they are asked.
    @State private var reading = false
    /// The missed words of a review are covered again: the known ones stand back.
    @State private var retrying = false
    /// This go was noted as clean, so a changed answer can take the note back.
    @State private var noted = false
    @State private var detail: Word?
    @State private var begun = false
    /// Counts the goes, for the tap in the hand.
    @State private var goes = 0
    /// The row that shows the swipe, for someone who has never swiped.
    @State private var lesson: String?

    private var goal: Goal? { Goal(on: goalOn, noon: goalDay, scope: goalScope) }

    var body: some View {
        VStack(spacing: 0) {
            pieces
            if let round = active {
                page(round)
            } else {
                done
            }
        }
        .background(PageBackground())
        .navigationTitle(active.map(title) ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // The session has the whole screen: ten rows and their button fit without scrolling.
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    sound.toggle()
                } label: {
                    Image(systemName: sound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .tint(Theme.ink)
                .accessibilityLabel("Say words aloud")
                .accessibilityValue(sound ? "on" : "off")
            }
        }
        .sheet(item: $detail) { word in
            WordDetail(word: word, palette: content.homeList[word.id]?.palette ?? .lavender)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: goes)
        .sensoryFeedback(.success, trigger: noted) { _, now in now }
        .onAppear {
            prepare()
            guard !begun else { return }
            begun = true
            // The bar with its buttons is out of sight here.
            if player.isPlaying { player.pause() }
            activate(session.next)
        }
        // Past midnight with the page open: a new day has new words.
        .onChange(of: progress.clock) { prepare() }
        .onChange(of: session.day) { activate(session.next) }
        .onChange(of: pass.marks) { note() }
    }

    private func prepare() {
        session.prepare(content: content, progress: progress, goal: goal, words: dayWords)
    }

    // MARK: Rounds

    /// Opens a round with every word covered, in list order. New words come in a new order once they
    /// were answered this way today, and so does the last page.
    private func activate(_ round: SessionRound?) {
        noted = false
        retrying = false
        pass.restart()
        active = round
        goes += 1
        guard let round else {
            order = []
            reading = false
            return
        }
        let ids = session.asked(in: round.chunk)
        let fresh = round.chunk.kind == .fresh
        pass.session = round.chunk.kind != .all
        reading = fresh && round.isFirst && session.end(of: round) == nil && !ids.contains { progress.isStarted($0) }
        if reading {
            order = round.chunk.ids
            pass.revealAll(order)
        } else if round.chunk.kind == .all {
            // Kanji rows have other columns, so they stay together below the words.
            let kanji = ids.filter { content.wordsByID[$0]?.isKanji == true }
            let words = ids.filter { !kanji.contains($0) }
            order = Session.mixed(words, after: words) + Session.mixed(kanji, after: kanji)
        } else {
            order = fresh && (!round.isFirst || ids.contains { progress.wasAnsweredToday($0, round.way) }) ? Session.mixed(ids, after: order) : ids
            teachSwipe()
        }
    }

    /// After reading the new words: cover them. The ones he knows already are done.
    private func start() {
        guard let round = active else { return }
        reading = false
        pass.restart()
        order = session.asked(in: round.chunk)
        goes += 1
        if order.isEmpty {
            for way in round.chunk.ways { session.finish(SessionRound(chunk: round.chunk, way: way), .clean) }
            activate(session.next)
        } else {
            teachSwipe()
        }
    }

    /// Another go. New words: all of them, in a new order. Otherwise only the missed words, in their places.
    private func again() {
        guard let round = active else { return }
        noted = false
        goes += 1
        withAnimation(.snappy(duration: 0.3)) {
            if round.chunk.kind != .fresh {
                retrying = true
                pass.cover(order.filter { pass.marks[$0] == false })
            } else {
                order = Session.mixed(order, after: order)
                pass.restart()
            }
        }
    }

    /// Every word known ends the round. A changed answer takes that back.
    private func note() {
        guard let round = active, !reading else { return }
        let clean = !order.isEmpty && order.allSatisfy { pass.marks[$0] == true }
        if clean {
            session.finish(round, .clean)
            noted = true
        } else if noted {
            session.finish(round, nil)
            noted = false
        }
    }

    private func next() {
        guard let round = active else { return }
        if session.end(of: round) != .clean { session.finish(round, .left) }
        withAnimation(.snappy(duration: 0.3)) { activate(session.next) }
    }

    private func more() {
        guard session.addMore(content: content, progress: progress, goal: goal) > 0 else { return }
        withAnimation(.snappy(duration: 0.3)) { activate(session.next) }
    }

    private func teachSwipe() {
        lesson = UserDefaults.standard.bool(forKey: WordRow.swipeShownKey) || progress.startedCount > 30 ? nil : order.first
    }

    private func revealed(_ word: Word) {
        if sound { speaker.say(word.speechText) }
    }

    private func isKanji(_ chunk: SessionChunk) -> Bool {
        chunk.ids.first.flatMap { content.wordsByID[$0] }?.isKanji == true
    }

    private func title(_ round: SessionRound) -> String {
        if reading { return "New" }
        return round.chunk.kind == .all ? "All together" : round.way.label(kanji: isKanji(round.chunk))
    }

    // MARK: The line at the top

    /// One piece for each page of today. The open one fills up with the answers.
    private var pieces: some View {
        HStack(spacing: 5) {
            ForEach(session.rounds) { round in
                Button {
                    activate(round)
                } label: {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line)
                            Capsule().fill(Theme.ube.opacity(session.end(of: round) == .left ? 0.4 : 1))
                                .frame(width: geo.size.width * filled(round))
                        }
                    }
                    .frame(height: 6)
                    .frame(height: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken(round))
                .accessibilityValue(session.end(of: round) == nil ? "to do" : (session.end(of: round) == .clean ? "done" : "left with misses"))
                .accessibilityAddTraits(round == active ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .animation(.snappy(duration: 0.25), value: pass.marks)
    }

    private func spoken(_ round: SessionRound) -> String {
        switch round.chunk.kind {
        case .fresh: "New words, \(round.way.spoken)"
        case .review: "Review, \(round.way.spoken)"
        case .all: "All together"
        }
    }

    private func filled(_ round: SessionRound) -> CGFloat {
        if session.end(of: round) != nil { return 1 }
        guard round == active, !reading, !order.isEmpty else { return 0 }
        return CGFloat(order.filter { pass.marks[$0] != nil }.count) / CGFloat(order.count)
    }

    // MARK: A page

    private func page(_ round: SessionRound) -> some View {
        let words = content.words(order)
        return ScrollViewReader { page in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                        row(word, round).id(word.id)
                        if i < words.count - 1 { RowDivider() }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            // The last page is longer than the screen: go to the first word that is asked again.
            .onChange(of: goes) {
                guard retrying, let first = order.first(where: { !pass.isOpen($0) }) else { return }
                withAnimation(.snappy(duration: 0.3)) { page.scrollTo(first, anchor: .center) }
            }
        }
        .id(round.id)
        .safeAreaInset(edge: .bottom) { buttons }
    }

    private func row(_ word: Word, _ round: SessionRound) -> some View {
        WordRow(word: word, palette: .cover, way: session.way(of: word.id, in: round), pass: pass,
                quiet: retrying && !noted && pass.marks[word.id] == true,
                showsSwipe: !reading && lesson == word.id,
                ticked: reading && session.known.contains(word.id),
                // While reading, a swipe to the right says "I know this one already".
                onSwipe: reading ? { word, knew in
                    if knew != session.known.contains(word.id) { session.toggleKnown(word.id, progress: progress) }
                } : nil,
                onReveal: revealed) { detail = $0 }
    }

    private var buttons: some View {
        let open = order.filter { pass.marks[$0] == nil }.count
        let missed = order.filter { pass.marks[$0] == false }.count
        return HStack(spacing: 10) {
            if reading {
                Button("Start", action: start).buttonStyle(WideButtonStyle())
            } else if open == 0, missed > 0 {
                Button("Next", action: next).buttonStyle(WideButtonStyle(quiet: true))
                Button("Again", systemImage: "arrow.counterclockwise", action: again).buttonStyle(WideButtonStyle())
            } else if open == 0 || retrying {
                Button("Next", action: next).buttonStyle(WideButtonStyle(quiet: open > 0))
            }
        }
        // The place is kept until every word has its answer. There is no button before that: one that was
        // there all along, see-through and disabled, didn't take taps once it showed.
        .frame(maxWidth: .infinity, minHeight: 52)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .animation(.snappy(duration: 0.2), value: open == 0)
    }

    // MARK: Done

    private var done: some View {
        VStack(spacing: 18) {
            Spacer()
            Onigiri(size: 128)
            Text("よくできました")
                .font(.kana(28))
                .foregroundStyle(Theme.ink)
            Spacer()
            if session.hasMore(content: content, progress: progress) {
                Button("Keep going", action: more).buttonStyle(WideButtonStyle(quiet: true))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

/// The one big button of a page. The quiet one is for what he can also leave.
struct WideButtonStyle: ButtonStyle {
    var quiet = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(17, .bold))
            .foregroundStyle(quiet ? Theme.ubeDeep : Theme.onFill)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Capsule().fill(quiet ? Theme.ubeTint : Theme.ube))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
