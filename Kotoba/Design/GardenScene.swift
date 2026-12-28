import SwiftUI

// The garden is one picture: a hillside with a bed for every list and a cherry tree for the kanji.
// `Hillside` is where things stand, `Garden` is what grows there today, and the views at the end draw it
// in layers, so that only the plants and the clouds are drawn again for every frame.

func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

private func smooth(_ v: CGFloat) -> CGFloat { v * v * (3 - 2 * v) }

/// A number between 0 and 1 that looks random and is the same every time, so nothing jumps between visits.
private func scatter(_ a: Int, _ b: Int) -> CGFloat {
    let v = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453
    return CGFloat(v - floor(v))
}

func blend(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
    func parts(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }
    let x = parts(a), y = parts(b)
    // `t` may lie a little outside 0…1, for the bands further back than the first N5 band.
    func part(_ from: Double, _ to: Double) -> Double { min(max(from + (to - from) * t, 0), 1) }
    return Color(.sRGB, red: part(x.0, y.0), green: part(x.1, y.1), blue: part(x.2, y.2), opacity: 1)
}

/// The colour a list's flowers have. Matcha lists flower white, so they stand out from the leaves.
func flowerHex(_ palette: String) -> UInt32 {
    switch palette {
    case "persimmon": 0xFF7A45
    case "matcha": 0xFFFFFF
    case "sky": 0x58A6F0
    case "yuzu": 0xFFC21A
    case "sakura": 0xF0709A
    case "teal": 0x3DBDB2
    default: 0x9273F2
    }
}

// MARK: Where things stand

/// The hillside in its own 402 × 874 space: nine bands of hill, back to front, a path winding down the
/// middle and beds left and right of it. `GardenFit` brings it onto the screen.
enum Hillside {
    static let width: CGFloat = 402
    static let height: CGFloat = 874
    /// The picture stands this much higher, so the front beds clear the card and the tabs on Today.
    static let raised: CGFloat = 60
    /// Where each band starts, back to front. The two thin bands at the back hold the extra topic lists.
    static let tops: [CGFloat] = [250, 274, 302, 341.6, 386.6, 438.8, 498.2, 566.6, 645.8]
    /// Beds in each band, back to front: 14 for the extra topic lists, then 28 for the N5 lists.
    /// A list beyond that gets no bed.
    static let bedCounts = [7, 7, 5, 5, 4, 4, 4, 3, 3]
    /// The bands at the back that belong to the extra topic lists.
    static let extraBands = 2

    /// The onigiri on the path: at the front when the day begins, at the top of the hill when its words are done.
    static func walk(_ share: Double) -> (at: CGPoint, size: CGFloat) {
        let t = CGFloat(min(max(share, 0), 1)), y = lerp(738, 330, t), size = lerp(48, 24, t)
        let foot = y + size * 0.45
        for band in stride(from: tops.count - 1, through: 0, by: -1) {
            let near = edge(band + 1, pathX(band + 1)), far = edge(band, pathX(band))
            if foot <= near, foot > far {
                return (CGPoint(x: lerp(pathX(band + 1), pathX(band), smooth((near - foot) / (near - far))), y: y), size)
            }
        }
        return (CGPoint(x: pathX(tops.count), y: y), size)
    }

    /// How near a band is: 0 for the furthest N5 band, 1 at the front. The bands of the extra lists lie
    /// further back still, so theirs is below 0 and everything on them is drawn a little smaller and paler.
    static func depth(_ band: Int) -> Double {
        let k = Double(band - extraBands)
        return k < 0 ? k * 0.12 : k / Double(tops.count - extraBands - 1)
    }

    /// The upper edge of a band at `x`. One past the last band is the grass at the very front.
    static func edge(_ band: Int, _ x: CGFloat) -> CGFloat {
        if band >= tops.count { return 772 + 7 * sin(x / width * .pi * 1.3 + 1) }
        let k = band - extraBands
        let amp = 6 + CGFloat(k) * 1.6
        return tops[band] + amp * sin(x / width * .pi * (1.05 + CGFloat(k % 3) * 0.3) + CGFloat(k) * 1.7 + 0.4)
    }

    /// The middle of the path where a band starts.
    static func pathX(_ band: Int) -> CGFloat {
        let k = CGFloat(band - extraBands)
        // Behind the N5 beds the bands are thin, so the path runs on gently to the top of the hill.
        if k < 0 { return width * 0.5 + 54 * sin(0.3) + k * 12 }
        return width * 0.5 + 54 * sin(k * 1.1 + 0.3)
    }

    static func pathWidth(_ band: Int) -> CGFloat {
        max(2.5, lerp(6, 30, CGFloat(band - extraBands) / CGFloat(tops.count - extraBands)))
    }

