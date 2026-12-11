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
