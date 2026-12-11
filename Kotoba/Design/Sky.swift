import SwiftUI

/// The part of the day, for the greeting on Today and the sky behind it.
enum Daypart: String {
    case morning, day, evening

    static var now: Daypart {
        #if DEBUG
        // To look at all three in the simulator:
        // xcrun simctl spawn booted defaults write com.joelhirzel.kotoba debug.daypart evening
        if let forced = UserDefaults.standard.string(forKey: "debug.daypart").flatMap(Daypart.init) {
            return forced
        }
        #endif
        switch Calendar.current.component(.hour, from: .now) {
        case 4..<11: return .morning
        case 11..<18: return .day
        default: return .evening
        }
    }
}

/// The coloured top of Today: a sky for the time of day with the sun or the moon behind the mascot.
/// It ends in a soft hill of the page's own cream, so the rest of the page can stay plain.
/// Lists has the quiet one: the same sky and hill, nothing in the sky, a smaller mascot.
struct Sky: View {
    let part: Daypart
    var quiet = false

    /// How far the sky reaches above the greeting: behind the status bar, and further when the page is pulled down.
    static let rise: CGFloat = 700
    /// Room under the greeting for the hill.
    static let ground: CGFloat = 34

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let look = Look(part)

            // Sky: the colour runs from the top of the screen down to the hill.
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: [look.high, look.low]),
                    startPoint: CGPoint(x: 0, y: h - 270),
                    endPoint: CGPoint(x: 0, y: h - 30)
                )
            )

            if part == .evening, !quiet {
                let stars: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.10, 196, 4), (0.27, 168, 2), (0.43, 204, 3), (0.56, 158, 5), (0.62, 104, 2), (0.70, 190, 2),
                ]
                for (x, up, r) in stars {
                    ctx.fill(Self.star(at: CGPoint(x: w * x, y: h - up), radius: r), with: .color(.white.opacity(0.9)))
                }
            }

            // Sun or moon, where the mascot stands. In the morning it is only just coming up.
            let centre = CGPoint(x: w - 70, y: h - (part == .morning ? 58 : 100))
            let r: CGFloat = part == .morning ? 66 : 58
            if !quiet {
                ctx.fill(Self.circle(centre, r + 22), with: .color(look.glow))
                ctx.fill(Self.circle(centre, r), with: .color(look.disc))
            }

            if part != .evening, !quiet {
                ctx.fill(Self.cloud(at: CGPoint(x: 74, y: h - 184), scale: 1), with: .color(.white.opacity(0.85)))
                ctx.fill(Self.cloud(at: CGPoint(x: w - 152, y: h - 150), scale: 0.72), with: .color(.white.opacity(0.85)))
            }

            // A far hill, a shade lighter than the sky.
            var far = Path()
            far.move(to: CGPoint(x: 0, y: h - 44))
            far.addCurve(
                to: CGPoint(x: w, y: h - 24),
                control1: CGPoint(x: w * 0.30, y: h - 80),
                control2: CGPoint(x: w * 0.72, y: h - 4)
            )
            far.addLine(to: CGPoint(x: w, y: h))
            far.addLine(to: CGPoint(x: 0, y: h))
            far.closeSubpath()
            ctx.fill(far, with: .color(.white.opacity(0.4)))

            // The near hill is the page itself, rising to where the mascot stands.
            var near = Path()
            near.move(to: CGPoint(x: 0, y: h - 8))
            near.addCurve(
                to: CGPoint(x: w, y: h - 50),
                control1: CGPoint(x: w * 0.38, y: h - 2),
                control2: CGPoint(x: w * 0.62, y: h - 62)
            )
            near.addLine(to: CGPoint(x: w, y: h + 1))
            near.addLine(to: CGPoint(x: 0, y: h + 1))
            near.closeSubpath()
            ctx.fill(near, with: .color(Theme.cream))

            // The mascot's shadow on the hill.
            let shadow = quiet
                ? CGRect(x: w - 50 - 20, y: h - Self.ground - 10, width: 40, height: 6)
                : CGRect(x: w - 66 - 30, y: h - Self.ground - 11, width: 60, height: 9)
            ctx.fill(Path(ellipseIn: shadow), with: .color(Theme.ink.opacity(0.08)))
        }
        .accessibilityHidden(true)
    }

    private struct Look {
        let high: Color
        let low: Color
        let disc: Color
        let glow: Color

        init(_ part: Daypart) {
            switch part {
            case .morning:
                high = Color(hex: 0xFFD6A3)
                low = Color(hex: 0xFFECCB)
                disc = Color(hex: 0xFFBE4D)
                glow = disc.opacity(0.28)
            case .day:
                high = Color(hex: 0xBBDCFA)
                low = Color(hex: 0xDDEEFD)
                disc = Color(hex: 0xFFD75E)
                glow = .white.opacity(0.4)
            case .evening:
                high = Color(hex: 0xB7A8F0)
                low = Color(hex: 0xF6D5E3)
                disc = Color(hex: 0xFFF6D6)
                glow = .white.opacity(0.28)
            }
        }
    }

    private static func circle(_ centre: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))
    }

    private static func cloud(at p: CGPoint, scale s: CGFloat) -> Path {
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: p.x - 28 * s, y: p.y - 8 * s, width: 56 * s, height: 16 * s),
            cornerSize: CGSize(width: 8 * s, height: 8 * s)
        )
        path.addEllipse(in: CGRect(x: p.x - 17 * s, y: p.y - 19 * s, width: 23 * s, height: 23 * s))
        path.addEllipse(in: CGRect(x: p.x - 1 * s, y: p.y - 14 * s, width: 18 * s, height: 18 * s))
        return path
    }

    private static func star(at p: CGPoint, radius r: CGFloat) -> Path {
        if r < 3 { return circle(p, r * 0.8) }
        var path = Path()
        let tips = [CGPoint(x: p.x, y: p.y - r), CGPoint(x: p.x + r, y: p.y), CGPoint(x: p.x, y: p.y + r), CGPoint(x: p.x - r, y: p.y)]
        path.move(to: tips[3])
        for tip in tips { path.addQuadCurve(to: tip, control: p) }
        return path
    }
}