    /// The beds of every band, those left of the path first.
    static let plots: [[Plot]] = (0..<tops.count).map { band in
        let d = CGFloat(Hillside.depth(band)), gap = lerp(8, 13, d), margin: CGFloat = 11
        let top = Hillside.pathX(band), topWidth = Hillside.pathWidth(band)
        let bottom = Hillside.pathX(band + 1), bottomWidth = Hillside.pathWidth(band + 1)
        let leftTop = (margin, top - topWidth / 2 - gap), leftBottom = (margin, bottom - bottomWidth / 2 - gap)
        let rightTop = (top + topWidth / 2 + gap, Hillside.width - margin)
        let rightBottom = (bottom + bottomWidth / 2 + gap, Hillside.width - margin)
        let count = Hillside.bedCounts[band]
        let leftWidth = (leftTop.1 - leftTop.0 + leftBottom.1 - leftBottom.0) / 2
        let rightWidth = (rightTop.1 - rightTop.0 + rightBottom.1 - rightBottom.0) / 2
        let onLeft = max(1, min(count - 1, Int((CGFloat(count) * leftWidth / (leftWidth + rightWidth)).rounded())))
        var row: [Plot] = []
        for (n, t, b) in [(onLeft, leftTop, leftBottom), (count - onLeft, rightTop, rightBottom)] {
            func cut(_ side: (CGFloat, CGFloat), _ k: Int) -> CGFloat {
                side.0 + (side.1 - side.0 + gap) * CGFloat(k) / CGFloat(n)
            }
            for j in 0..<n {
                row.append(Plot(band: band, leftTop: cut(t, j), rightTop: cut(t, j + 1) - gap,
                                leftBottom: cut(b, j), rightBottom: cut(b, j + 1) - gap))
            }
        }
        return row
    }

    // The kanji tree stands at the back, left of the path.
    static let treeFoot = CGPoint(x: 56, y: edge(0, 56) + 5)
    static let treeCrown = CGPoint(x: treeFoot.x + 2, y: treeFoot.y - 66)
    /// Where a tap counts as a tap on the tree.
    static var treeArea: Path {
        var area = Path(ellipseIn: CGRect(x: treeCrown.x - 56, y: treeCrown.y - 46, width: 112, height: 92))
        area.addRect(CGRect(x: treeFoot.x - 14, y: treeCrown.y, width: 28, height: 70))
        return area
    }
}

/// One bed's place on the hill: a patch between two band edges.
struct Plot {
    let band: Int
    let leftTop, rightTop, leftBottom, rightBottom: CGFloat

    var depth: Double { Hillside.depth(band) }

    /// A point in the bed: `u` from left to right, `v` from the front edge up to the back.
    func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        let s = smooth(v), d = CGFloat(depth)
        let x = lerp(lerp(leftBottom, leftTop, s), lerp(rightBottom, rightTop, s), u)
        let front = Hillside.edge(band + 1, x) - (5 + d * 4), back = Hillside.edge(band, x) + (6 + d * 5)
        return CGPoint(x: x, y: lerp(front, back, v))
    }

    /// The bed from its front edge up to `v`, moved down by `drop`.
    func outline(drop: CGFloat = 0, upTo v: CGFloat = 1) -> Path {
        var corners: [CGPoint] = []
        for k in 0...12 { corners.append(point(CGFloat(k) / 12, 0)) }
        for k in 1...6 { corners.append(point(1, CGFloat(k) / 6 * v)) }
        for k in 1...12 { corners.append(point(1 - CGFloat(k) / 12, v)) }
        for k in 1..<6 { corners.append(point(0, (1 - CGFloat(k) / 6) * v)) }
        var path = Path()
        path.addLines(corners.map { CGPoint(x: $0.x, y: $0.y + drop) })
        path.closeSubpath()
        return path
    }
}

/// Fits the hillside to the screen: as wide as the screen, standing on its bottom edge.
/// A taller screen gets more sky, a shorter one less.
struct GardenFit {
    let scale: CGFloat
    /// The extra sky above the picture, in the hillside's own units.
    let lift: CGFloat

    init(_ size: CGSize) {
        scale = max(size.width, 1) / Hillside.width
        lift = size.height / scale - Hillside.height - Hillside.raised
    }

    func apply(to ctx: inout GraphicsContext) {
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: lift)
    }

    func onHill(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x / scale, y: p.y / scale - lift) }

    func onScreen(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scale, y: (p.y + lift) * scale) }
}

// MARK: What grows

/// The garden as it stands today: one plant for every started word, by its further side.
struct Garden {
    struct Plant {
        let base: CGPoint
        let size: CGFloat
        /// 0 seed … 5 full bloom, as in `ProgressStore.levelNames`.
        let level: Int
        /// Where the plant is in the wind's wave.
        let phase: Double
        /// How its petals are turned.
        let turn: Double
    }

    struct Bed: Identifiable {
        let list: WordList
        let plot: Plot
        var planted = 0
        var flowering = 0
        /// How far up the plot the soil reaches: only the rows that have been started. 0 is untouched meadow.
        var soil: CGFloat = 0
        /// The height `v` of each row in the plot.
        var rows: [CGFloat] = []
        /// The ground that has turned green under grown plants.
        var cover: [CGRect] = []
        var seeds: [Plant] = []
        /// Everything past a seed, back row first.
        var plants: [Plant] = []

        var id: String { list.id }
    }

    struct Blossom {
        let centre: CGPoint
        let level: Int
    }

    /// The beds of each band, back to front.
    private(set) var bands: [[Bed]] = Array(repeating: [], count: Hillside.tops.count)
    private(set) var kanji: WordList?
    private(set) var blossoms: [Blossom] = []
    private(set) var kanjiFlowering = 0
    /// Words in the beds that have been started, and those of them at flower or full bloom.
    private(set) var planted = 0
    private(set) var flowering = 0

    static let flowerLevel = 4

    var beds: [Bed] { bands.flatMap { $0 } }

