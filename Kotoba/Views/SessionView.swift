import SwiftUI

/// Today's session: the words to know by tonight, chunk by chunk, on one page from top to bottom.
///
/// One chunk is open at a time. It is asked one way until a whole pass has no miss, then the other
/// way: the first pass in list order, every later one in a new order, so a missed word comes back
/// among the others. New words are shown open first. The first answer of the day for a due side moves
/// its plant, everything after that is practice (`ProgressStore.mark`). Nothing is locked: any chunk
/// opens with a tap, and a round with misses can be left.
struct SessionView: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Session.self) private var session
    @Environment(PodcastPlayer.self) private var player
    @Environment(Speaker.self) private var speaker
    @AppStorage(Goal.onKey) private var goalOn = false
    @AppStorage(Goal.dayKey) private var goalDay = 0.0
    @AppStorage(Goal.scopeKey) private var goalScope = Goal.Scope.n5.rawValue
    @AppStorage("list.sound") private var sound = true

    @State private var pass = Pass(review: true, session: true)
    /// The round that is open.
    @State private var active: SessionRound?
    /// Its words in the order of this pass.
    @State private var order: [String] = []
    @State private var passNumber = 1
    /// New words are shown open before their first pass.
    @State private var reading = false
    /// This pass was noted as clean, so a changed answer can take the note back.
    @State private var noted = false
    @State private var detail: Word?
    @State private var begun = false
    /// Bumped to bring the open chunk to the top.
    @State private var jump = 0

    private var goal: Goal? { Goal(on: goalOn, noon: goalDay, scope: goalScope) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    ForEach(session.chunks) { chunk in
                        Group {
                            if let round = active, round.chunk.id == chunk.id {
                                openCard(round)
                            } else {
                                closedCard(chunk)
                            }
                        }
                        .id(chunk.id)
                    }
                    ending
                        .id("ending")
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 40)
            }
            .onChange(of: jump) {
                let target = active?.chunk.id ?? "ending"
                Task {
                    // Once the cards have opened and closed.
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
        .background(Theme.cream)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .navigationTitle("Today's session")
        .navigationBarTitleDisplayMode(.inline)
        // The session has the whole screen: ten rows and their button fit without scrolling.
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Toggle("Say words aloud", systemImage: sound ? "speaker.wave.2.fill" : "speaker.slash.fill", isOn: $sound)
            }
        }
        .sheet(item: $detail) { word in
            WordDetail(word: word, palette: palette(word))
        }
        .sensoryFeedback(.impact(weight: .light), trigger: passNumber)
        .onAppear {
            session.prepare(content: content, progress: progress, goal: goal)
            guard !begun else { return }
            begun = true
            activate(session.next)
        }
        // Past midnight with the page open: a new day has new chunks.
        .onChange(of: progress.clock) {
            session.prepare(content: content, progress: progress, goal: goal)
        }
        .onChange(of: session.day) { activate(session.next) }
        .onChange(of: pass.marks) { note() }
    }

    // MARK: Rounds

    /// Opens a round with every word covered. The first pass is in list order, unless words of it
    /// were already answered this way today.
    private func activate(_ round: SessionRound?) {
        noted = false
        pass.restart()
        active = round
        passNumber = 1
        if let round {
            let ids = round.chunk.ids
            let answered = ids.contains { progress.wasAnsweredToday($0, round.way) }
            order = round.isFirst && !answered ? ids : mixed(ids)
            reading = round.chunk.kind == .fresh && round.isFirst && !ids.contains { progress.isStarted($0) }
            if reading { pass.revealAll(ids) }
        } else {
            order = []
            reading = false
        }
        jump += 1
    }

    /// The same words in an order that differs from the one on screen.
    private func mixed(_ ids: [String]) -> [String] {
        guard ids.count > 1 else { return ids }
        var next = ids.shuffled()
        while next == ids || next == order { next = ids.shuffled() }
        return next
    }

    /// After reading the new words: cover them for the first pass.
    private func start() {
        reading = false
        pass.restart()
        jump += 1
    }

    /// Another pass through the open chunk, in a new order.
    private func again() {
        noted = false
        withAnimation(.snappy(duration: 0.3)) { order = mixed(order) }
        pass.restart()
        passNumber += 1
        jump += 1
    }

    /// A whole pass without a miss ends the round. A changed answer takes that back.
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

    private func revealed(_ word: Word) {
        guard sound else { return }
        if player.isPlaying { player.pause() }
        speaker.say(word.speechText)
    }

    private func palette(_ word: Word) -> Palette { content.homeList[word.id]?.palette ?? .lavender }

    // MARK: Summary

    private var summary: some View {
        let review = session.words(.review)
        let fresh = session.words(.fresh)
        let total = session.rounds.count
        let done = session.doneRounds
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(review + fresh)")
                    .font(.rounded(28, .heavy))
                    .foregroundStyle(Theme.ink)
                Text(review + fresh == 1 ? "word today" : "words today").font(.rounded(17, .bold)).foregroundStyle(Theme.ink2)
                Spacer()
                if total > 0 {
                    Text("\(done) / \(total) rounds")
                        .font(.rounded(14, .bold))
                        .monospacedDigit()
                        .foregroundStyle(done == total ? Theme.knew : Theme.ink2)
                }
            }
            if total > 0 {
                ProgressPills(done: done, total: total, on: Theme.ube, off: Theme.line)
                Text("\(Self.split(review: review, fresh: fresh)). Each chunk goes both ways until a whole pass has no miss. Only your first answer of the day moves a plant.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
    }

    /// "24 to review · 10 new", leaving out a part that is empty.
    static func split(review: Int, fresh: Int) -> String {
        var parts: [String] = []
        if review > 0 { parts.append("\(review) to review") }
        if fresh > 0 { parts.append("\(fresh) new") }
        return parts.joined(separator: " · ")
    }

    // MARK: Chunks

    /// "Review 2 of 3".
    private func name(_ chunk: SessionChunk) -> String {
        let same = session.chunks(chunk.kind)
        let place = (same.firstIndex(of: chunk) ?? 0) + 1
        let kind = chunk.kind == .review ? "Review" : "New words"
        return same.count == 1 ? kind : "\(kind) \(place) of \(same.count)"
    }

    /// The lists its words come from: "Food, Time" or "Food, Time and 2 more".
    private func lists(_ chunk: SessionChunk) -> [WordList] {
        var out: [WordList] = []
        for id in chunk.ids {
            if let list = content.homeList[id], !out.contains(list) { out.append(list) }
        }
        return out
    }

    /// Short enough for one line beside the direction: the first list, and how many more.
    private func listNames(_ lists: [WordList]) -> String {
        guard let first = lists.first else { return "" }
        return lists.count > 1 ? "\(first.title) +\(lists.count - 1)" : first.title
    }

    private func isKanji(_ chunk: SessionChunk) -> Bool {
        chunk.ids.first.flatMap { content.wordsByID[$0] }?.isKanji == true
    }

    /// A chunk that isn't open: what it is, its words, and how far both ways are.
    private func closedCard(_ chunk: SessionChunk) -> some View {
        let lists = lists(chunk)
        let kanji = isKanji(chunk)
        return Button {
            activate(session.round(in: chunk))
        } label: {
            HStack(spacing: 12) {
                if let list = lists.first { ListIcon(list: list, size: 38) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(name(chunk).uppercased())
                            .font(.rounded(12, .heavy))
                            .tracking(1)
                            .foregroundStyle(Theme.ubeDeep)
                        Text("\(chunk.ids.count)")
                            .font(.rounded(12, .bold))
                            .foregroundStyle(Theme.ink3)
                    }
                    Text(content.words(chunk.ids).map { kanji ? ($0.kanji ?? $0.kana) : $0.kana }.joined(separator: kanji ? " " : "、"))
                        .font(.kana(14))
                        .foregroundStyle(Theme.ink2)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    ForEach(chunk.ways, id: \.self) { way in
                        wayMark(SessionRound(chunk: chunk, way: way), kanji: kanji)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name(chunk)), \(chunk.ids.count) words, \(listNames(lists))")
        .accessibilityHint("Opens this chunk")
    }

    /// One way of a chunk and how it ended today: clean, left with misses, or still to do.
    private func wayMark(_ round: SessionRound, kanji: Bool) -> some View {
        let end = session.end(of: round)
        let color: Color = end == .clean ? Theme.knew : (end == .left ? Theme.missed : Theme.ink3)
        return HStack(spacing: 4) {
            Text(round.way.label(kanji: kanji))
                .font(.rounded(11, .heavy))
            Image(systemName: end == .clean ? "checkmark.circle.fill" : (end == .left ? "arrow.uturn.right.circle" : "circle"))
                .font(.system(size: 12, weight: .bold))
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(round.way.spoken): \(end == .clean ? "clean" : (end == .left ? "left with misses" : "to do"))")
    }

    /// The chunk that is being gone through: its rows, and under them what comes next.
    /// Header and footer are one line each, so ten rows and the button fit on the screen without scrolling.
    private func openCard(_ round: SessionRound) -> some View {
        let chunk = round.chunk
        let words = content.words(order)
        let kanji = isKanji(chunk)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Text(reading ? "New words" : round.way.label(kanji: kanji))
                    .font(.rounded(22, .heavy))
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    // The lists are named when there is room for them on the line.
                    ViewThatFits(in: .horizontal) {
                        Text("\(name(chunk)) · \(listNames(lists(chunk)))".uppercased())
                        Text(name(chunk).uppercased())
                    }
                    .font(.rounded(11, .heavy))
                    .tracking(0.8)
                    .foregroundStyle(Theme.ubeDeep)
                    Text(reading ? "Read them first" : (passNumber == 1 ? (round.isFirst ? "First pass" : "The other way") : "Pass \(passNumber) · new order"))
                        .font(.rounded(12, .bold))
                        .foregroundStyle(Theme.ink2)
                }
                .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                WordRow(word: word, palette: palette(word), way: round.way, pass: pass, onReveal: revealed) { detail = $0 }
                if i < words.count - 1 { DashedDivider() }
            }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
            footer(round, kanji: kanji)
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.ube.opacity(0.35), lineWidth: 1.5))
    }

    /// Under the rows, on one line: how this pass is going dot by dot, and the button for what comes next.
    private func footer(_ round: SessionRound, kanji: Bool) -> some View {
        let marked = order.filter { pass.marks[$0] != nil }.count
        let missed = order.filter { pass.marks[$0] == false }.count
        return HStack(spacing: 8) {
            if reading {
                Text(kanji ? "Tap a kanji to hear it." : "Tap a word to hear it.")
                    .font(.rounded(13, .medium))
                    .foregroundStyle(Theme.ink3)
                Spacer(minLength: 8)
                Button("Cover and start", action: start)
                    .buttonStyle(SessionButtonStyle())
            } else {
                HStack(spacing: 4) {
                    ForEach(order, id: \.self) { id in
                        Circle()
                            .fill(pass.marks[id] == true ? Theme.knew : (pass.marks[id] == false ? Theme.missed : Theme.line))
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(marked - missed) known, \(missed) missed, of \(order.count)")
                Spacer(minLength: 8)
                if marked < order.count {
                    Text("\(order.count - marked) to go")
                        .font(.rounded(13, .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink3)
                } else if missed > 0 {
                    Button("Move on") {
                        session.finish(round, .left)
                        activate(session.next)
                    }
                    .buttonStyle(SessionButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
                    .accessibilityHint("Leaves this round with \(missed) missed")
                    Button("Again", systemImage: "shuffle", action: again)
                        .buttonStyle(SessionButtonStyle())
                        .accessibilityHint("The same words once more, in a new order")
                } else {
                    Text("🎉").font(.system(size: 17)).accessibilityHidden(true)
                    Button(nextTitle(after: round, kanji: kanji)) { activate(session.next) }
                        .buttonStyle(SessionButtonStyle())
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
        .sensoryFeedback(.success, trigger: session.end(of: round) == .clean) { _, now in now }
    }

    private func nextTitle(after round: SessionRound, kanji: Bool) -> String {
        guard let next = session.next else { return "Finish" }
        return next.chunk.id == round.chunk.id ? "Now \(next.way.label(kanji: kanji))" : "Next chunk"
    }

    // MARK: End

    private var tomorrow: String {
        let count = progress.dueTomorrowCount
        return count == 1 ? "1 word comes back tomorrow." : "\(count) words come back tomorrow."
    }

    /// What the goal says once the session is done.
    private var track: String? {
        guard let goal else { return nil }
        let plan = goal.plan(for: goal.scope == .n5 ? content.n5Path : content.wordIDs, in: progress)
        guard plan.daysToGoal >= 0 else { return nil }
        return plan.newToday >= plan.perDay ? "You are on track for \(Goal.label(plan.day))." : nil
    }

    private var moreButton: some View {
        Button("Ten more new words") {
            if session.addFresh(content: content, progress: progress) > 0 { activate(session.next) }
        }
        .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
    }

    private var hasFresh: Bool { content.learningOrder.contains { !progress.isStarted($0) } }

    @ViewBuilder private var aheadLink: some View {
        let early = progress.early.count
        if early > 0 {
            NavigationLink(value: Route.reviewAhead) {
                Text("Review ahead")
            }
            .buttonStyle(PillButtonStyle(fill: Theme.ubeTint, text: Theme.ubeDeep))
            .accessibilityHint("\(early) words of the coming days can be reviewed now")
        }
    }

    @ViewBuilder private var ending: some View {
        if session.chunks.isEmpty {
            VStack(spacing: 12) {
                ContentUnavailableView("Nothing for today", systemImage: "leaf", description: Text("No word is due, and today's pace asks for no new ones."))
                if hasFresh { moreButton }
                aheadLink
            }
            .frame(maxWidth: .infinity)
        } else if session.isDone {
            let left = session.rounds.filter { session.end(of: $0) == .left }.count
            VStack(spacing: 12) {
                Onigiri(size: 70)
                Text("Done for today. よくできました!")
                    .font(.rounded(19, .heavy))
                    .foregroundStyle(Theme.ink)
                Text([track, left > 0 ? "\(left) \(left == 1 ? "round was" : "rounds were") left with misses: tap a chunk to go again." : nil, tomorrow]
                    .compactMap { $0 }.joined(separator: " "))
                    .font(.rounded(14, .medium))
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if hasFresh { moreButton }
                    aheadLink
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.top, 14)
        }
    }
}

/// The button under a chunk: a little lower than the pills on cards, so it sits on one line with the dots.
private struct SessionButtonStyle: ButtonStyle {
    var fill: Color = Theme.ube
    var text: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(15, .bold))
            .foregroundStyle(text)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Capsule().fill(fill))
            // The whole height of the line takes the tap.
            .frame(height: 58)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
