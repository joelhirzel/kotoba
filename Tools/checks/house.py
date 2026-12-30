#!/usr/bin/env python3
"""Checks the rules of the house (AGENTS.md) that a machine can see: no emoji, colours only from the theme, and text in
them that can be read in light and dark.

    Tools/checks/house.py       prints what breaks one. Exit code 0 only when nothing does

It needs the word data (Tools/build_content.py): the app shows it, so there may be no emoji in it either.

A colour is made in Theme.swift, or right where something is drawn (DRAWINGS). Everything else uses its name. Text and what
is behind it have to differ by 4.5 to 1, as WCAG asks for small text. That is calculated from the theme, for the pairs that
the views use (PAIRS). It doesn't see which pair a view picks, nor a colour that a view makes paler: a new pair has to be
added here.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORDS = ROOT / "Kotoba/Resources/content.json"

# MARK: Emoji

# What an iPhone shows as a picture. Not signs such as ♪ or →, which are text.
EMOJI = re.compile("[\U0001F000-\U0001FAFF️⃣⌚⌛⏩-⏬⏰⏳◽◾☔☕♈-♓♿⚓"
                   "⚡⚪⚫⚽⚾⛄⛅⛎⛔⛪⛲⛳⛵⛺⛽✅✊✋✨❌❎"
                   "❓-❕❗➕-➗➰➿⬛⬜⭐⭕]")
ESCAPED = re.compile(r"\\u\{([0-9A-Fa-f]{1,8})\}")


def emoji(text):
    """Where in a text there is one. Swift can also write it as \\u{1F331}."""
    found = [m.start() for m in EMOJI.finditer(text)]
    return found + [m.start() for m in ESCAPED.finditer(text) if EMOJI.match(chr(min(int(m[1], 16), 0x10FFFF)))]


# MARK: Colours in the code

# The theme, and the files that draw a picture: the garden, a word's plant and the onigiri.
DRAWINGS = {"Theme.swift", "GardenScene.swift", "WordPlant.swift", "Mascot.swift"}
NAMES = "red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|white|black|gray"
COLOUR = re.compile(rf"\b(?:UI|CG)?Color\s*\(|\b(?:UI)?Color\s*\.\s*(?!clear\b)\w+|#colorLiteral|(?<![\w)\]?!])\.(?:{NAMES})\b"
                    r"|\.init\s*\(\s*(?:hex|red|white|hue|uiColor|cgColor|0x|\.sRGB|\.displayP3)")
NOT_CODE = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?\*/')
# The palettes of the lists have names, too, and "teal" is also the name of a colour. It is the palette when its own argument
# or value is about one: palette: .teal, list?.palette ?? .teal, var palette: Palette { .teal }. Palette.teal always is.
IS_PALETTE = re.compile(r"[Pp]alette\b[^(){},;]*$|\bPalette\s*\{[^(){},;]*$")


def without(pattern, source):
    """The source with everything that fits blanked out, and each line still where it was."""
    return pattern.sub(lambda m: ('""' if m[0][0] == '"' else "  ") + re.sub(r"[^\n]", " ", m[0])[2:], source)


def colour(source):
    """Where in a Swift file a colour is made. Texts and comments don't count, and a line break makes no difference."""
    code = without(NOT_CODE, source)
    return [m.start() for m in COLOUR.finditer(code) if not (m[0] == ".teal" and IS_PALETTE.search(code[max(0, m.start() - 200):m.start()]))]


