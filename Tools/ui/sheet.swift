// Puts the pictures of a test run on one sheet for each look: light.png and dark.png.
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "png" }
for look in ["light", "dark"] {
    let pictures = files.filter { $0.lastPathComponent.hasSuffix("-\(look).png") }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        .compactMap { NSImage(contentsOf: $0)?.representations.first }
    guard let first = pictures.first else { continue }
    let columns = 5, gap = 16, width = 380
    let height = width * first.pixelsHigh / first.pixelsWide
    let rows = (pictures.count + columns - 1) / columns
    let size = NSSize(width: columns * (width + gap) + gap, height: rows * (height + gap) + gap)
    let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
    NSColor.gray.setFill()
    NSRect(origin: .zero, size: size).fill()
    for (i, picture) in pictures.enumerated() {
        picture.draw(in: NSRect(x: gap + i % columns * (width + gap), y: Int(size.height) - (i / columns + 1) * (height + gap), width: width, height: height))
    }
    try sheet.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("\(look).png"))
}
