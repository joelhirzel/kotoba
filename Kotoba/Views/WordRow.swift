import SwiftUI

/// Which side of each word is hidden while going through a list.
enum Facing: String, CaseIterable, Identifiable {
    /// Japanese shown, English hidden.
    case japanese
    /// English shown, Japanese hidden.
    case english
    /// Each word switches side every time it is reviewed.
    case mixed
    /// Nothing hidden: for reading a list.
    case open

    var id: String { rawValue }

    var label: String {
        switch self {
        case .japanese: "あ → A"
        case .english: "A → あ"
        case .mixed: "Mix"
        case .open: "Both"
        }
    }

    var spoken: String {
        switch self {
        case .japanese: "Japanese to English"
        case .english: "English to Japanese"
        case .mixed: "Mixed directions"
        case .open: "Show both sides"
        }
    }

    func hidden(reviews: Int) -> Side? {
        switch self {
        case .japanese: .english
        case .english: .japanese
        case .mixed: reviews.isMultiple(of: 2) ? .english : .japanese
        case .open: nil
        }
    }
}

enum Side {
    case japanese, english
}

/// One pass through a list: what has been peeked at and marked. Nothing in here is saved.
@Observable
final class Pass {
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
    func toggle(_ id: String, knew: Bool, progress: ProgressStore) {
        let before = marks[id]
        if let undo = undos[id] {
            progress.undo(undo)
            undos[id] = nil
            marks[id] = nil
            if before == knew { return }
        }
        undos[id] = progress.mark(id, knew: knew)
        marks[id] = knew
        revealed.insert(id)
    }

    var knewCount: Int { marks.values.filter { $0 }.count }
    var missed: [String] { marks.filter { !$0.value }.map(\.key) }
}

/// One word: Japanese on the left, English on the right.
/// Tap to peek, swipe right for "knew it", swipe left for "missed it".
/// Every row has the same height, whatever is hidden or shown, so words keep their place.
struct WordRow: View {
    @Environment(ProgressStore.self) private var progress

    let word: Word
    let palette: Palette
    let facing: Facing
    let pass: Pass
    /// Called when the hidden side is uncovered, by a tap or by marking.
    var onReveal: (Word) -> Void = { _ in }
    /// Called when an uncovered word is tapped.
    var onDetail: (Word) -> Void = { _ in }

    static let height: CGFloat = 58
    /// How far a swipe has to travel to count.
    private static let trigger: CGFloat = 56

    @State private var drag: CGFloat = 0

