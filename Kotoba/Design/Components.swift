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
            .overlay(Capsule().stroke(.white, lineWidth: 2.5))
            .rotationEffect(.degrees(tilt))
    }
}

/// Today's progress as a row of little pills (or a bar when there are many words).
struct ProgressPills: View {
    let done: Int
    let total: Int
    var on: Color = Theme.sun
    var off: Color = .white.opacity(0.25)

    var body: some View {
        if total <= 16 {
            HStack(spacing: 4) {
                ForEach(0..<max(total, 1), id: \.self) { i in
                    Capsule().fill(i < done ? on : off).frame(height: 8)
                }
            }
        } else {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(off)
                    Capsule().fill(on).frame(width: geo.size.width * CGFloat(done) / CGFloat(max(total, 1)))
                }
            }
            .frame(height: 8)
        }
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

/// Cream paper with a quiet dot grid, behind Today and Lists.
struct Paper: View {
    var body: some View {
        Canvas { ctx, size in
            var dots = Path()
            for y in stride(from: 10.0, to: size.height, by: 20) {
                for x in stride(from: 10.0, to: size.width, by: 20) {
                    dots.addEllipse(in: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6))
                }
            }
            ctx.fill(dots, with: .color(Color(hex: 0xF1E4D0)))
        }
        .background(Theme.cream)
        .ignoresSafeArea()
        .accessibilityHidden(true)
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

/// A tiny plant that grows with the word's level: seed, sprout, young plant, bud, flower, full bloom.
struct LevelPlant: View {
    let level: Int?
    var size: CGFloat = 24

    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width / 24
            ctx.scaleBy(x: s, y: s)
            guard let level else { return }
            let stem = Color(hex: 0x5E9E6E)
            let leaf = Color(hex: 0x48B26B)
            let soil = Color(hex: 0xB98A5E)
            if level == 0 {
                ctx.fill(Path(ellipseIn: CGRect(x: 8.5, y: 14, width: 7, height: 5.5)), with: .color(soil))
                return
            }
            let top: CGFloat = level >= 3 ? 8 : (level == 2 ? 11 : 13)
            var line = Path()
            line.move(to: CGPoint(x: 12, y: 21))
            line.addLine(to: CGPoint(x: 12, y: top))
            ctx.stroke(line, with: .color(stem), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            // Leaves
            var right = Path()
            right.move(to: CGPoint(x: 12, y: 17))
            right.addQuadCurve(to: CGPoint(x: 19, y: 12), control: CGPoint(x: 18, y: 17.5))
            right.addQuadCurve(to: CGPoint(x: 12, y: 17), control: CGPoint(x: 13, y: 12))
            ctx.fill(right, with: .color(leaf))
            if level >= 2 {
                var left = Path()
                left.move(to: CGPoint(x: 12, y: 18.5))
                left.addQuadCurve(to: CGPoint(x: 5, y: 14), control: CGPoint(x: 6, y: 19))
                left.addQuadCurve(to: CGPoint(x: 12, y: 18.5), control: CGPoint(x: 11, y: 14))
                ctx.fill(left, with: .color(leaf))
            }
            if level == 3 {
                ctx.fill(Path(ellipseIn: CGRect(x: 9.5, y: 3, width: 5, height: 7)), with: .color(Color(hex: 0xFF8FAB)))
            }
            if level >= 4 {
                let petal = Color(hex: level == 5 ? 0xFF6F96 : 0xFF8FAB)
                let r: CGFloat = level == 5 ? 3.3 : 2.8
                for k in 0..<5 {
                    let a = Double(k) / 5 * 2 * .pi - .pi / 2
                    let c = CGPoint(x: 12 + cos(a) * 3.6, y: 6.5 + sin(a) * 3.6)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(petal))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: 10, y: 4.5, width: 4, height: 4)), with: .color(Theme.sun))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(level.map { "Level \($0) of 5, \(ProgressStore.levelNames[$0])" } ?? "Not started")
    }
}

/// White capsule button on coloured cards.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = .white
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

struct Chip: View {
    let text: String
    var color: Color = Theme.ink2
    var fill: Color = .white

    var body: some View {
        Text(text)
            .font(.rounded(13, .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(fill))
    }
}

/// Section titles on cream backgrounds.
struct SectionTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.rounded(22, .heavy)).foregroundStyle(Theme.ink)
            Spacer()
            if let detail {
                Text(detail).font(.rounded(14, .semibold)).foregroundStyle(Theme.ink2)
            }
        }
    }
}
