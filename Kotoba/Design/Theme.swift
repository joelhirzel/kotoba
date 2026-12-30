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

extension Color {
    /// One colour for the light look and one for the dark one.
    init(_ light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

/// Light: warm paper and one purple. Dark: the garden at night, deep blue with lights in it.
enum Theme {
    /// The page behind everything (`PageBackground`), and the cards on it.
    static let page = Color(0xFFF8EE, dark: 0x0E1026)
    static let card = Color(0xFFFFFF, dark: 0x1C1F41)
    static let line = Color(0xF0E6DA, dark: 0x2E3160)

    static let ink = Color(0x2B2440, dark: 0xF3F0FF)
    static let ink2 = Color(0x6E6680, dark: 0xB6B1D6)
    static let ink3 = Color(0x756D87, dark: 0x9C97BF)

    static let ube = Color(0x6C4CE0, dark: 0xA68CFF)
    static let ubeDeep = Color(0x4A2FB8, dark: 0xCBBCFF)
    static let ubeTint = Color(0xEFEAFF, dark: 0x2E2B63)
    /// Text and symbols on a filled button, a chip or a swipe.
    static let onFill = Color(0xFFFFFF, dark: 0x14122E)

    static let sun = Color(0xFFC23D, dark: 0xFFCF5E)
    static let sunInk = Color(hex: 0x4A2F00)

    static let knew = Color(0x23824A, dark: 0x5FDD9D)
    static let missed = Color(0xC2410C, dark: 0xFF8B6A)

    /// What the garden and the marks in it are multiplied with: nothing by day, moonlight at night.
    static let overGarden = Color(0xFFFFFF, dark: 0x40588F)
    static let overMarkers = Color(0xFFFFFF, dark: 0xA9A6DC)
}

/// The page behind the cards. At night it is a sky: lighter where the moon would be.
struct PageBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.page
            if scheme == .dark {
                LinearGradient(colors: [Color(hex: 0x23205A), Color(hex: 0x0E1026)], startPoint: .top, endPoint: .center)
                RadialGradient(colors: [Color(hex: 0x6A4BD8, opacity: 0.45), .clear], center: UnitPoint(x: 0.9, y: 0), startRadius: 0, endRadius: 380)
            }
        }
        .ignoresSafeArea()
    }
}

/// Light, dark, or whatever the iPhone does.
enum Appearance: String, CaseIterable, Identifiable {
    case automatic = "Automatic", light = "Light", dark = "Dark"

    static let key = "look.appearance"
    var id: String { rawValue }

    var scheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// One colour family per list: a soft tint for backgrounds, a deep tone for text, a fill for small accents.
struct Palette: Hashable {
    let tint: Color
    let deep: Color
    let fill: Color

    static let persimmon = Palette(tint: Color(0xFFE9DD, dark: 0x47281F), deep: Color(0xA8401A, dark: 0xFFB596), fill: Color(0xFF7A45, dark: 0xFF8D5E))
    static let matcha = Palette(tint: Color(0xE2F3E6, dark: 0x1C3E30), deep: Color(0x1E7A3F, dark: 0x93E6B2), fill: Color(0x48B26B, dark: 0x58CC8A))
    static let sky = Palette(tint: Color(0xE0EEFD, dark: 0x1C365E), deep: Color(0x1D5FA8, dark: 0xA0CEFF), fill: Color(0x4AA3F0, dark: 0x5DB0FF))
    static let yuzu = Palette(tint: Color(0xFFF2CC, dark: 0x443617), deep: Color(0x7A5000, dark: 0xFFD87F), fill: Color(0xF5A900, dark: 0xFABB34))
    static let sakura = Palette(tint: Color(0xFDE6EE, dark: 0x48233E), deep: Color(0xA3355C, dark: 0xFFACCD), fill: Color(0xEC6A93, dark: 0xF87BAC))
    static let lavender = Palette(tint: Color(0xEEE9FE, dark: 0x322A69), deep: Color(0x5536C8, dark: 0xCAB9FF), fill: Color(0x8B6CF0, dark: 0xA288FF))
    static let teal = Palette(tint: Color(0xDDF3F1, dark: 0x174045), deep: Color(0x16706A, dark: 0x8AE7DF), fill: Color(0x2EAFA4, dark: 0x43CCC0))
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