    var body: some View {
        let p = progress.progress(word.id)
        let hidden: Side? = pass.isOpen(word.id) ? nil : facing.hidden(reviews: p?.reviews ?? 0)
        HStack(spacing: 10) {
            indicator
            cell(covered: hidden == .japanese, length: word.kana.count * 17) {
                japanese(level: p?.level)
            }
            cell(covered: hidden == .english, length: word.en.count * 7) {
                Text(word.en)
                    .font(.rounded(15, .medium))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            LevelPlant(level: p?.level, size: 22)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(height: Self.height)
        .background(.white)
        .offset(x: drag)
        .background { swipeBackground }
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            if hidden != nil {
                pass.reveal(word.id)
                onReveal(word)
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
        .sensoryFeedback(.selection, trigger: abs(drag) >= Self.trigger)
        .sensoryFeedback(.impact(weight: .light), trigger: pass.marks[word.id])
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Knew it") { mark(true) }
        .accessibilityAction(named: "Missed it") { mark(false) }
    }

    /// Swiping right says "knew it", left "missed it". The other way changes the answer, the same way again takes it back.
    private func mark(_ knew: Bool) {
        let wasHidden = !pass.isOpen(word.id)
        pass.toggle(word.id, knew: knew, progress: progress)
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
                    .foregroundStyle(armed ? .white : color)
                    .padding(.horizontal, 18)
            }
        }
    }

    /// Today's answer, or a dot when the word is due.
    private var indicator: some View {
        // A ZStack keeps its width when empty, so the words never shift sideways.
        ZStack {
            if let knew = pass.marks[word.id] {
                Image(systemName: knew ? "checkmark" : "xmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(knew ? Theme.knew : Theme.missed)
                    .accessibilityLabel(knew ? "Knew it" : "Missed it")
            } else if progress.isDue(word.id) {
                Circle()
                    .fill(palette.fill)
                    .frame(width: 7, height: 7)
                    .accessibilityLabel("Due")
            }
        }
        .frame(width: 14)
    }

    // MARK: Cells

    private func cell(covered: Bool, length: Int, @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: .leading) {
            if covered {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.tint)
                    .frame(width: CGFloat(min(max(length, 44), 140)), height: 20)
                    .accessibilityLabel("Hidden. Tap to peek.")
            } else {
                content()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Kana first; kanji join in once the word has grown far enough.
    @ViewBuilder private func japanese(level: Int?) -> some View {
        let lvl = level ?? -1
        if word.hasKanji, let kanji = word.kanji, lvl >= 5 {
            VStack(alignment: .leading, spacing: 1) {
                Text(word.kana).font(.kana(11)).foregroundStyle(Theme.ink2)
                Text(kanji).font(.kana(19)).foregroundStyle(Theme.ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else if word.hasKanji, let kanji = word.kanji, lvl >= ProgressStore.kanjiLevel {
            VStack(alignment: .leading, spacing: 1) {
                Text(word.kana).font(.kana(19)).foregroundStyle(Theme.ink)
                Text(kanji).font(.kana(12)).foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            Text(word.kana)
                .font(.kana(19))
                .foregroundStyle(Theme.ink)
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

/// The direction switch and the two toggles above a list.
struct PassControls: View {
    @Binding var facing: Facing
    /// Nil where the order can't be shuffled.
    var shuffled: Binding<Bool>?
    @Binding var sound: Bool
    let palette: Palette

    var body: some View {
        HStack(spacing: 8) {
            Picker("Direction", selection: $facing) {
                ForEach(Facing.allCases) { f in
                    Text(f.label).accessibilityLabel(f.spoken).tag(f)
                }
            }
            .pickerStyle(.segmented)
            if let shuffled {
                toggle("shuffle", isOn: shuffled, label: "Shuffle")
            }
            toggle(sound ? "speaker.wave.2.fill" : "speaker.slash.fill", isOn: $sound, label: "Say each word when it's uncovered")
        }
    }

    private func toggle(_ symbol: String, isOn: Binding<Bool>, label: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isOn.wrappedValue ? palette.deep : Theme.ink3)
                .frame(width: 38, height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isOn.wrappedValue ? palette.tint : Theme.badge))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}

/// The word on its own, with its example sentence. Opens from the bottom, so the list doesn't move.
struct WordDetail: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(Speaker.self) private var speaker
    @Environment(PodcastPlayer.self) private var player

    let word: Word
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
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
                Spacer(minLength: 0)
                Button {
                    say(word.speechText)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(palette.fill))
                }
                .accessibilityLabel("Say \(word.kana)")
            }

            if let ex = word.ex {
                Button {
                    say(ex.kanji)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(ex.kana)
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
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Example: \(ex.en). Plays the sentence.")
            }

            status
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.height(word.ex == nil ? 250 : 370), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.tint)
    }

    @ViewBuilder private var status: some View {
        if let p = progress.progress(word.id) {
            HStack(spacing: 8) {
                LevelPlant(level: p.level, size: 24)
                Text(ProgressStore.levelNames[p.level].capitalized)
                    .font(.rounded(15, .bold))
                    .foregroundStyle(Theme.ink)
                if let next = progress.nextReviewText(word.id) {
                    Text("· " + next).font(.rounded(15, .medium)).foregroundStyle(Theme.ink2)
                }
            }
        } else {
            Text("Not started yet. It starts with your first swipe.")
                .font(.rounded(14, .medium))
                .foregroundStyle(Theme.ink2)
        }
    }

    /// The podcast pauses so the two voices don't talk over each other.
    private func say(_ text: String) {
        if player.isPlaying { player.pause() }
        speaker.say(text)
    }
}

/// The dashed line between rows.
struct DashedDivider: View {
    var body: some View {
        Line()
            .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
            .padding(.leading, 34)
            .padding(.trailing, 14)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return p
        }
    }
}
