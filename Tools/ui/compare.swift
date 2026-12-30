// Says which pages look different in two runs of ScreenTests, and puts those side by side on one sheet.
//
//   compare <pictures before> <pictures now> <sheet.png>
//
// Tools/ui.sh compare builds and runs it. Nothing moves in these pictures (Kotoba/Design/Still.swift), so two runs of the
// same app give the same ones, but for the clock and the bar at the bottom of the screen.
import AppKit

let arguments = CommandLine.arguments
let (before, now, sheet) = (URL(fileURLWithPath: arguments[1]), URL(fileURLWithPath: arguments[2]), URL(fileURLWithPath: arguments[3]))
/// The part of the height that is compared: not the clock, not the bar at the bottom.
let compared = 0.07...0.98
/// From run to run some pixels come out one or two steps (of 255) lighter or darker, most of them under glass: up to 900 were
/// seen. Three thousand are a thousandth of a page.
let step = 2, few = 3000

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

func isDifferent(_ a: Picture, _ b: Picture) -> Bool {
    let width = a.image.width, height = a.image.height
    guard width == b.image.width, height == b.image.height else { return true }
    let rows = Int(Double(height) * compared.lowerBound)..<Int(Double(height) * compared.upperBound)
    var faint = 0
    return a.pixels.withUnsafeBufferPointer { a in
        b.pixels.withUnsafeBufferPointer { b in
            for pixel in rows.lowerBound * width..<rows.upperBound * width {
                let most = (0..<3).reduce(0) { max($0, abs(Int(a[pixel * 4 + $1]) - Int(b[pixel * 4 + $1]))) }
                if most > step { return true }
                if most > 0 { faint += 1 }
            }
            return faint > few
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
    guard isDifferent(a, b) else { continue }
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
