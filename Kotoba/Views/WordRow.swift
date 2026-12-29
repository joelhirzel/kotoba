import SwiftUI

/// Which side of each word is hidden while going through a list.
enum Facing: String, CaseIterable, Identifiable {
    /// Japanese shown, English hidden.
    case japanese
    /// English shown, Japanese hidden.
    case english
    /// Each word is asked the way that needs it: the side that is due, otherwise the side that has grown less.
    case mixed
    /// Nothing hidden: for reading a list.
    case open

    var id: String { rawValue }

    /// What the direction menu offers. `open` only remains for settings saved by older versions.
    static let choices: [Facing] = [.japanese, .english, .mixed]

    func label(kanji: Bool = false) -> String {
        switch self {
        case .japanese: Way.understand.label(kanji: kanji)
        case .english: Way.say.label(kanji: kanji)
        case .mixed: "Mix"
        case .open: "Both"
        }
    }

    func spoken(kanji: Bool = false) -> String {
        switch self {
        case .japanese: kanji ? "Kanji to reading and meaning" : "Japanese to English"
        case .english: kanji ? "Reading and meaning to kanji" : "English to Japanese"
        case .mixed: "Mixed directions"
        case .open: "Show both sides"
        }
    }

    /// The way a word is asked, nil when nothing is hidden.
    func way(_ id: String, in progress: ProgressStore) -> Way? {
        switch self {
        case .japanese: .understand
        case .english: .say
        case .mixed: progress.mixedWay(id)
        case .open: nil
        }
    }

    /// The one way this setting asks every word, nil when it differs from word to word.
    var fixedWay: Way? {
        switch self {
        case .japanese: .understand
        case .english: .say
        case .mixed, .open: nil
        }
    }
}

enum Side {
    case japanese, english
}

extension Way {
    /// The side that is covered while a word is asked this way.
    var hides: Side { self == .understand ? .english : .japanese }

    /// The short name of a direction. For a kanji the left side is the character (字), not kana.
    func label(kanji: Bool) -> String {
        guard kanji else { return label }
        return self == .understand ? "字 → A" : "A → 字"
    }
}

/// One pass through a list: what has been peeked at and marked. Nothing in here is saved.
@Observable
final class Pass {
    /// True in Today's session, where the first answer for a word counts for its plant. Everywhere else,
    /// and on the session's last page, swipes are practice.
    var session: Bool

    init(session: Bool = false) {
        self.session = session
    }

    private(set) var revealed: Set<String> = []
    private(set) var marks: [String: Bool] = [:]
    private var undos: [String: ProgressStore.Undo] = [:]

    func isOpen(_ id: String) -> Bool { revealed.contains(id) || marks[id] != nil }

    /// Starts from answers given earlier today, so it's clear where you stopped.
    func begin(marks earlier: [String: Bool]) {
        marks = earlier
        revealed = []
        undos = [:]
    }

    func reveal(_ id: String) { revealed.insert(id) }

    /// Uncovers these words without marking them: for reading through before a round.
    func revealAll(_ ids: [String]) { revealed.formUnion(ids) }

    /// Covers everything again for another pass.
    func restart() {
        revealed = []
        marks = [:]
        undos = [:]
    }

    /// Covers these words again, keeping the rest of the pass.
    func cover(_ ids: [String]) {
        for id in ids {
            revealed.remove(id)
            marks[id] = nil
            undos[id] = nil
        }
    }

    /// Knew it or missed it. The other answer changes it, the same answer again takes it back.
    /// A changed answer stays with the way the word was first asked.
    func toggle(_ id: String, knew: Bool, way: Way, progress: ProgressStore) {
        let before = marks[id]
        var way = way
        if let undo = undos[id] {
            way = undo.way
            progress.undo(undo)
            undos[id] = nil
            marks[id] = nil
            if before == knew { return }
        }
        undos[id] = progress.mark(id, knew: knew, way: way, session: session)
        marks[id] = knew
        revealed.insert(id)
    }

    var knewCount: Int { marks.values.filter { $0 }.count }
    var missed: [String] { marks.filter { !$0.value }.map(\.key) }
}

