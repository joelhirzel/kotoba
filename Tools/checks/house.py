#!/usr/bin/env python3
"""Checks the rules of the house (AGENTS.md) that a machine can see: no emoji, colours only from the theme, and text in
them that can be read in light and dark.

    Tools/checks/house.py       prints each line that breaks one. Exit code 0 only when there is none

A colour is made in Theme.swift, or right where something is drawn (DRAWINGS). Everything else uses its name. Text and what
is behind it have to differ by 4.5 to 1, as WCAG asks for small text. That is calculated from the theme for the pairs that
the views use, so it doesn't see a colour that a view makes paler, nor a new pair before it is added here.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# What an iPhone shows as a picture. Not signs such as ♪ or →, which are text.
EMOJI = re.compile("[\U0001F000-\U0001FAFF️⃣⌚⌛⏩-⏬⏰⏳◽◾☔☕♈-♓♿⚓"
                   "⚡⚪⚫⚽⚾⛄⛅⛎⛔⛪⛲⛳⛵⛺⛽✅✊✋✨❌❎"
                   "❓-❕❗➕-➗➰➿⬛⬜⭐⭕]")
ESCAPED = re.compile(r"\\u\{([0-9A-Fa-f]{1,8})\}")

# The theme, and the files that draw a picture: the garden, a word's plant and the onigiri.
DRAWINGS = {"Theme.swift", "GardenScene.swift", "WordPlant.swift", "Mascot.swift"}
NAMES = "red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|white|black|gray"
COLOUR = re.compile(rf"\b(UI|CG)?Color\s*\(|\b(UI)?Color\.(?!clear\b)\w+|#colorLiteral|(?<![\w)\]?!])\.({NAMES})\b"
                    r"|\.init\(\s*(hex|red|white|hue|uiColor|cgColor|\.sRGB|0x)")
# The palettes of the lists have names, too, and one of them is the name of a colour.
PALETTE = re.compile(r"\bpalette(:| =) \.\w+")
STRING = re.compile(r'"(?:\\.|[^"\\])*"')


def emoji(line):
    return EMOJI.search(ESCAPED.sub(lambda m: chr(min(int(m[1], 16), 0x10FFFF)), line)) is not None


def colour(line):
    return COLOUR.search(PALETTE.sub("", STRING.sub('""', line).split("//")[0])) is not None


# So that this check can't stop finding anything without somebody noticing.
EXAMPLES = [
    (emoji, ['Text("Well done 🎉")', r'Text("\u{1F331}")', "greetings\tGreetings 👋", "❤️"], ['Text("♪ → ✓ ★")', "ぜんぶの ことば"]),
    (colour, [".foregroundStyle(.red)", "Color(hex: 0x40588F)", "Color.white", "Color(0xFFFFFF, dark: 0)", "UIColor(white: 1, alpha: 1)", "night ? a : .white", ".tint(.init(hex: 0x40588F))"],
     [".foregroundStyle(Theme.missed)", "Color.clear", "let color: Color", 'Text("Color(red)")', "parts.blue", "// .red", ".foregroundStyle(.secondary)", "color(knew)", "ListRow(palette: .teal)", "Row.init(id: 1)"]),
]
for rule, wrong, right in EXAMPLES:
    for line, found in [(l, True) for l in wrong] + [(l, False) for l in right]:
        if rule(line) != found:
            sys.exit(f"This check is broken: {rule.__name__} is {not found} for {line}")

listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "Kotoba", "Data"], cwd=ROOT, capture_output=True, check=True, text=True)
files = [ROOT / f for f in listed.stdout.split("\0") if f]
problems, read = [], 0
for file in files:
    try:
        lines = file.read_text(encoding="utf-8").split("\n")
    except (UnicodeDecodeError, FileNotFoundError):  # a picture or a sound, or a file that was just deleted
        continue
    read += 1
    name = file.relative_to(ROOT)
    for n, line in enumerate(lines, 1):
        if emoji(line):
            problems.append(f"{name}:{n}: an emoji. Kotoba has none: {line.strip()[:100]}")
        if file.suffix == ".swift" and file.name not in DRAWINGS and colour(line):
            problems.append(f"{name}:{n}: a colour of its own. Give it a name in Kotoba/Design/Theme.swift, with a light and a dark side: {line.strip()[:100]}")

# The theme by name, each colour with its light and its dark side.
theme = (ROOT / "Kotoba/Design/Theme.swift").read_text(encoding="utf-8")
SIDES = r"Color\(0x(\w{6}), dark: 0x(\w{6})\)"
colours = {name: sides for name, *sides in re.findall(rf"static let (\w+) = {SIDES}", theme)}
colours |= {name: (side, side) for name, side in re.findall(r"static let (\w+) = Color\(hex: 0x(\w{6})\)", theme)}
palettes = re.findall(r"static let (\w+) = Palette\(", theme)
for name in palettes:
    for part in ("tint", "deep", "fill"):
        found = re.search(rf"static let {name} = Palette\((?:(?!static let)[\s\S])*?\b{part}:\s*(?:{SIDES}|Theme\.(\w+))", theme)
        if not found:
            sys.exit(f"This check can't read the {part} of the palette {name} in Theme.swift")
        colours[f"{name}.{part}"] = colours[found[3]] if found[3] else (found[1], found[2])

# The colours of text, and what each of them stands on.
pairs = [(text, behind) for text in ("ink", "ink2", "ink3", "ube", "ubeDeep", "knew", "missed") for behind in ("page", "card")]
pairs += [("onFill", "ube"), ("onFill", "knew"), ("onFill", "missed"), ("ubeDeep", "ubeTint"), ("sunInk", "sun")]
for name in palettes:
    pairs += [(f"{name}.deep", behind) for behind in (f"{name}.tint", "card", "page")]
    pairs += [("onFill", f"{name}.deep"), ("onFill", f"{name}.fill")]
if missing := {colour for pair in pairs for colour in pair} - set(colours):
    sys.exit(f"This check can't find in Theme.swift: {', '.join(sorted(missing))}")

# Too pale on main already, in the light look: the chip that is picked in All words, in the colour of a list. KOT-17 is about
# it. Until then none may get worse, and one that is better has to leave this list.
KNOWN = {"persimmon.fill": 2.5, "matcha.fill": 2.6, "sky.fill": 2.6, "yuzu.fill": 1.9, "sakura.fill": 2.9, "lavender.fill": 3.8, "teal.fill": 2.6}


def light(colour):
    parts = [int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return sum(share * (p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4) for share, p in zip((0.2126, 0.7152, 0.0722), parts))


for text, behind in pairs:
    for look, a, b in zip(("light", "dark"), colours[text], colours[behind]):
        dark, bright = sorted((light(a), light(b)))
        contrast = (bright + 0.05) / (dark + 0.05)
        known = KNOWN.get(behind) if (text, look) == ("onFill", "light") else None
        if known and contrast >= 4.5:
            problems.append(f"Tools/checks/house.py: {text} on {behind} can be read now. Take it out of KNOWN")
        elif contrast < (known or 4.5):
            problems.append(f"Kotoba/Design/Theme.swift: {text} on {behind} is hard to read in the {look} look: {contrast:.1f} to 1, not {known or 4.5}")

print("\n".join(problems) or f"{read} files keep the rules of the house, {len(pairs) - len(KNOWN)} pairs of colours can be read, {len(KNOWN)} are known to be too pale in the light look")
sys.exit(1 if problems or not read else 0)