# So that this check can't stop finding anything without somebody noticing.
EXAMPLES = [
    (emoji, ['Text("Well done 🎉")', r'Text("\u{1F331}")', "greetings\tGreetings 👋", "❤️"], ['Text("♪ → ✓ ★")', "ぜんぶの ことば"]),
    (colour, [".foregroundStyle(.red)", "Color(hex: 0x40588F)", "Color.white", "Color(0xFFFFFF, dark: 0)", "UIColor(white: 1, alpha: 1)",
              "night ? a : .white", ".tint(.init(hex: 0x40588F))", ".tint(.init(\n    hex: 0x40588F))", ".fill(palette.tint).background(.teal)", "Tile(palette: p, fill: .teal)",
              'Text("a").foregroundStyle(.red)'],
     [".foregroundStyle(Theme.missed)", "Color.clear", "let color: Color", 'Text("Color(red)")', "parts.blue", "// .red", "/* .red\n.red */",
      ".foregroundStyle(.secondary)", "color(knew)", "ListRow(palette: .teal)", "list?.palette ?? .teal", "list?.palette\n    ?? .teal", "Palette.teal",
      "var palette: Palette { .teal }", "palette: on ? .teal : .sky",
      "Row.init(id: 1)"]),
]
for rule, wrong, right in EXAMPLES:
    for text, expected in [(t, True) for t in wrong] + [(t, False) for t in right]:
        if bool(rule(text)) != expected:
            sys.exit(f"This check is broken: {rule.__name__} is {not expected} for {text}")

# MARK: Colours that can be read

TEXT = ["ink", "ink2", "ink3"]
# Text on what is behind it, wherever a view does that. "*" stands for the palette of each list.
PAIRS = [(text, behind) for text in [*TEXT, "ube", "ubeDeep", "knew", "missed"] for behind in ("page", "card")]
PAIRS += [("onFill", behind) for behind in ("ube", "knew", "missed", "*.deep", "*.fill")]
PAIRS += [("ubeDeep", "ubeTint"), ("sunInk", "sun"), ("card", "ink")]
PAIRS += [(text, "*.tint") for text in [*TEXT, "*.deep"]] + [("*.deep", "page"), ("*.deep", "card")]

# Too pale on main already. KOT-17 is about them. Until then none may get worse, and one that is mended has to leave this list.
KNOWN = {
    ("onFill", "persimmon.fill", "light"): 2.5856,
    ("onFill", "matcha.fill", "light"): 2.673,
    ("onFill", "sky.fill", "light"): 2.6963,
    ("onFill", "yuzu.fill", "light"): 1.989,
    ("onFill", "sakura.fill", "light"): 2.9788,
    ("onFill", "lavender.fill", "light"): 3.8173,
    ("onFill", "teal.fill", "light"): 2.6977,
    ("ink3", "persimmon.tint", "light"): 4.1808,
    ("ink3", "matcha.tint", "light"): 4.2379,
    ("ink3", "matcha.tint", "dark"): 4.2627,
    ("ink3", "sky.tint", "light"): 4.1496,
    ("ink3", "sky.tint", "dark"): 4.3668,
    ("ink3", "yuzu.tint", "light"): 4.3842,
    ("ink3", "yuzu.tint", "dark"): 4.2515,
    ("ink3", "sakura.tint", "light"): 4.1292,
    ("ink3", "lavender.tint", "light"): 4.1274,
    ("ink3", "teal.tint", "light"): 4.2305,
    ("ink3", "teal.tint", "dark"): 4.0913,
    ("ink3", "cover.tint", "light"): 4.1649,
}


def read_theme():
    """The colours of Theme.swift by name, each with its light and its dark side. Stops at anything it can't read."""
    source = " ".join(without(NOT_CODE, (ROOT / "Kotoba/Design/Theme.swift").read_text(encoding="utf-8")).split())
    one = r"Color ?\( ?(?:0x(\w{6}), dark: 0x(\w{6})|hex: 0x(\w{6})) ?\)"
    colours, palettes = {}, {}
    # Every constant of the file, wherever it stands: a colour, a palette, or a text, which is of no interest here.
    for name, value in re.findall(r"\bstatic (?:let|var) (\w+)(.*?)(?=\bstatic |\bstruct |\benum |\bextension |$)", source):
        if re.match(r' ?= ?""', value):
            continue
        if found := re.match(rf" ?= ?{one}", value):
            colours[name] = (found[1] or found[3], found[2] or found[3])
            continue
        parts = {}
        whole = re.match(rf" ?= ?Palette ?\( ?tint: ?({one}|Theme\.\w+) ?, ?deep: ?({one}|Theme\.\w+) ?, ?fill: ?({one}|Theme\.\w+) ?\)", value)
        if not whole:
            sys.exit(f"This check can't read {name} in Theme.swift")
        for part, text in zip(("tint", "deep", "fill"), (whole[1], whole[5], whole[9])):
            found = re.fullmatch(one, text)
            parts[part] = (found[1] or found[3], found[2] or found[3]) if found else colours[text.removeprefix("Theme.")]
        palettes[name] = parts
    if not colours or not palettes:
        sys.exit("This check can't find the colours in Theme.swift")
    return colours, palettes


