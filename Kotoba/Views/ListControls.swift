import SwiftUI

/// The direction switch in the top bar: which side is hidden.
struct DirectionMenu: View {
    @Binding var facing: Facing
    /// In a kanji list the left side is the character, and the menu says so.
    var kanji = false

    var body: some View {
        Menu {
            // A toggle per choice: its second line shows as the small print under the first.
            ForEach(Facing.choices) { f in
                Toggle(isOn: Binding(get: { facing == f }, set: { if $0 { facing = f } })) {
                    Text(f.label(kanji: kanji))
                    Text(f.explained(kanji: kanji))
                }
                .accessibilityLabel(f.spoken(kanji: kanji))
            }
        } label: {
            Text(facing.label(kanji: kanji))
                .font(.rounded(15, .bold))
                .fixedSize()
        }
        .accessibilityLabel("Direction: \(facing.spoken(kanji: kanji))")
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
                Text("🎉")
                    .font(.system(size: 17))
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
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
        .animation(.bouncy(duration: 0.4), value: allKnown)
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