    init(n5: [WordList], more: [WordList], kanji: WordList?, level: (String) -> Int?) {
        // The first lists get the beds at the front. The extra topic lists follow behind the N5 lists.
        let back = Hillside.extraBands
        let parts = [
            (n5, stride(from: Hillside.tops.count - 1, through: back, by: -1)),
            (more, stride(from: back - 1, through: 0, by: -1)),
        ]
        var seen = Set<String>()
        for (lists, bandsOfPart) in parts {
            var next = 0
            for band in bandsOfPart {
                for (j, plot) in Hillside.plots[band].enumerated() where next < lists.count {
                    bands[band].append(Self.bed(lists[next], plot, j, level))
                    next += 1
                }
            }
            for id in lists.prefix(next).flatMap(\.words) where seen.insert(id).inserted {
                guard let lv = level(id) else { continue }
                planted += 1
                if lv >= Self.flowerLevel { flowering += 1 }
            }
        }

        // One blossom for each kanji, spread over the crown in an order that looks grown, not filled in.
        self.kanji = kanji
        guard let kanji else { return }
        let count = kanji.words.count
        let spots = Array(0..<count).sorted { scatter($0, 17) < scatter($1, 17) }
        for (i, id) in kanji.words.enumerated() {
            guard let lv = level(id).map({ min(max($0, 0), 5) }) else { continue }
            let spot = Double(spots[i])
            let r = 46 * sqrt((spot + 0.5) / Double(count)), a = spot * 2.39996
            let crown = Hillside.treeCrown
            blossoms.append(Blossom(centre: CGPoint(x: crown.x + cos(a) * r * 1.12, y: crown.y + sin(a) * r * 0.84), level: lv))
            if lv >= Self.flowerLevel { kanjiFlowering += 1 }
        }
    }

    private static func bed(_ list: WordList, _ plot: Plot, _ j: Int, _ level: (String) -> Int?) -> Bed {
        var bed = Bed(list: list, plot: plot)
        let n = list.words.count, d = CGFloat(plot.depth)
        // Rows of about ten. A short list still gets three rows, so its plants fill the bed instead of
        // standing in two thin lines.
        let rowCount = n <= 6 ? 1 : max(3, (n + 9) / 10)
        func rowV(_ r: Int) -> CGFloat { rowCount == 1 ? 0.4 : lerp(0.07, 0.86, CGFloat(r) / CGFloat(rowCount - 1)) }
        bed.rows = (0..<rowCount).map(rowV)

        // The words are spread evenly over the rows, so a finished bed has no empty corner.
        var slots: [(row: Int, column: Int, of: Int)] = []
        for r in 0..<rowCount {
            let inRow = n / rowCount + (r < n % rowCount ? 1 : 0)
            for c in 0..<inRow { slots.append((r, c, inRow)) }
        }

        let levels = list.words.map { level($0).map { min(max($0, 0), 5) } }
        if let last = levels.lastIndex(where: { $0 != nil }) {
            let r = slots[last].row
            bed.soil = r == rowCount - 1 ? 1 : min(1, rowV(r) + 0.79 / CGFloat(rowCount - 1) * 0.5 + 0.02)
        }

        for k in stride(from: n - 1, through: 0, by: -1) {
            guard let lv = levels[k] else { continue }
            bed.planted += 1
            if lv >= flowerLevel { bed.flowering += 1 }
            let slot = slots[k], v = rowV(slot.row)
            // The front row leaves the corner free where the bed's marker stands.
            let corner: CGFloat = slot.row == 0 && rowCount > 1 ? 0.07 : 0
            let middle = corner + (1 - corner) * (CGFloat(slot.column) + 0.5) / CGFloat(slot.of)

            if lv >= 1 {
                // The ground turns green under a plant as it grows: a tuft under a sprout, the whole spot from a bud on.
                let p = plot.point(middle, v)
                let across = plot.point(1, v).x - plot.point(0, v).x
                let rowHeight = rowCount > 1 ? abs(plot.point(middle, rowV(1)).y - plot.point(middle, rowV(0)).y) : across / 10
                let grown: CGFloat = [0, 0.45, 0.72, 1.0, 1.12, 1.2][lv]
                let w = across / CGFloat(slot.of) * 1.5 * grown
                let h = lv >= 3 ? rowHeight * 1.34 * grown : min(rowHeight * 1.34 * grown, w * 0.8)
                bed.cover.append(CGRect(x: p.x - w / 2, y: p.y - h * (lv >= 3 ? 0.66 : 0.55), width: w, height: h))
            }

            var base = plot.point(middle + (scatter(k, plot.band * 10 + j) - 0.5) * 0.035, v)
            base.y += (scatter(k + 99, j) - 0.5) * 2.2
            let plant = Plant(
                base: base,
                size: lerp(7.2, 17, d) * lerp(1, 0.86, v) * (0.92 + scatter(k, 3) * 0.16),
                level: lv,
                phase: Double(base.x) * 0.012 + Double(base.y) * 0.007,
                turn: Double(scatter(k + j * 100, 7)) * 72 * .pi / 180
            )
            if lv == 0 { bed.seeds.append(plant) } else { bed.plants.append(plant) }
        }
        return bed
    }
}

// MARK: Drawing

/// The sky with the sun or the moon, behind everything. It follows the greeting.
struct GardenSky: View {
    let part: Daypart
    /// The dark look: night, whatever the time.
    var night = false

