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

/// A tiny plant with two sides, one for each way a word is asked.
/// The left side grows with あ → A (the Japanese, on the left of a row, is what you start from),
/// the right side with A → あ. Each side goes: small leaf, full leaf, second leaf and half a bud,
/// half a flower, half a full bloom. The flower is only whole once both sides are there.
struct WordPlant: View {
    /// Level あ → A, nil while that way hasn't started.
    let understand: Int?
    /// Level A → あ, nil while that way hasn't started.
    let say: Int?
    var size: CGFloat = 24

    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width / 24
            ctx.scaleBy(x: s, y: s)
            guard understand != nil || say != nil else { return }
            let stem = Color(hex: 0x5E9E6E)
            let leaf = Color(hex: 0x48B26B)
            let soil = Color(hex: 0xB98A5E)
            let top = max(understand ?? 0, say ?? 0)
            if top == 0 {
                ctx.fill(Path(ellipseIn: CGRect(x: 8.5, y: 14, width: 7, height: 5.5)), with: .color(soil))
                return
            }
            let stemTop: CGFloat = top >= 3 ? 8 : (top == 2 ? 11 : 13)
            var line = Path()
            line.move(to: CGPoint(x: 12, y: 21))
            line.addLine(to: CGPoint(x: 12, y: stemTop))
            ctx.stroke(line, with: .color(stem), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

            let centre = CGPoint(x: 12, y: 6.5)
            for (level, dir) in [(understand, CGFloat(-1)), (say, CGFloat(1))] {
                guard let level, level >= 1 else { continue }
                ctx.fill(Self.leaf(baseY: 18.5, length: level == 1 ? 4.2 : 7, dir: dir), with: .color(leaf))
                if level >= 3 {
                    ctx.fill(Self.leaf(baseY: 14, length: 4.6, dir: dir), with: .color(leaf))
                }
                if level == 3 {
                    var bud = Path()
                    bud.addArc(center: centre, radius: 2.6, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: dir < 0)
                    bud.closeSubpath()
                    ctx.fill(bud, with: .color(Color(hex: 0xFF8FAB)))
                }
                if level >= 4 {
                    let petal = Color(hex: level == 5 ? 0xFF6F96 : 0xFFA9BF)
                    let r: CGFloat = level == 5 ? 3.0 : 2.4
                    let reach: CGFloat = level == 5 ? 3.5 : 3.0
                    for degrees in [-60.0, 0, 60] {
                        let a = (dir > 0 ? degrees : 180 - degrees) * .pi / 180
                        let c = CGPoint(x: centre.x + cos(a) * reach, y: centre.y + sin(a) * reach)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(petal))
                    }
                }
            }
            if top >= 4 {
                ctx.fill(Path(ellipseIn: CGRect(x: 10, y: 4.5, width: 4, height: 4)), with: .color(Theme.sun))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(spoken)
    }

    /// A leaf from the stem out to one side.
    private static func leaf(baseY: CGFloat, length: CGFloat, dir: CGFloat) -> Path {
        var p = Path()
        let base = CGPoint(x: 12, y: baseY)
        let tip = CGPoint(x: 12 + dir * length, y: baseY - length * 0.72)
        p.move(to: base)
        p.addQuadCurve(to: tip, control: CGPoint(x: 12 + dir * length * 0.86, y: baseY + 0.5))
        p.addQuadCurve(to: base, control: CGPoint(x: 12 + dir * length * 0.14, y: baseY - length * 0.72))
        return p
    }

    private var spoken: String {
        guard understand != nil || say != nil else { return "Not started" }
        func side(_ way: Way, _ level: Int?) -> String {
            guard let level else { return "\(way.spoken): not started" }
            return "\(way.spoken): \(ProgressStore.levelNames[level]), level \(level) of 5"
        }
        return side(.understand, understand) + ". " + side(.say, say)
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