/// One word: Japanese on the left, English on the right.
/// A kanji: the character on the left, its readings and meaning on the right.
/// Tap to peek, swipe right for "knew it", swipe left for "missed it".
/// On an open row, a tap on the Japanese says the word and a tap on the English opens its sheet.
/// Every row has the same height, whatever is hidden or shown, so words keep their place.
struct WordRow: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Speaker.self) private var speaker

    let word: Word
    let palette: Palette
    /// The way this word is asked: it decides which side is covered and which side of the plant the answer belongs to.
    /// Nil shows both sides.
    let way: Way?
    let pass: Pass
    /// A few characters under the plant, on the All words page: how often the word was missed, or days.
    var note: String?
    /// The note is a warning (misses) rather than a plain number.
    var noteWarns = false
    /// Stands back, so the rows that are still asked stand out.
    var quiet = false
    /// Shows the swipe once by itself: right for known, left for missed.
    var showsSwipe = false
    /// A tick that isn't an answer: a new word he knows already.
    var ticked = false
    /// Takes the swipe instead of an answer.
    var onSwipe: ((Word, Bool) -> Void)?
    /// Called when the hidden side is uncovered, by a tap or by marking.
    var onReveal: (Word) -> Void = { _ in }
    /// Called when the English side of an uncovered word is tapped.
    var onDetail: (Word) -> Void = { _ in }

    static let height: CGFloat = 58
    /// The narrow left cell of a kanji row, so readings and meaning get the room.
    private static let kanjiWidth: CGFloat = 50
    /// The swipe has been shown once (`showsSwipe`).
    static let swipeShownKey = "swipe.shown"
    /// How far a swipe has to travel to count.
    private static let trigger: CGFloat = 56

    @State private var drag: CGFloat = 0
    /// The row's width, to tell a tap on the Japanese from a tap on the English.
    @State private var width: CGFloat = 0

    var body: some View {
        let hidden: Side? = pass.isOpen(word.id) ? nil : way?.hides
        // While the word is being said its Japanese takes the list's colour: the tap was heard.
        let ink = speaker.speakingText == word.speechText ? palette.deep : Theme.ink
        HStack(spacing: 10) {
            indicator
            if word.isKanji {
                cell(covered: hidden == .japanese, width: Self.kanjiWidth) {
                    Text(word.kanji ?? "")
                        .font(.kana(30))
                        .foregroundStyle(ink)
                }
                cell(covered: hidden == .english) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(word.kana)
                            .font(.kana(15))
                            .foregroundStyle(Theme.ink)
                        Text(word.en)
                            .font(.rounded(13, .medium))
                            .foregroundStyle(Theme.ink2)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            } else {
                cell(covered: hidden == .japanese) {
                    japanese(level: progress.topLevel(word.id), ink: ink)
                }
                cell(covered: hidden == .english) {
                    Text(word.en)
                        .font(.rounded(15, .medium))
                        .foregroundStyle(Theme.ink2)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                }
            }
            WordPlant(understand: progress.level(word.id, .understand), say: progress.level(word.id, .say), size: 24,
                      color: content.homeList[word.id]?.color ?? "sakura")
                // Below the plant, without taking any width or height from the row.
                .overlay(alignment: .bottom) {
                    if let note {
                        Text(note)
                            .font(.rounded(10, .heavy))
                            .monospacedDigit()
                            .foregroundStyle(noteWarns ? Theme.missed : Theme.ink3)
                            .fixedSize()
                            .offset(y: 13)
                    }
                }
        }
        .opacity(quiet ? 0.5 : 1)
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(height: Self.height)
        .background(Theme.card)
        .offset(x: drag)
        .background { swipeBackground }
        .clipped()
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onTapGesture { point in
            if hidden != nil {
                pass.reveal(word.id)
                onReveal(word)
            } else if point.x < englishStart {
                hear()
            } else {
                onDetail(word)
            }
        }
        .gesture(RowSwipe(
            onChange: { x in
                // Follows the finger, then resists.
                let limit: CGFloat = 110
                drag = abs(x) <= limit ? x : (x > 0 ? 1 : -1) * (limit + (abs(x) - limit) * 0.2)
            },
            onEnd: { x, velocity in
                let flick = abs(x) > 24 && abs(velocity) > 700 && (x > 0) == (velocity > 0)
                if abs(x) >= Self.trigger || flick { mark(x > 0) }
                withAnimation(.snappy(duration: 0.22)) { drag = 0 }
            }
        ))
        .task(id: showsSwipe) {
            guard showsSwipe else { return }
            UserDefaults.standard.set(true, forKey: Self.swipeShownKey)
            try? await Task.sleep(for: .milliseconds(700))
            for x in [Self.trigger + 24, -Self.trigger - 24] {
                withAnimation(.snappy(duration: 0.45)) { drag = x }
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(.snappy(duration: 0.35)) { drag = 0 }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
        .sensoryFeedback(.selection, trigger: abs(drag) >= Self.trigger)
        .sensoryFeedback(.impact(weight: .light), trigger: pass.marks[word.id])
        .accessibilityElement(children: .combine)
        // Never spoken: for the UI tests, which have to find a word while it is covered.
        .accessibilityIdentifier("word:\(word.id)")
        .accessibilityAction(named: "Knew it") { mark(true) }
        .accessibilityAction(named: "Missed it") { mark(false) }
        .accessibilityAction(named: "Say it") { hear() }
        .accessibilityAction(named: "Example and details") { onDetail(word) }
    }

    /// Where the English side begins: the middle of the gap between the two cells.
    /// Left of it a tap says the word, from there on it opens the sheet.
    private var englishStart: CGFloat {
        // Before the cells: the row's padding, the indicator and one gap.
        let japaneseStart: CGFloat = 10 + 14 + 10
        if word.isKanji { return japaneseStart + Self.kanjiWidth + 5 }
        guard width > 0 else { return 180 }
        // After the cells: a gap, the plant and the row's padding. The two cells share the rest.
        let cells = width - japaneseStart - 10 - (10 + 24 + 14)
        return japaneseStart + cells / 2 + 5
    }

    /// Says the word. The podcast makes room by itself (`Speaker.willSpeak`).
    private func hear() {
        speaker.say(word.speechText)
    }

    /// Swiping right says "knew it", left "missed it". The other way changes the answer, the same way again takes it back.
    private func mark(_ knew: Bool) {
        if let onSwipe { return onSwipe(word, knew) }
        let wasHidden = !pass.isOpen(word.id)
        pass.toggle(word.id, knew: knew, way: way ?? .understand, progress: progress)
        if wasHidden { onReveal(word) }
    }

    /// What shows behind the row while it is being swiped.
    @ViewBuilder private var swipeBackground: some View {
        if drag != 0 {
            let knew = drag > 0
            let armed = abs(drag) >= Self.trigger
            let color = knew ? Theme.knew : Theme.missed
            ZStack(alignment: knew ? .leading : .trailing) {
                armed ? color : color.opacity(0.16)
                Image(systemName: knew ? "checkmark" : "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(armed ? Theme.onFill : color)
                    .padding(.horizontal, 18)
            }
        }
    }

    /// The answer of this go.
    private var indicator: some View {
        // A ZStack keeps its width when empty, so the words never shift sideways.
        ZStack {
            if let knew = pass.marks[word.id] {
                Image(systemName: knew ? "checkmark" : "xmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(knew ? Theme.knew : Theme.missed)
                    .accessibilityLabel(knew ? "Knew it" : "Missed it")
            } else if ticked {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Theme.knew)
                    .accessibilityLabel("Known already")
            }
        }
        .frame(width: 14)
    }

    // MARK: Cells

    /// One side of the row. Both sides share the width, unless one is given a fixed width.
    /// Every cover is as long as the next, so its length gives nothing away.
    private func cell(covered: Bool, width: CGFloat? = nil, @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: .leading) {
            if covered {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.tint)
                    .frame(maxWidth: width == nil ? 116 : 44)
                    .frame(height: 24)
                    .accessibilityLabel("Hidden. Tap to peek.")
            } else {
                content()
            }
        }
        .frame(minWidth: width, maxWidth: width ?? .infinity, alignment: .leading)
    }

    /// Kana first; kanji join in once the word has grown far enough.
    @ViewBuilder private func japanese(level: Int?, ink: Color) -> some View {
        let lvl = level ?? -1
        if word.hasKanji, let kanji = word.kanji, lvl >= 5 {
            VStack(alignment: .leading, spacing: 1) {
                Text(word.kana).font(.kana(11)).foregroundStyle(Theme.ink2)
                Text(kanji).font(.kana(19)).foregroundStyle(ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else if word.hasKanji, let kanji = word.kanji, lvl >= ProgressStore.kanjiLevel {
            VStack(alignment: .leading, spacing: 1) {
                Text(word.kana).font(.kana(19)).foregroundStyle(ink)
                Text(kanji).font(.kana(12)).foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            Text(word.kana)
                .font(.kana(19))
                .foregroundStyle(ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }
}

/// A sideways drag on a row. Scrolling up and down and the back swipe from the left edge keep working.
struct RowSwipe: UIGestureRecognizerRepresentable {
    var onChange: (CGFloat) -> Void
    var onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .changed: onChange(x)
        case .ended: onEnd(x, pan.velocity(in: pan.view).x)
        case .cancelled, .failed: onEnd(0, 0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, let view = pan.view else { return false }
            let v = pan.velocity(in: view)
            // Only clearly sideways drags, and not from the left edge: that one goes back.
            guard abs(v.x) > abs(v.y) * 1.5 else { return false }
            let start = pan.location(in: nil).x - pan.translation(in: view).x
            return start > 30
        }

        /// Scrolling and the swipe that goes back a page wait until this one has decided.
        /// It gives up at once on an up-and-down drag, so scrolling feels the same, and a sideways flick
        /// on a word is never taken for a scroll or for going back.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// The word on its own, with its example sentence. Opens from the bottom, so the list doesn't move.
struct WordDetail: View {
    @Environment(Content.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(Speaker.self) private var speaker
    @Environment(PodcastPlayer.self) private var player

    let word: Word
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                if word.isKanji {
                    HStack(alignment: .center, spacing: 16) {
                        Text(word.kanji ?? "")
                            .font(.kana(60))
                            .foregroundStyle(Theme.ink)
                        VStack(alignment: .leading, spacing: 5) {
                            // All readings on one line, a little smaller when there are many.
                            Text(word.kana)
                                .font(.kana(20))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(word.en)
                                .font(.rounded(17, .semibold))
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(word.kana)
                            .font(.kana(30))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if word.hasKanji, let kanji = word.kanji {
                            Text(kanji).font(.kana(18)).foregroundStyle(Theme.ink2)
                        }
                        Text(word.en)
                            .font(.rounded(18, .semibold))
                            .foregroundStyle(Theme.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    say(word.speechText)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.onFill)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(palette.fill))
                }
                .accessibilityLabel("Say \(word.kana)")
            }

            if let polite = word.polite {
                formsCard(polite: polite)
            }

            if let ex = word.ex {
                Button {
                    say(ex.kanji)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(ex.kanaInPhrases)
                                .accessibilityLabel(ex.kana)
                                .font(.kana(18))
                                .foregroundStyle(Theme.ink)
                                .lineSpacing(4)
                            Text(ex.en)
                                .font(.rounded(15, .medium))
                                .foregroundStyle(Theme.ink2)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: speaker.speakingText == ex.kanji ? "speaker.wave.2.fill" : "speaker.wave.1")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(palette.deep)
                            .padding(.top, 3)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Example: \(ex.en). Plays the sentence.")
            }

            if let uses = word.uses, !uses.isEmpty {
                usesCard(uses)
            }

            status
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.height(height), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.tint)
    }

    /// Tall enough for everything on the sheet, so nothing needs a pull.
    private var height: CGFloat {
        // Each started way has a line with its counts.
        let counts = CGFloat(Way.allCases.filter { progress.progress(word.id, $0) != nil }.count) * 17
        if let uses = word.uses, !uses.isEmpty { return 204 + CGFloat(uses.count) * Self.useHeight + counts }
        let forms: CGFloat = word.polite == nil ? 0 : Self.formsHeight + 18
        return (word.ex == nil ? 282 : 402) + counts + forms
    }

    private static let formsHeight: CGFloat = 62

    /// A verb both ways: the casual form the lists teach, and the polite one made from it. A tap says it.
    private func formsCard(polite: String) -> some View {
        HStack(spacing: 0) {
            form("Casual", word.kana, says: word.speechText)
            Rectangle().fill(Theme.line).frame(width: 1, height: 34)
            form("Polite", polite, says: word.politeSpeech ?? polite)
        }
        .frame(height: Self.formsHeight)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
    }

    private func form(_ name: String, _ kana: String, says text: String) -> some View {
        Button {
            say(text)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name.uppercased())
                        .font(.rounded(11, .heavy))
                        .tracking(1)
                        .foregroundStyle(palette.deep)
                    Text(kana)
                        .font(.kana(18))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                Image(systemName: speaker.speakingText == text ? "speaker.wave.2.fill" : "speaker.wave.1")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.deep)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) form: \(kana). Plays it.")
    }

    private static let useHeight: CGFloat = 52

    /// Words that use the kanji: written form, reading, meaning. A tap says the word.
    private func usesCard(_ uses: [Use]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(uses.enumerated()), id: \.offset) { i, use in
                Button {
                    say(use.say)
                } label: {
                    HStack(spacing: 12) {
                        Text(use.kanji)
                            .font(.kana(20))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(width: 84, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(use.kana)
                                .font(.kana(14))
                                .foregroundStyle(Theme.ink)
                            Text(use.en)
                                .font(.rounded(13, .medium))
                                .foregroundStyle(Theme.ink2)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Image(systemName: speaker.speakingText == use.say ? "speaker.wave.2.fill" : "speaker.wave.1")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(palette.deep)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: Self.useHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(use.kana), \(use.en). Plays the word.")
                if i < uses.count - 1 {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
    }

    @ViewBuilder private var status: some View {
        if progress.isStarted(word.id) {
            VStack(alignment: .leading, spacing: 6) {
                side(.understand)
                side(.say)
            }
        } else {
            Text("Not started")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
        }
    }

    /// One way: its half of the plant, its level and when it comes back, and under that what was counted.
    private func side(_ way: Way) -> some View {
        let p = progress.progress(word.id, way)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                WordPlant(understand: way == .understand ? p?.level : nil, say: way == .say ? p?.level : nil, size: 24,
                          color: content.homeList[word.id]?.color ?? "sakura")
                Text(way.label(kanji: word.isKanji))
                    .font(.rounded(13, .heavy))
                    .foregroundStyle(palette.deep)
                    .frame(width: 50, alignment: .leading)
                if let p {
                    Text(ProgressStore.levelNames[p.level].prefix(1).uppercased() + ProgressStore.levelNames[p.level].dropFirst())
                        .font(.rounded(15, .bold))
                        .foregroundStyle(Theme.ink)
                    if let next = progress.nextReviewText(word.id, way) {
                        Text("· " + next).font(.rounded(15, .medium)).foregroundStyle(Theme.ink2)
                    }
                } else {
                    Text("Not started").font(.rounded(15, .medium)).foregroundStyle(Theme.ink3)
                }
            }
            if let p {
                Text(counts(p, way))
                    .font(.rounded(12, .medium))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .frame(height: 17, alignment: .top)
                    // Under the level, past the plant and the direction.
                    .padding(.leading, 24 + 8 + 50 + 8)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "6 reviews · 2 missed · seen 3 days ago". Reviews are first answers in Today's session, not practice.
    private func counts(_ p: WordProgress, _ way: Way) -> String {
        var parts = [p.reviews == 0 ? "no review yet" : (p.reviews == 1 ? "1 review" : "\(p.reviews) reviews")]
        if p.lapses > 0 { parts.append("\(p.lapses) missed") }
        if let seen = progress.lastSeenText(word.id, way) { parts.append("seen \(seen)") }
        return parts.joined(separator: " · ")
    }

    /// The podcast pauses so the two voices don't talk over each other.
    private func say(_ text: String) {
        if player.isPlaying { player.pause() }
        speaker.say(text)
    }
}

/// The line between two rows, from the words on.
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 34)
    }
}