    private var colors: [Color] {
        let horizon = Color(hex: 0xFCF2DF)
        if night { return [Color(hex: 0x0B0D26), Color(hex: 0x2A2470), Color(hex: 0x7A4FA8)] }
        return switch part {
        case .morning: [Color(hex: 0xFFD6A3), Color(hex: 0xFFECCB), horizon]
        case .day: [Color(hex: 0xA6D2F6), Color(hex: 0xD6EAFA), horizon]
        case .evening: [Color(hex: 0xB7A8F0), Color(hex: 0xF6D5E3), horizon]
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let fit = GardenFit(size)
            fit.apply(to: &ctx)
            let top = min(0, -fit.lift) - 2
            ctx.fill(
                Path(CGRect(x: 0, y: top, width: Hillside.width, height: 340 - top)),
                with: .linearGradient(
                    Gradient(colors: colors),
                    startPoint: CGPoint(x: 0, y: Hillside.raised), endPoint: CGPoint(x: 0, y: 290)
                )
            )
            if night { return Self.drawNight(ctx, top: top) }
            if part == .evening {
                for (x, y, r) in [(236.0, 176.0, 4.2), (190, 200, 3.0), (368, 196, 3.4)] {
                    ctx.fill(Self.star(at: CGPoint(x: x, y: y), radius: r), with: .color(.white.opacity(0.9)))
                }
            }
            // In the morning the sun is only just over the hills.
            let sun = CGPoint(x: 300, y: part == .morning ? 214 : 190)
            ctx.fill(
                Path(ellipseIn: CGRect(x: sun.x - 80, y: sun.y - 80, width: 160, height: 160)),
                with: .radialGradient(
                    Gradient(colors: part == .evening ? [.white.opacity(0.4), .white.opacity(0)] : [Color(hex: 0xFFE9A8, opacity: 0.75), Color(hex: 0xFFE9A8, opacity: 0)]),
                    center: sun, startRadius: 20, endRadius: 80
                )
            )
            ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 27, y: sun.y - 27, width: 54, height: 54)), with: .color(Color(hex: part == .evening ? 0xFFF6D6 : 0xFFD65C)))
        }
        .accessibilityHidden(true)
    }

    /// Stars over the whole sky, a shooting star, and a big moon with its light around it.
    private static func drawNight(_ ctx: GraphicsContext, top: CGFloat) {
        for k in 0..<70 {
            let p = CGPoint(x: scatter(k, 61) * Hillside.width, y: lerp(top + 6, 226, scatter(k, 62)))
            let r = 0.5 + scatter(k, 63) * 0.9
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.35 + 0.55 * Double(scatter(k, 64)))))
        }
        for (x, y, r) in [(212.0, 88.0, 4.6), (246, 150, 3.4), (150, 128, 3.0), (376, 92, 3.8), (196, 196, 3.0)] {
            ctx.fill(star(at: CGPoint(x: x, y: y), radius: r), with: .color(.white.opacity(0.95)))
        }
        var trail = Path()
        trail.move(to: CGPoint(x: 176, y: 158))
        trail.addLine(to: CGPoint(x: 222, y: 138))
        ctx.stroke(trail, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.9)]), startPoint: CGPoint(x: 176, y: 158), endPoint: CGPoint(x: 222, y: 138)),
                   style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        let moon = CGPoint(x: 292, y: 166)
        func disc(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        ctx.fill(disc(moon, 120), with: .radialGradient(Gradient(colors: [Color(hex: 0xC9B8FF, opacity: 0.55), Color(hex: 0xC9B8FF, opacity: 0)]), center: moon, startRadius: 26, endRadius: 120))
        ctx.fill(disc(moon, 30), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFFBEA), Color(hex: 0xFFE9B0)]), center: CGPoint(x: moon.x - 8, y: moon.y - 8), startRadius: 0, endRadius: 46))
        for (x, y, r) in [(-11.0, -7.0, 5.4), (9, 5, 7.0), (-5, 13, 3.6), (11, -13, 3.0)] {
            ctx.fill(disc(CGPoint(x: moon.x + x, y: moon.y + y), r), with: .color(Color(hex: 0xE9CF94, opacity: 0.45)))
        }
    }

    private static func star(at p: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        let tips = [CGPoint(x: p.x, y: p.y - r), CGPoint(x: p.x + r, y: p.y), CGPoint(x: p.x, y: p.y + r), CGPoint(x: p.x - r, y: p.y)]
        path.move(to: tips[3])
        for tip in tips { path.addQuadCurve(to: tip, control: p) }
        return path
    }
}

/// Three clouds drifting across the sky, behind the hills and the tree.
struct GardenClouds: View {
    /// Seconds since the garden was opened.
    let time: Double
    var night = false

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            let span = Double(Hillside.width) + 110
            for (x, y, scale, speed) in [(150.0, 184.0, 0.8, 2.0), (30, 204, 0.5, 1.3), (330, 178, 0.55, 0.9)] {
                let left = (x + 90 + speed * time).truncatingRemainder(dividingBy: span) - 90
                ctx.fill(Self.cloud(CGFloat(left), CGFloat(y), CGFloat(scale)), with: .color(night ? Color(hex: 0x8C7BD0, opacity: 0.35) : .white.opacity(0.92)))
            }
        }
        .accessibilityHidden(true)
    }

    private static func cloud(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> Path {
        var p = Path()
        p.addEllipse(in: CGRect(x: x, y: y, width: 34 * s, height: 22 * s))
        p.addEllipse(in: CGRect(x: x + 20 * s, y: y - 10 * s, width: 36 * s, height: 30 * s))
        p.addEllipse(in: CGRect(x: x + 44 * s, y: y - 2 * s, width: 32 * s, height: 24 * s))
        p.addRoundedRect(in: CGRect(x: x + 6 * s, y: y + 8 * s, width: 62 * s, height: 14 * s), cornerSize: CGSize(width: 7 * s, height: 7 * s))
        return p
    }
}

