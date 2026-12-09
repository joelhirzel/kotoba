import SwiftUI

/// What one review pass knows: which words are covered, peeked at and answered. Lists never reorder.
@Observable
final class ReviewSession {
    private(set) var covered: Set<String> = []
    private(set) var revealed: Set<String> = []
    private(set) var results: [String: Bool] = [:]
    /// Second passes over missed words don't move them in the schedule again.
    private(set) var practice: Set<String> = []

    func begin(due: Set<String>, earlier: [String: Bool]) {
        covered = due
        revealed = []
        results = earlier
        practice = []
    }

    func isCovered(_ id: String) -> Bool { covered.contains(id) && !revealed.contains(id) && results[id] == nil }
    func isAsking(_ id: String) -> Bool { covered.contains(id) && revealed.contains(id) && results[id] == nil }

    func reveal(_ id: String) { revealed.insert(id) }

    func record(_ id: String, knew: Bool) -> Bool {
        results[id] = knew
        return !practice.contains(id)
    }

    var missed: [String] { results.filter { !$0.value }.map(\.key) }
    var open: Int { covered.filter { results[$0] == nil }.count }

    func goOverMissed() {
        let ids = missed
        for id in ids {
            results[id] = nil
            revealed.remove(id)
            covered.insert(id)
            practice.insert(id)
        }
    }

    func practiseAll(_ ids: [String]) {
        for id in ids {
            results[id] = nil
            revealed.remove(id)
            covered.insert(id)
            practice.insert(id)
        }
    }
}

enum RowMode {
    case browse, review
}

struct WordRow: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(Speaker.self) private var speaker
    @Environment(PodcastPlayer.self) private var player

    let number: Int
    let word: Word
    let palette: Palette
    let mode: RowMode
    let session: ReviewSession
    @Binding var expanded: String?

    private var p: WordProgress? { progress.progress(word.id) }
    private var level: Int? { p?.level }
    private var isOpen: Bool { expanded == word.id }
    /// Early levels ask "what does this mean?", later ones "how do you say this?".
    private var produce: Bool { (level ?? 0) >= ProgressStore.produceLevel }

    var body: some View {
        VStack(spacing: 0) {
            row
            if showsCard {
                card
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .opacity(dimmed ? 0.4 : 1)
    }

    private var inSession: Bool { session.covered.contains(word.id) }
    private var dimmed: Bool { mode == .review && !inSession && session.results[word.id] == nil }
    private var showsCard: Bool {
        switch mode {
        case .browse: isOpen
        case .review: session.isAsking(word.id) || (isOpen && session.results[word.id] != nil)
        }
    }

    // MARK: Row

    private var row: some View {
        HStack(spacing: 14) {
            NumberBadge(
                number: number,
                palette: badgePalette,
                result: mode == .review ? session.results[word.id] : nil
            )
            VStack(alignment: .leading, spacing: 3) {
                lines
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(session.isCovered(word.id) && mode == .review ? "Shows the answer" : "Shows the example")
    }

    private var badgePalette: Palette? {
        mode == .review && inSession ? palette : nil
    }

    @ViewBuilder private var lines: some View {
        if mode == .review && session.isCovered(word.id) {
            if produce {
                Text(word.en).font(.rounded(18, .semibold)).foregroundStyle(Theme.ink)
            } else {
                JapaneseText(word: word, level: level)
            }
            peek
        } else if mode == .review && produce && inSession {
            Text(word.en).font(.rounded(18, .semibold)).foregroundStyle(Theme.ink)
            JapaneseText(word: word, level: level, size: 19)
        } else {
            JapaneseText(word: word, level: level)
            Text(word.en)
                .font(.rounded(15, .medium))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A soft bar where the answer will appear, about as long as the hidden text.
    private var peek: some View {
        let hidden = produce ? word.kana.count * 18 : word.en.count * 7
        return Capsule()
            .fill(palette.tint)
            .frame(width: CGFloat(min(max(hidden, 56), 190)), height: 14)
            .padding(.vertical, 3)
            .accessibilityLabel("Hidden. Tap to peek.")
    }

    @ViewBuilder private var trailing: some View {
        if mode == .review, let knew = session.results[word.id] {
            Image(systemName: knew ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(knew ? Theme.knew : Theme.missed)
                .accessibilityLabel(knew ? "Knew it" : "Missed it")
        } else if mode == .browse && progress.isNewToday(word.id) {
            Text("new")
                .font(.rounded(12, .bold))
                .foregroundStyle(Theme.sunInk.opacity(0.8))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.sun.opacity(0.28)))
        } else {
            LevelPlant(level: level)
        }
    }

    private func tap() {
        withAnimation(.snappy(duration: 0.25)) {
            if mode == .review && session.isCovered(word.id) {
                session.reveal(word.id)
                expanded = word.id
                say(word.speechText)
            } else {
                expanded = isOpen ? nil : word.id
            }
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let ex = word.ex {
                Button {
                    say(ex.kanji)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ex.kana)
                                .font(.kana(17))
                                .foregroundStyle(Theme.ink)
                                .lineSpacing(4)
                            Text(ex.en)
                                .font(.rounded(14, .medium))
                                .foregroundStyle(Theme.ink2)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: speaker.speakingText == ex.kanji ? "speaker.wave.2.fill" : "speaker.wave.1")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.deep)
                            .padding(.top, 3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Example: \(ex.en). Plays the sentence.")
            }
            HStack(spacing: 10) {
                Button {
                    say(word.speechText)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(palette.fill))
                }
                .accessibilityLabel("Say \(word.kana)")
                Spacer()
                actions
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.tint.opacity(0.55)))
    }

    @ViewBuilder private var actions: some View {
        if mode == .review && session.isAsking(word.id) {
            Button("Missed it") { answer(false) }
                .buttonStyle(PillButtonStyle(fill: .white, text: Theme.missed))
            Button("Knew it") { answer(true) }
                .buttonStyle(PillButtonStyle(fill: Theme.knew, text: .white))
        } else if p == nil {
            Button("Start learning") {
                progress.start([word.id])
            }
            .buttonStyle(PillButtonStyle(fill: .white, text: palette.deep))
        } else if let p {
            HStack(spacing: 6) {
                LevelPlant(level: p.level, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ProgressStore.levelNames[p.level].capitalized)
                        .font(.rounded(14, .bold))
                        .foregroundStyle(Theme.ink2)
                    if let next = progress.nextReviewText(word.id) {
                        Text(next.prefix(1).capitalized + next.dropFirst()).font(.rounded(12, .medium)).foregroundStyle(Theme.ink3)
                    }
                }
            }
        }
    }

    /// The podcast pauses so the two voices don't talk over each other.
    private func say(_ text: String) {
        if player.isPlaying { player.pause() }
        speaker.say(text)
    }

    private func answer(_ knew: Bool) {
        withAnimation(.snappy(duration: 0.25)) {
            if session.record(word.id, knew: knew) {
                progress.answer(word.id, knew: knew)
            }
            expanded = nil
        }
    }
}

/// The dashed line between rows.
struct DashedDivider: View {
    var body: some View {
        Line()
            .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
            .padding(.leading, 60)
            .padding(.trailing, 20)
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
