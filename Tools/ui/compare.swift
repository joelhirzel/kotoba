// Says which pages look different in two runs of ScreenTests, and puts those side by side on one sheet.
//
//   compare <pictures before> <pictures now> <sheet.png>
//
// Tools/ui.sh compare builds and runs it. Two runs of the same app give the same pictures, but for the clock, the bar at
// the bottom of the screen, and what moves by itself.
import AppKit

let arguments = CommandLine.arguments
let (before, now, sheet) = (URL(fileURLWithPath: arguments[1]), URL(fileURLWithPath: arguments[2]), URL(fileURLWithPath: arguments[3]))
/// Pictures are compared in squares of this many pixels, about the size of a comma. One is different when a colour in it
/// is on average this much (of 255) lighter or darker.
let square = 9, step = 16
/// How many squares may be different, because something moves there: the garden comes to about a hundred at night, the
/// onigiri on Listen to eleven when it blinks, and the waves beside what is playing to seven.
func allowed(_ page: String) -> Int {
    if page.hasPrefix("1-today") { return 250 }
    return page.hasPrefix("8-listen") || page.hasPrefix("9-topics-playing") ? 20 : 0
}
/// The part of the height that is compared: not the clock, not the bar at the bottom.
let compared = 0.07...0.98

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

/// How many squares are different. All of them when the size is another one.
func difference(_ a: Picture, _ b: Picture) -> Int {
    let width = a.image.width, across = width / square, down = a.image.height / square
    guard width == b.image.width, a.image.height == b.image.height else { return across * down }
    let rows = Int(Double(down) * compared.lowerBound)..<Int(Double(down) * compared.upperBound)
    return a.pixels.withUnsafeBufferPointer { a in
        b.pixels.withUnsafeBufferPointer { b in
            func isDifferent(_ x: Int, _ y: Int) -> Bool {
                (0..<3).contains { colour in
                    var sum = 0
                    for i in 0..<square {
                        for j in 0..<square {
                            let at = ((y * square + i) * width + x * square + j) * 4 + colour
                            sum += Int(a[at]) - Int(b[at])
                        }
                    }
                    return abs(sum) > step * square * square
                }
            }
            return rows.reduce(0) { count, y in count + (0..<across).count { isDifferent($0, y) } }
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
    guard difference(a, b) > allowed(name) else { continue }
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