/// Everything that holds still: the hill, the path, the beds with their soil and green ground, the seeds
/// and the kanji tree. Drawn again only when progress changes.
struct GardenGround: View {
    let garden: Garden

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            Self.farHills(ctx)
            for band in 0..<Hillside.tops.count {
                Self.hill(ctx, band)
                if band == 0 { Self.tree(ctx, garden) }
                Self.path(ctx, band)
                for bed in garden.bands[band] { Self.ground(ctx, bed) }
            }
            Self.front(ctx)
        }
        .accessibilityHidden(true)
    }

    private static let width = Hillside.width
    private static let height = Hillside.height
    private static let bottom = Hillside.height + Hillside.raised

    /// Everything from a wavy upper edge down to the bottom of the picture.
    private static func land(below edge: (CGFloat) -> CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: bottom))
        for x in stride(from: CGFloat(0), through: width, by: 6) { p.addLine(to: CGPoint(x: x, y: edge(x))) }
        p.addLine(to: CGPoint(x: width, y: edge(width)))
        p.addLine(to: CGPoint(x: width, y: bottom))
        p.closeSubpath()
        return p
    }

    private static func farHills(_ ctx: GraphicsContext) {
        for (base, amp, shift, colour) in [(CGFloat(222), CGFloat(13), CGFloat(0.5), UInt32(0xC5E0E0)), (238, 9, 2.4, 0xB4DAC8)] {
            ctx.fill(land { base + amp * sin($0 / width * .pi * 1.7 + shift) }, with: .color(Color(hex: colour)))
        }
    }

    private static func hill(_ ctx: GraphicsContext, _ band: Int) {
        let d = Hillside.depth(band), top = Hillside.tops[band]
        ctx.fill(
            land { Hillside.edge(band, $0) },
            with: .linearGradient(
                Gradient(colors: [blend(0xCBE8B8, 0xA2D98E, d), blend(0xB4DCA2, 0x86C877, d)]),
                startPoint: CGPoint(x: 0, y: top - 10), endPoint: CGPoint(x: 0, y: top + 110)
            )
        )
    }

    private static func path(_ ctx: GraphicsContext, _ band: Int) {
        var left: [CGPoint] = [], right: [CGPoint] = []
        for k in 0...10 {
            let v = CGFloat(k) / 10, s = smooth(v)
            let x = lerp(Hillside.pathX(band + 1), Hillside.pathX(band), s)
            let w = lerp(Hillside.pathWidth(band + 1), Hillside.pathWidth(band), s)
            // Each piece starts a little above its band's edge and ends a little below the next one,
            // so no grass shows through where two pieces meet on a slope.
            let y = lerp(Hillside.edge(band + 1, x) + 2, Hillside.edge(band, x) - (band == 0 ? 0 : 4), v)
            left.append(CGPoint(x: x - w / 2, y: y))
            right.append(CGPoint(x: x + w / 2, y: y))
        }
        var p = Path()
        p.addLines(left + right.reversed())
        p.closeSubpath()
        ctx.fill(p, with: .color(blend(0xF7ECD3, 0xF1DFBB, Hillside.depth(band))))
    }

    private static func ground(_ ctx: GraphicsContext, _ bed: Garden.Bed) {
        let plot = bed.plot, d = plot.depth
        let edge = StrokeStyle(lineWidth: lerp(5, 9, CGFloat(d)), lineJoin: .round)

        // A plot nobody has touched is meadow. Soil shows only for the rows that have been started.
        let meadow = blend(0xD2ECC1, 0xAFDE9A, d)
        ctx.fill(plot.outline(), with: .color(meadow))
        ctx.stroke(plot.outline(), with: .color(meadow), style: edge)
        if bed.soil > 0 {
            let side = plot.outline(drop: 1.2 + CGFloat(d) * 1.3, upTo: bed.soil), top = plot.outline(upTo: bed.soil)
            let under = blend(0xD6BD9A, 0xC3A27A, d), soil = blend(0xEBDCC6, 0xDEC7A6, d)
            ctx.fill(side, with: .color(under))
            ctx.stroke(side, with: .color(under), style: edge)
            ctx.fill(top, with: .color(soil))
            ctx.stroke(top, with: .color(soil), style: edge)
        }

        var green = Path()
        for spot in bed.cover { green.addEllipse(in: spot) }
        ctx.fill(green, with: .color(blend(0xB4E09E, 0x8ED07D, d)))

        let furrow = blend(0xC2A27C, 0xAE8A5F, d).opacity(0.16)
        for v in bed.rows where v < bed.soil {
            var line = Path()
            line.addLines((0...10).map { plot.point(lerp(0.03, 0.97, CGFloat($0) / 10), v) })
            ctx.stroke(line, with: .color(furrow), lineWidth: 0.7 + CGFloat(d) * 0.5)
        }

        var seeds = Path()
        for seed in bed.seeds {
            let s = seed.size
            seeds.addEllipse(in: CGRect(x: seed.base.x - s * 0.2, y: seed.base.y - s * 0.13, width: s * 0.4, height: s * 0.2))
        }
        ctx.fill(seeds, with: .color(blend(0xBE9467, 0xA97E50, d)))
    }

    /// The kanji list as a cherry tree: bare at first, one blossom for every kanji started.
    private static func tree(_ ctx: GraphicsContext, _ garden: Garden) {
        guard garden.kanji != nil else { return }
        let foot = Hillside.treeFoot, crown = Hillside.treeCrown
        let bark = Color(hex: 0x8A6248)
        var trunk = Path()
        trunk.move(to: CGPoint(x: foot.x - 4.5, y: foot.y))
        trunk.addQuadCurve(to: CGPoint(x: foot.x - 1.5, y: foot.y - 40), control: CGPoint(x: foot.x - 1, y: foot.y - 18))
        trunk.addLine(to: CGPoint(x: foot.x + 2.5, y: foot.y - 40))
        trunk.addQuadCurve(to: CGPoint(x: foot.x + 4.5, y: foot.y), control: CGPoint(x: foot.x + 2, y: foot.y - 18))
        trunk.closeSubpath()
        ctx.fill(trunk, with: .color(bark))
        for (dx, dy) in [(-40.0, -4.0), (-26, -30), (4, -36), (30, -24), (42, -2), (-10, -16), (16, -10), (-34, 14), (36, 16)] {
            var branch = Path()
            branch.move(to: CGPoint(x: foot.x, y: foot.y - 36))
            branch.addQuadCurve(
                to: CGPoint(x: crown.x + dx, y: crown.y + dy),
                control: CGPoint(x: foot.x + dx * 0.25, y: crown.y + dy * 0.2 + 12)
            )
            ctx.stroke(branch, with: .color(bark), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        let sizes: [CGFloat] = [1.6, 2.6, 3.0, 3.4, 3.9, 4.3]
        let pinks: [UInt32] = [0xD98AA3, 0xFBD3DF, 0xFBC4D4, 0xF9AEC5, 0xF58FB0, 0xF0709A]
        for b in garden.blossoms {
            let r = sizes[b.level]
            ctx.fill(Path(ellipseIn: CGRect(x: b.centre.x - r, y: b.centre.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: pinks[b.level])))
            if b.level >= Garden.flowerLevel {
                ctx.fill(Path(ellipseIn: CGRect(x: b.centre.x - 1, y: b.centre.y - 1, width: 2, height: 2)), with: .color(.white.opacity(0.9)))
            }
        }
    }

    /// The grass at the very front, with the path running out of the picture.
    private static func front(_ ctx: GraphicsContext) {
        let last = Hillside.tops.count
        ctx.fill(
            land { Hillside.edge(last, $0) },
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x86C877), Color(hex: 0x6CB562)]),
                startPoint: CGPoint(x: 0, y: 770), endPoint: CGPoint(x: 0, y: height)
            )
        )
        let x = Hillside.pathX(last), y = Hillside.edge(last, x) - 1
        var lane = Path()
        lane.addLines([CGPoint(x: x - 15, y: y), CGPoint(x: x + 15, y: y), CGPoint(x: x + 45, y: bottom), CGPoint(x: x - 45, y: bottom)])
        lane.closeSubpath()
        ctx.fill(lane, with: .color(Color(hex: 0xF1DFBB)))

        var blades = Path()
        for k in 0..<46 {
            let bx = scatter(k, 51) * width, by = Hillside.edge(last, bx) + 6 + scatter(k, 52) * 88
            if abs(bx - x) < 40 { continue }
            for lean in [-0.5, 0.0, 0.5] {
                blades.move(to: CGPoint(x: bx, y: by))
                blades.addLine(to: CGPoint(x: bx + CGFloat(lean) * 5, y: by - 7 - scatter(k, 5) * 3))
            }
        }
        ctx.stroke(blades, with: .color(Color(hex: 0x58A552)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
    }
}

