// Says which pages look different in two runs of ScreenTests, and puts those side by side on one sheet.
//
//   compare <pictures before> <pictures now> <sheet.png>
//
// Tools/ui.sh compare builds and runs it. Two runs of the same app give the same pictures to the last pixel, but for the
// clock, the bar at the bottom of the screen, and what moves by itself.
import AppKit

let arguments = CommandLine.arguments
let (before, now, sheet) = (URL(fileURLWithPath: arguments[1]), URL(fileURLWithPath: arguments[2]), URL(fileURLWithPath: arguments[3]))
/// The part of the height that is compared: not the clock, not the bar at the bottom.
let compared = 0.07...0.98
/// From run to run a few single pixels are rounded another way, and come out one step (of 255) lighter or darker. Around the
/// button in the sky of Today some hundred do, by two steps.
let step = 2
func faint(_ page: String) -> Int { page.hasPrefix("1-today") ? 1000 : 20 }

/// Something on a page that moves by itself. There the pictures are compared in squares of nine pixels, about the size of a
/// comma. One is different when a colour in it is on average more than 16 (of 255) lighter or darker, and so many may be.
struct Moving {
    /// Where it is, as shares of the width and the height.
    let area: CGRect
    let allowed: Int
    static let square = 9, step = 16
}

func moving(_ page: String) -> Moving? {
    // Plants, clouds and fireflies: about a hundred squares at night.
    if page.hasPrefix("1-today") { return Moving(area: CGRect(x: 0, y: 0.11, width: 1, height: 0.72), allowed: 250) }
    // The onigiri blinks: eleven squares.
    if page.hasPrefix("8-listen") { return Moving(area: CGRect(x: 0.82, y: 0.08, width: 0.15, height: 0.065), allowed: 20) }
    // The waves beside what is playing: seven squares.
    if page.hasPrefix("9-topics-playing") { return Moving(area: CGRect(x: 0.87, y: 0.205, width: 0.05, height: 0.045), allowed: 20) }
    return nil
}

/// The pages of the round through the app: "2-settings-light.png". Other tests take pictures too, of what they are about.
func pages(_ folder: URL) -> Set<String> {
    Set(((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.wholeMatch(of: #/\d+-.+-(light|dark)\.png/#) != nil })
}

struct Picture {
    let image: CGImage
    let pixels: [UInt8]

    init?(_ file: URL) {
        guard let image = NSBitmapImageRep(data: (try? Data(contentsOf: file)) ?? Data())?.cgImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        (self.image, self.pixels) = (image, pixels)
    }
}

func isDifferent(_ a: Picture, _ b: Picture, _ page: String) -> Bool {
    let width = a.image.width, height = a.image.height
    guard width == b.image.width, height == b.image.height else { return true }
    let rows = Int(Double(height) * compared.lowerBound)..<Int(Double(height) * compared.upperBound)
    let moving = moving(page)
    let columns = moving.map { Int($0.area.minX * Double(width))..<Int($0.area.maxX * Double(width)) } ?? 0..<0
    let lines = moving.map { Int($0.area.minY * Double(height))..<Int($0.area.maxY * Double(height)) } ?? 0..<0
    return a.pixels.withUnsafeBufferPointer { a in
        b.pixels.withUnsafeBufferPointer { b in
            func difference(_ x: Int, _ y: Int, _ colour: Int) -> Int {
                let at = (y * width + x) * 4 + colour
                return Int(a[at]) - Int(b[at])
            }
            var few = 0
            for y in rows {
                for x in 0..<width where !(lines.contains(y) && columns.contains(x)) {
                    let most = (0..<3).reduce(0) { max($0, abs(difference(x, y, $1))) }
                    if most > step { return true }
                    if most > 0 { few += 1 }
                }
            }
            guard few <= faint(page) else { return true }
            guard let moving else { return false }
            let square = Moving.square
            var count = 0
            for top in stride(from: lines.lowerBound, to: lines.upperBound - square, by: square) {
                for left in stride(from: columns.lowerBound, to: columns.upperBound - square, by: square) {
                    let changed = (0..<3).contains { colour in
                        var sum = 0
                        for y in top..<top + square { for x in left..<left + square { sum += difference(x, y, colour) } }
                        return abs(sum) > Moving.step * square * square
                    }
                    if changed { count += 1 }
                }
            }
            return count > moving.allowed
        }
    }
}

let (old, new) = (pages(before), pages(now))
guard !old.isEmpty, !new.isEmpty else {
    print("There are no pictures to compare.")
    exit(1)
}
var changed: [(Picture, Picture)] = []
for name in old.union(new).sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
    let page = name.dropLast(4)
    guard let a = Picture(before.appendingPathComponent(name)) else { print("new      \(page)"); continue }
    guard let b = Picture(now.appendingPathComponent(name)) else { print("gone     \(page)"); continue }
    guard isDifferent(a, b, name) else { continue }
    print("changed  \(page)")
    changed.append((a, b))
}
print("\(old.intersection(new).count - changed.count) of \(old.union(new).count) pages look the same")

try? FileManager.default.removeItem(at: sheet)
guard let first = changed.first?.0.image else { exit(0) }
let width = 380, gap = 16, height = width * first.height / first.width
let pairs = 3, rows = (changed.count + pairs - 1) / pairs
let size = NSSize(width: min(changed.count, pairs) * (2 * width + 3 * gap) + gap, height: rows * (height + gap) + gap)
let drawing = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: drawing)
NSColor.gray.setFill()
NSRect(origin: .zero, size: size).fill()
for (i, pair) in changed.enumerated() {
    let left = gap + i % pairs * (2 * width + 3 * gap), bottom = Int(size.height) - (i / pairs + 1) * (height + gap)
    for (n, picture) in [pair.0, pair.1].enumerated() {
        NSGraphicsContext.current!.cgContext.draw(picture.image, in: CGRect(x: left + n * (width + gap), y: bottom, width: width, height: height))
    }
}
try drawing.representation(using: .png, properties: [:])!.write(to: sheet)
