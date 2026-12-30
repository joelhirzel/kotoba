import SwiftUI

/// A small tilted label, used sparingly (the streak).
struct Sticker: View {
    let text: String
    var tilt: Double = -3

    var body: some View {
        Text(text)
            .font(.rounded(13, .heavy))
            .foregroundStyle(Theme.sunInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.sun))
            .overlay(Capsule().stroke(Theme.card, lineWidth: 2.5))
            .rotationEffect(.degrees(tilt))
    }
}

struct ThinBar: View {
    let value: Double
    let color: Color
    var track: Color = Theme.line

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color).frame(width: max(geo.size.width * min(max(value, 0), 1), value > 0 ? 6 : 0))
            }
        }
        .frame(height: 6)
    }
}

/// One bar cut into the rounds of a list, each piece as wide as its share of the words.
struct StageBar: View {
    struct Part: Hashable {
        let done: Int
        let total: Int
    }

    let parts: [Part]
    let color: Color
    var track: Color = Theme.line
    var height: CGFloat = 7

    var body: some View {
        let shown = parts.filter { $0.total > 0 }
        let total = max(shown.reduce(0) { $0 + $1.total }, 1)
        GeometryReader { geo in
            let gap: CGFloat = 3
            let room = max(geo.size.width - gap * CGFloat(max(shown.count - 1, 0)), 0)
            HStack(spacing: gap) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, part in
                    let width = room * CGFloat(part.total) / CGFloat(total)
                    let filled = width * CGFloat(part.done) / CGFloat(part.total)
                    ZStack(alignment: .leading) {
                        Capsule().fill(track)
                        Capsule().fill(color).frame(width: part.done > 0 ? max(filled, min(height, width)) : 0)
                    }
                    .frame(width: width)
                }
            }
        }
        .frame(height: height)
    }
}

/// White capsule button on coloured cards.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = Theme.card
    var text: Color = Theme.ubeDeep

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(16, .bold))
            .foregroundStyle(text)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