/// The plants, swaying, and the butterflies. This is the layer that is drawn for every frame, so each
/// band's stems, leaves and flowers go into a few large paths instead of thousands of small ones.
struct GardenPlants: View {
    let garden: Garden
    /// Seconds since the garden was opened.
    let time: Double
    /// The butterflies sleep in the evening.
    var butterflies = true
    var night = false

    /// How tall a plant stands at each level, as a share of its size.
    private static let heights: [CGFloat] = [0, 0.34, 0.56, 0.78, 0.92, 1.04]
    /// Seconds for the wind to pass once.
    private static let gust = 3.6

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            for (band, beds) in garden.bands.enumerated() { Self.draw(ctx, beds, band, time, night) }
            if butterflies, garden.flowering > 60 { Self.butterflies(ctx, time) }
        }
        .accessibilityHidden(true)
    }

    private static func draw(_ ctx: GraphicsContext, _ beds: [Garden.Bed], _ band: Int, _ time: Double, _ night: Bool) {
        let d = Hillside.depth(band)
        var stems = Path(), leaves = Path(), yellow = Path(), orange = Path()
        var heads: [(bud: Path, flower: Path, bloom: Path, hex: UInt32)] = []

        for bed in beds {
            let hex = flowerHex(bed.list.color)
            var bud = Path(), flower = Path(), bloom = Path()
            for plant in bed.plants {
                let s = plant.size
                let sway = (plant.level >= 3 ? 5.0 : 3.0) * sin((time / gust + plant.phase) * 2 * .pi) * .pi / 180
                let dx = CGFloat(sin(sway)), dy = CGFloat(-cos(sway))
                let tall = s * heights[plant.level]
                let tip = CGPoint(x: plant.base.x + dx * tall, y: plant.base.y + dy * tall)
                stems.move(to: plant.base)
                stems.addLine(to: tip)

                // Two leaves: at the top of a sprout, lower down on everything taller.
                let length = s * (plant.level == 1 ? 0.22 : 0.32)
                let up = tall * (plant.level == 1 ? 0.92 : 0.4)
                let joint = CGAffineTransform(translationX: plant.base.x + dx * up, y: plant.base.y + dy * up)
                for side in [-1.0, 1.0] {
                    leaves.addEllipse(
                        in: CGRect(x: side > 0 ? 0 : -length, y: -length * 0.26, width: length, height: length * 0.52),
                        transform: joint.rotated(by: sway - side * 34 * .pi / 180)
                    )
                }

                if plant.level == 3 {
                    let r = s * 0.11
                    bud.addEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2.3))
                } else if plant.level >= 4 {
                    let full = plant.level == 5
                    let r = s * (full ? 0.15 : 0.115), reach = s * (full ? 0.17 : 0.125)
                    for k in 0..<5 {
                        let a = plant.turn + sway + Double(k) * 72 * .pi / 180
                        let petal = CGRect(x: tip.x + CGFloat(cos(a)) * reach - r, y: tip.y + CGFloat(sin(a)) * reach - r, width: r * 2, height: r * 2)
                        if full { bloom.addEllipse(in: petal) } else { flower.addEllipse(in: petal) }
                    }
                    let c = s * 0.08
                    let centre = CGRect(x: tip.x - c, y: tip.y - c, width: c * 2, height: c * 2)
                    // A yellow flower gets an orange middle, so it still shows.
                    if hex == 0xFFC21A { orange.addEllipse(in: centre) } else { yellow.addEllipse(in: centre) }
                }
            }
            heads.append((bud, flower, bloom, hex))
        }

        let stemWidth = max(0.7, lerp(7.2, 17, CGFloat(d)) * 0.93 * 0.09)
        ctx.stroke(stems, with: .color(night ? blend(0x2C6B78, 0x2F8A7C, d) : blend(0x62B06E, 0x3F9455, d)), style: StrokeStyle(lineWidth: stemWidth, lineCap: .round))
        ctx.fill(leaves, with: .color(night ? blend(0x337B84, 0x3BA08C, d) : blend(0x7CC784, 0x4DAE64, d)))
        // Flowers further up the hill are a little paler.
        let haze = night ? 0 : (1 - d) * 0.16
        for head in heads {
            ctx.fill(head.bud, with: .color(blend(head.hex, 0xFFFFFF, 0.2 + haze)))
            ctx.fill(head.flower, with: .color(blend(head.hex, 0xFFFFFF, 0.3 + haze)))
            ctx.fill(head.bloom, with: .color(blend(head.hex, 0xFFFFFF, haze)))
        }
        ctx.fill(yellow, with: .color(Color(hex: 0xFFD23F)))
        ctx.fill(orange, with: .color(Color(hex: 0xE8702A)))
    }

    /// A few butterflies, once the garden has enough flowers for them.
    private static func butterflies(_ ctx: GraphicsContext, _ time: Double) {
        let homes: [(CGPoint, UInt32)] = [
            (CGPoint(x: 112, y: 668), 0xFFFFFF), (CGPoint(x: 318, y: 592), 0xFFE27A), (CGPoint(x: 78, y: 500), 0xFFFFFF),
            (CGPoint(x: 262, y: 430), 0xFFD0DE), (CGPoint(x: 344, y: 706), 0xFFFFFF),
        ]
        for (k, home) in homes.enumerated() {
            let n = Double(k)
            var c = ctx
            c.translateBy(
                x: home.0.x + 16 * sin(time * 0.21 + n * 1.7) + 5 * sin(time * 0.83 + n),
                y: home.0.y + 8 * sin(time * 0.29 + n * 2.3) + 3 * sin(time * 1.9 + n * 0.7)
            )
            let open = 0.35 + 0.65 * abs(cos(time * 2 * .pi * 2.2 + n))
            for side in [-1.0, 1.0] {
                var wing = c
                wing.rotate(by: .degrees(side * 24))
                wing.scaleBy(x: open, y: 1)
                wing.fill(Path(ellipseIn: CGRect(x: side > 0 ? 0 : -6, y: -4, width: 6, height: 7.5)), with: .color(Color(hex: home.1)))
            }
            c.fill(Path(ellipseIn: CGRect(x: -0.7, y: -3, width: 1.4, height: 6)), with: .color(Color(hex: 0x5B4A3A)))
        }
    }
}

