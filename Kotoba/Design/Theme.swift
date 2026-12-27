import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Warm cream paper, one purple, yellow for the rare highlight.
enum Theme {
    static let ink = Color(hex: 0x2B2440)
    static let ink2 = Color(hex: 0x6E6680)
    static let ink3 = Color(hex: 0x756D87)
    static let cream = Color(hex: 0xFFF8EE)
    static let line = Color(hex: 0xF0E6DA)
    static let badge = Color(hex: 0xF6F0E8)

    static let ube = Color(hex: 0x6C4CE0)
    static let ubeDeep = Color(hex: 0x4A2FB8)
    static let ubeTint = Color(hex: 0xEFEAFF)

    static let sun = Color(hex: 0xFFC23D)
    static let sunInk = Color(hex: 0x4A2F00)

    static let knew = Color(hex: 0x23824A)
    static let missed = Color(hex: 0xC2410C)
}

/// One colour family per list: a soft tint for backgrounds, a deep tone for text, a fill for small accents.
struct Palette: Hashable {
    let tint: Color
    let deep: Color
    let fill: Color

    static let persimmon = Palette(tint: Color(hex: 0xFFE9DD), deep: Color(hex: 0xA8401A), fill: Color(hex: 0xFF7A45))
    static let matcha = Palette(tint: Color(hex: 0xE2F3E6), deep: Color(hex: 0x1E7A3F), fill: Color(hex: 0x48B26B))
    static let sky = Palette(tint: Color(hex: 0xE0EEFD), deep: Color(hex: 0x1D5FA8), fill: Color(hex: 0x4AA3F0))
    static let yuzu = Palette(tint: Color(hex: 0xFFF2CC), deep: Color(hex: 0x7A5000), fill: Color(hex: 0xF5A900))
    static let sakura = Palette(tint: Color(hex: 0xFDE6EE), deep: Color(hex: 0xA3355C), fill: Color(hex: 0xEC6A93))
    static let lavender = Palette(tint: Color(hex: 0xEEE9FE), deep: Color(hex: 0x5536C8), fill: Color(hex: 0x8B6CF0))
    static let teal = Palette(tint: Color(hex: 0xDDF3F1), deep: Color(hex: 0x16706A), fill: Color(hex: 0x2EAFA4))

    /// The covers in the session, where words of many lists stand together.
    static let cover = Palette(tint: Theme.ubeTint, deep: Theme.ubeDeep, fill: Theme.ube)

    static func named(_ name: String) -> Palette {
        switch name {
        case "persimmon": .persimmon
        case "matcha": .matcha
        case "sky": .sky
        case "yuzu": .yuzu
        case "sakura": .sakura
        case "teal": .teal
        default: .lavender
        }
    }
}

extension Font {
    /// SF Rounded: friendly but plain, easy to read.
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Hiragino Maru Gothic, the rounded Japanese font built into iOS.
    static func kana(_ size: CGFloat) -> Font {
        // Fixed, like the SF Rounded sizes next to it: rows have a set height.
        .custom("HiraMaruProN-W4", fixedSize: size)
    }

    // On pages without fixed rows the text follows the iPhone's text size.

    static func roundedText(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    static func kanaText(_ size: CGFloat, _ style: Font.TextStyle = .body) -> Font {
        .custom("HiraMaruProN-W4", size: size, relativeTo: style)
    }
}

extension WordList {
    var palette: Palette { Palette.named(color) }
}

extension Episode {
    var palette: Palette { Palette.named(color ?? "yuzu") }

    /// A colour for each speaker, so who is talking shows without reading the name.
    func palette(of speaker: String) -> Palette {
        let all: [Palette] = [.sakura, .sky, .matcha, .lavender]
        return all[place(of: speaker) % all.count]
    }
}
