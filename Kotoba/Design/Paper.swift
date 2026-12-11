import SwiftUI

/// What the paper behind Today, Lists and the review looks like. Chosen in Settings.
enum PaperStyle: String, CaseIterable, Identifiable {
    /// Seigaiha, the wave pattern of Japanese printed paper, with a few waves in the list colours.
    case waves
    /// Rows of small rice balls, the mascot as a pattern, a few of them in the list colours.
    case onigiri
    case plain

    static let key = "look.paper"
    static let standard = PaperStyle.waves

    var id: String { rawValue }

    var label: String {
        switch self {
        case .waves: "Waves"
        case .onigiri: "Onigiri"
        case .plain: "Plain"
        }
    }
}

/// Cream paper behind Today, Lists and the review. It stays put while the page scrolls.
struct Paper: View {
    @AppStorage(PaperStyle.key) private var raw = PaperStyle.standard.rawValue

    var body: some View {
        let style = PaperStyle(rawValue: raw) ?? .standard
        Canvas { ctx, size in
            switch style {
            case .waves: Self.waves(ctx, size)
            case .onigiri: Self.riceBalls(ctx, size)
            case .plain: break
            }
        }
        .background(Theme.cream)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// The same "random" number for the same place every time, so the paper never changes.
    private static func chance(_ a: Int, _ b: Int, _ salt: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663 ^ salt &* 83_492_791)
        h ^= h >> 33
        h = h &* 0xff51_afd7_ed55_8ccd
        h ^= h >> 33
        h = h &* 0xc4ce_b9fe_1a85_ec53
        h ^= h >> 33
        return Double(h % 10_000) / 10_000
    }

    // MARK: Waves

    private static func waves(_ ctx: GraphicsContext, _ size: CGSize) {
        let r: CGFloat = 30
        let rings: [CGFloat] = [1, 0.68, 0.36]
        let line = Color(hex: 0xF2E5D0)
        let tints: [UInt32] = [0xFFE9DD, 0xE2F3E6, 0xE0EEFD, 0xFFF2CC, 0xFDE6EE, 0xEEE9FE]
        let columns = Int(size.width / (2 * r)) + 2

        // Row after row from the top: each row lies over the lower half of the one before.
        var row = 0
        var cy: CGFloat = 0
        while cy - r < size.height {
            let shift: CGFloat = row.isMultiple(of: 2) ? 0 : r
            var fills = Path()
            var lines = Path()
            var coloured: [(Path, Color)] = []
            for col in -1..<columns {
                let cx = CGFloat(col) * 2 * r + shift
                let whole = CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
                if chance(row, col, 1) < 0.07 {
                    let tint = tints[Int(chance(row, col, 2) * Double(tints.count)) % tints.count]
                    coloured.append((Path(ellipseIn: whole), Color(hex: tint)))
                } else {
                    fills.addEllipse(in: whole)
                }
                for k in rings {
                    lines.addEllipse(in: CGRect(x: cx - r * k, y: cy - r * k, width: 2 * r * k, height: 2 * r * k))
                }
            }
            ctx.fill(fills, with: .color(Theme.cream))
            for (path, color) in coloured { ctx.fill(path, with: .color(color)) }
            ctx.stroke(lines, with: .color(line), lineWidth: 1)
            row += 1
            cy += r / 2
        }
    }

    // MARK: Onigiri

    private static func riceBalls(_ ctx: GraphicsContext, _ size: CGSize) {
        let dx: CGFloat = 60, dy: CGFloat = 52
        let colours: [UInt32] = [0xFBD9E4, 0xD5EDDA, 0xD3E6FB, 0xFFE9A8, 0xE1D9FC, 0xFFD9C7]
        let tilts: [Double] = [-10, 6, -4, 10]
        for row in 0...Int(size.height / dy) + 1 {
            for col in -1...Int(size.width / dx) + 1 {
                var c = ctx
                c.translateBy(x: CGFloat(col) * dx + (row.isMultiple(of: 2) ? 0 : dx / 2), y: CGFloat(row) * dy)
                c.rotate(by: .degrees(tilts[(row * 3 + col + 8) % tilts.count]))
                c.scaleBy(x: 1.2, y: 1.2)
                if chance(row, col, 1) < 0.16 {
                    let colour = colours[Int(chance(row, col, 2) * Double(colours.count)) % colours.count]
                    riceBall(c, rice: Color(hex: colour), nori: .white.opacity(0.75))
                } else {
                    riceBall(c, rice: Color(hex: 0xF8ECD9), nori: Color(hex: 0xEEDDC3))
                }
            }
        }
    }

    private static func riceBall(_ c: GraphicsContext, rice: Color, nori: Color) {
        let top = CGPoint(x: 0, y: -10), right = CGPoint(x: 11, y: 8.5), left = CGPoint(x: -11, y: 8.5)
        var shape = Path()
        shape.move(to: CGPoint(x: -5.5, y: -1))
        shape.addArc(tangent1End: top, tangent2End: right, radius: 4.6)
        shape.addArc(tangent1End: right, tangent2End: left, radius: 4.6)
        shape.addArc(tangent1End: left, tangent2End: top, radius: 4.6)
        shape.closeSubpath()
        c.fill(shape, with: .color(rice))
        c.fill(Path(roundedRect: CGRect(x: -3.8, y: 2, width: 7.6, height: 6.5), cornerRadius: 1.6), with: .color(nori))
    }
}