/// The light of the flowers at night: a soft glow under every one that is open, and the kanji tree in bloom.
/// It holds still, so the blur is worked out only once.
struct GardenGlow: View {
    let garden: Garden

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            for bed in garden.beds {
                var light = Path()
                for plant in bed.plants where plant.level >= 3 {
                    let r = plant.size * (plant.level == 5 ? 0.62 : 0.46), y = plant.base.y - plant.size * 0.9
                    light.addEllipse(in: CGRect(x: plant.base.x - r, y: y - r, width: r * 2, height: r * 2))
                }
                ctx.fill(light, with: .color(Color(hex: flowerHex(bed.list.color), opacity: 0.6)))
            }
            for b in garden.blossoms {
                ctx.fill(Path(ellipseIn: CGRect(x: b.centre.x - 5, y: b.centre.y - 5, width: 10, height: 10)), with: .color(Color(hex: 0xFF8FC0, opacity: 0.7)))
            }
        }
        .blur(radius: 6)
        .blendMode(.plusLighter)
        .accessibilityHidden(true)
    }
}

/// Fireflies over the beds at night, each on a slow round of its own, brighter and darker in turn.
struct Fireflies: View {
    let time: Double

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            for k in 0..<26 {
                let n = Double(k), far = scatter(k, 71)
                let p = CGPoint(
                    x: 14 + scatter(k, 72) * (Hillside.width - 28) + 18 * sin(time * 0.17 + n * 1.3) + 6 * sin(time * 0.5 + n),
                    y: lerp(720, 300, far) + 12 * sin(time * 0.23 + n * 2.1)
                )
                let light = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(time * 1.1 + n * 1.9), 2)
                let r = lerp(9, 5, far)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF3A0, opacity: light), Color(hex: 0xFFE066, opacity: light * 0.35), Color(hex: 0xFFE066, opacity: 0)]),
                                               center: p, startRadius: 0, endRadius: r))
            }
        }
        .blendMode(.plusLighter)
        .accessibilityHidden(true)
    }
}

