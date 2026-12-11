import SwiftUI

/// The direction switch in the top bar: which side is hidden.
struct DirectionMenu: View {
    @Binding var facing: Facing

    var body: some View {
        Menu {
            Picker("Direction", selection: $facing) {
                ForEach(Facing.choices) { f in
                    Group {
                        Text(f.label)
                        Text(f.explained)
                    }
                    .accessibilityLabel(f.spoken)
                    .tag(f)
                }
            }
        } label: {
            Text(facing.label)
                .font(.rounded(15, .bold))
                .fixedSize()
        }
        .accessibilityLabel("Direction: \(facing.spoken)")
    }
}

/// About ten words that are practised as one round, top to bottom, until they sit.
struct WordGroup: Identifiable {
    let id: String
    /// In list order.
    let ids: [String]

    static let size = 10

    /// Tens, with a short tail joining the group before it.
    static func split(_ ids: [String]) -> [WordGroup] {
        var parts = stride(from: 0, to: ids.count, by: size).map { Array(ids[$0..<min($0 + size, ids.count)]) }
        if parts.count > 1, let last = parts.last, last.count <= 3 {
            parts.removeLast()
            parts[parts.count - 1] += last
        }
        return parts.map { WordGroup(id: "group:" + $0[0], ids: $0) }
    }

    /// A new order that differs from the one on screen.
    func mixed(after current: [String]?) -> [String] {
        guard ids.count > 1 else { return ids }
        var next = ids.shuffled()
        while next == (current ?? ids) { next = ids.shuffled() }
        return next
    }
}

/// Under each group: how this round went, dot by dot, and one tap to hide the group for another round.
struct GroupFooter: View {
    /// In the order shown.
    let ids: [String]
    let pass: Pass
    let palette: Palette
    let again: () -> Void

    static let height: CGFloat = 46

    var body: some View {
        let allKnown = !ids.isEmpty && ids.allSatisfy { pass.marks[$0] == true }
        let anyOpen = ids.contains { pass.isOpen($0) }
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(ids, id: \.self) { id in
                    Circle()
                        .fill(color(pass.marks[id]))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(summary)
            if allKnown {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.knew)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            Button(action: again) {
                Label("Again", systemImage: "arrow.counterclockwise")
                    .font(.rounded(13, .bold))
                    .foregroundStyle(palette.deep)
                    .padding(.horizontal, 13)
                    .frame(height: 30)
                    .background(Capsule().fill(palette.tint))
                    .frame(height: Self.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(anyOpen ? 1 : 0.35)
            .disabled(!anyOpen)
            .accessibilityLabel("Hide these \(ids.count) words again")
        }
        .padding(.leading, 34)
        .padding(.trailing, 14)
        .frame(height: Self.height)
        .animation(.snappy(duration: 0.25), value: allKnown)
        .sensoryFeedback(.success, trigger: allKnown) { _, now in now }
    }

    private func color(_ mark: Bool?) -> Color {
        switch mark {
        case true: Theme.knew
        case false: Theme.missed
        default: Theme.line
        }
    }

    private var summary: String {
        let knew = ids.filter { pass.marks[$0] == true }.count
        let missed = ids.filter { pass.marks[$0] == false }.count
        return "\(knew) known, \(missed) missed, of \(ids.count)"
    }
}