def light(colour):
    parts = [int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return sum(share * (p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4) for share, p in zip((0.2126, 0.7152, 0.0722), parts))


def contrasts():
    """Every pair by name and look, with its contrast."""
    colours, palettes = read_theme()
    colours |= {f"{name}.{part}": sides for name, parts in palettes.items() for part, sides in parts.items()}
    found = {}
    for pair in PAIRS:
        for name in palettes if any("*" in one for one in pair) else [""]:
            text, behind = (one.replace("*", name) for one in pair)
            for one in (text, behind):
                if one not in colours:
                    sys.exit(f"This check can't find {one} in Theme.swift")
            for look, a, b in zip(("light", "dark"), colours[text], colours[behind]):
                dark, bright = sorted((light(a), light(b)))
                found[text, behind, look] = (bright + 0.05) / (dark + 0.05)
    return found


# MARK: The check

problems, read = [], 0
listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "Kotoba", "Data"], cwd=ROOT, capture_output=True, check=True, text=True)
for file in (ROOT / f for f in listed.stdout.split("\0") if f):
    try:
        source = file.read_text(encoding="utf-8")
    except (UnicodeDecodeError, FileNotFoundError):  # a picture or a sound, or a file that was just deleted
        continue
    read += 1

    def report(places, what):
        for n in sorted({source.count("\n", 0, at) + 1 for at in places}):
            problems.append(f"{file.relative_to(ROOT)}:{n}: {what}: {source.splitlines()[n - 1].strip()[:100]}")

    report(emoji(source), "an emoji. Kotoba has none")
    if file.suffix == ".swift" and file.name not in DRAWINGS:
        report(colour(source), "a colour of its own. Give it a name in Kotoba/Design/Theme.swift, with a light and a dark side")


def texts(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, (list, dict)):
        for one in value if isinstance(value, list) else [*value, *value.values()]:
            yield from texts(one)


if not WORDS.exists():
    sys.exit("There is no word data yet. Run Tools/build_content.py first")
# Without the text: it can be a private word from Data/extra/. Anything else has its line above.
marked = sum(1 for text in texts(json.loads(WORDS.read_text(encoding="utf-8"))) if emoji(text))
if marked:
    problems.append(f"{WORDS.relative_to(ROOT)}: an emoji in {marked} of its texts. Kotoba has none. With no other line about it, look in Data/extra/")

pairs = contrasts()
for (text, behind, look), contrast in pairs.items():
    known = KNOWN.get((text, behind, look))
    if known and contrast >= 4.5:
        problems.append(f"Tools/checks/house.py: {text} on {behind} can be read in the {look} look now. Take it out of KNOWN")
    elif contrast < (known or 4.5):
        problems.append(f"Kotoba/Design/Theme.swift: {text} on {behind} is hard to read in the {look} look: {contrast:.4f} to 1, not {known or 4.5}")
problems += [f"Tools/checks/house.py: there is no {' on '.join(pair[:2])} any more. Take it out of KNOWN" for pair in KNOWN if pair not in pairs]

print("\n".join(problems) or f"{read} files keep the rules of the house. {len(pairs) - len(KNOWN)} pairs of colours can be read, {len(KNOWN)} are known to be too pale")
sys.exit(1 if problems or not read else 0)