/// The onigiri at its place on the path, with a paper lantern at night. It follows the path when it moves.
struct Walker: View, Animatable {
    /// How far the day is, 0 to 1.
    var share: Double
    let fit: GardenFit
    var night = false

    nonisolated var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        let (at, size) = Hillside.walk(share)
        let s = size * fit.scale
        Onigiri(size: s)
            .background {
                if night {
                    RadialGradient(colors: [Color(hex: 0xFFB84D, opacity: 0.6), .clear], center: .center, startRadius: 0, endRadius: s * 1.5)
                        .frame(width: s * 3, height: s * 3)
                        .offset(x: s * 0.45, y: s * 0.1)
                        .blendMode(.plusLighter)
                }
            }
            .overlay(alignment: .trailing) {
                if night { Lantern().frame(width: s * 0.42, height: s * 0.72).offset(x: s * 0.34, y: s * 0.06) }
            }
            .position(fit.onScreen(at))
    }
}

/// A round paper lantern on a short stick.
private struct Lantern: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 42, y: size.height / 72)
            let wood = StrokeStyle(lineWidth: 3.2, lineCap: .round)
            var stick = Path()
            stick.move(to: CGPoint(x: -4, y: 34))
            stick.addLine(to: CGPoint(x: 21, y: 6))
            stick.addLine(to: CGPoint(x: 21, y: 20))
            ctx.stroke(stick, with: .color(Color(hex: 0x6B4A2E)), style: wood)
            let paper = Path(ellipseIn: CGRect(x: 5, y: 22, width: 32, height: 38))
            ctx.fill(paper, with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF2B8), Color(hex: 0xFF9A3D)]), center: CGPoint(x: 21, y: 42), startRadius: 2, endRadius: 24))
            for y in [34.0, 41, 48] {
                var rib = Path()
                rib.move(to: CGPoint(x: 7, y: y))
                rib.addQuadCurve(to: CGPoint(x: 35, y: y), control: CGPoint(x: 21, y: y + 4))
                ctx.stroke(rib, with: .color(Color(hex: 0xC8591B, opacity: 0.5)), lineWidth: 1.4)
            }
            for y in [19.0, 58] { ctx.fill(Path(roundedRect: CGRect(x: 13, y: y, width: 16, height: 5), cornerRadius: 2), with: .color(Color(hex: 0x3A2A22))) }
        }
        .accessibilityHidden(true)
    }
}

/// Each bed's marker with the picture of its list, and a line around the bed or tree that was tapped.
struct GardenMarkers: View {
    let garden: Garden
    let selected: String?

    var body: some View {
        Canvas { ctx, size in
            GardenFit(size).apply(to: &ctx)
            let line = StrokeStyle(lineWidth: 2.4, lineJoin: .round)
            for bed in garden.beds {
                let d = CGFloat(bed.plot.depth)
                if bed.id == selected {
                    // Just outside the bed's rounded edge.
                    let shape = bed.plot.outline()
                    let around = shape.union(shape.strokedPath(StrokeStyle(lineWidth: lerp(9, 13, d), lineJoin: .round)))
                    ctx.stroke(around, with: .color(.white), style: line)
                }
                let foot = bed.plot.point(0.02, 0), r = lerp(5.2, 8.4, d)
                var stake = Path()
                stake.move(to: CGPoint(x: foot.x, y: foot.y + 3))
                stake.addLine(to: CGPoint(x: foot.x, y: foot.y - r))
                ctx.stroke(stake, with: .color(Color(hex: 0x9A7650)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: foot.x - r, y: foot.y - r * 2.4, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.96)))
                ctx.draw(Text(Image(systemName: bed.list.symbol)).font(.system(size: r * 0.95, weight: .bold)).foregroundStyle(bed.list.palette.deep),
                         at: CGPoint(x: foot.x, y: foot.y - r * 1.4))
            }
            if let kanji = garden.kanji, kanji.id == selected {
                let crown = Hillside.treeCrown
                ctx.stroke(Path(ellipseIn: CGRect(x: crown.x - 54, y: crown.y - 44, width: 108, height: 88)), with: .color(.white), style: line)
            }
        }
        .accessibilityHidden(true)
    }
}
