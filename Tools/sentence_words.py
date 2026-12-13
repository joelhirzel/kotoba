#!/usr/bin/env python3
"""Works out which words of the app each example sentence uses, for "Japanese only" in Listen:
the app plays a sentence only when every word in it has been met.

Reads Kotoba/Resources/content.json, writes Data/sentence_words.json and then runs build_content.py,
which copies the result into content.json (`needs` and `outside` of each example).

For every sentence:
  needs    the words of the app it uses. Each is a list of alternatives: any one of them met is enough
           (わたし and わたくし are both 私). The word the sentence belongs to is always among them.
           A word that is a single kanji and in no word list (日, day) is its entry in the kanji list.
  outside  words in it that are in none of the lists. Such a sentence never counts as fully known.

Particles, endings and other grammar are not words here: です, ます, て, の and so on are taken as known.
Names, numbers, prefixes and suffixes only count when the app has them as a word.

Needs a Japanese word splitter that the rest of the project doesn't:

    python3 -m venv .venv && .venv/bin/pip install fugashi unidic-lite
    .venv/bin/python Tools/sentence_words.py

Run it after adding or changing words or example sentences. build_content.py says when it is needed.
"""
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

try:
    import fugashi
except ImportError:
    sys.exit("fugashi is missing. See the top of this file for how to install it.")

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "Kotoba" / "Resources" / "content.json"
OUT = ROOT / "Data" / "sentence_words.json"

# Word classes that carry meaning. Everything else (particles, endings, punctuation) is grammar.
HARD = {"名詞", "動詞", "形容詞", "形状詞", "副詞", "連体詞", "代名詞", "感動詞", "接続詞"}
# Only a word when the app teaches it: さん, お, 円, a name, a number, the いる of ている.
SOFT_POS1 = {"接尾辞", "接頭辞"}
SOFT_POS2 = {"数詞", "固有名詞", "非自立可能"}

# Forms the splitter gives a dictionary form of their own, though they are a word of the app in another shape.
ALIAS = {
    "大きな": ["大きい"], "小さな": ["小さい"],
    "遅く": ["遅い"], "多く": ["多い"], "遠く": ["遠い"],
    "右側": ["右", "側"],
}
# Not words to learn: こと after a verb, a hesitation sound, the T of Tシャツ.
GRAMMAR = {"事", "んー", "T"}

tagger = fugashi.Tagger()


def tokens(text, edges=None):
    """The meaning-carrying pieces of a text, each with its dictionary form and where it sits.
    `edges` collects where every piece starts and ends, grammar included."""
    out, pos = [], 0
    for w in tagger(text.replace(" ", "")):
        f = w.feature
        start, pos = pos, pos + len(w.surface)
        if edges is not None:
            edges.update((start, pos))
        if f.pos1 in HARD:
            soft = f.pos2 in SOFT_POS2
        elif f.pos1 in SOFT_POS1:
            soft = True
        else:
            continue
        lemma = (f.lemma or w.surface).split("-")[0]
        out.append({"lemma": lemma, "surface": w.surface, "soft": soft, "start": start, "end": pos})
    return out


def written(word):
    return (word.get("kanji") or word["kana"]).replace(" ", "")


def main():
    content = json.loads(CONTENT.read_text(encoding="utf-8"))
    words = [w for w in content["words"] if w.get("kind") != "kanji"]
    # A word that is one kanji and in no word list (日, day) is known from the kanji list.
    kanji = {w["kanji"]: w["id"] for w in content["words"] if w.get("kind") == "kanji"}

    exact = defaultdict(list)    # dictionary form -> words that are exactly that
    surface = defaultdict(list)  # written form or kana -> words
    part = defaultdict(list)     # dictionary form -> longer entries that contain it (お元気ですか has 元気)
    phrases = {}                 # written form of an entry of several pieces -> word
    for w in words:
        form = written(w)
        ts = tokens(form)
        surface[form].append(w["id"])
        surface[w["kana"].replace(" ", "")].append(w["id"])
        if len(ts) == 1 and ts[0]["start"] == 0 and ts[0]["end"] == len(form):
            exact[ts[0]["lemma"]].append(w["id"])
        elif ts:
            phrases[form] = w["id"]
            for t in ts:
                part[t["lemma"]].append(w["id"])
    for alias, targets in ALIAS.items():
        for target in targets:
            if not (exact.get(target) or surface.get(target)):
                sys.exit(f"ALIAS: {target} (for {alias}) is not a word of the app")

    def cover(lemma, form, soft):
        hit = exact.get(lemma) or surface.get(form) or surface.get(lemma)
        # A suffix like さん is inside many entries (お父さん): that doesn't make it a word to know.
        if not hit and not soft:
            inside = list(dict.fromkeys(part.get(lemma, [])))
            # Inside a few entries (願う in お願いします): knowing one of them is knowing it.
            # Inside many (日 in every weekday): it is a word of its own that the app doesn't teach.
            if len(inside) <= 4:
                hit = inside
        if not hit and lemma in kanji:
            hit = [kanji[lemma]]
        return list(dict.fromkeys(hit or []))

    by_length = sorted(phrases.items(), key=lambda kv: -len(kv[0]))
    result, outside_count = {}, Counter()
    for w in words:
        ex = w.get("ex")
        if not ex:
            continue
        text = ex["kanji"].replace(" ", "")
        edges = set()
        ts = tokens(text, edges)
        needs, outside, taken = [], [], set()
        # Whole entries first: 電話番号 in a sentence is that word, not 電話 and 番号.
        for form, wid in by_length:
            i = text.find(form)
            while i >= 0:
                j = i + len(form)
                span = {k for k, t in enumerate(ts) if t["start"] >= i and t["end"] <= j}
                if span and not (span & taken) and i in edges and j in edges:
                    taken |= span
                    needs.append([wid])
                i = text.find(form, i + 1)
        for k, t in enumerate(ts):
            if k in taken or t["lemma"] in GRAMMAR:
                continue
            for lemma in ALIAS.get(t["lemma"], [t["lemma"]]):
                alternatives = cover(lemma, t["surface"] if lemma == t["lemma"] else lemma, t["soft"])
                if alternatives:
                    needs.append(alternatives)
                elif not t["soft"]:
                    outside.append(lemma)
        if not any(w["id"] in alternatives for alternatives in needs):
            needs.insert(0, [w["id"]])
        unique = []
        for alternatives in needs:
            if alternatives not in unique:
                unique.append(alternatives)
        outside = list(dict.fromkeys(outside))
        outside_count.update(outside)
        result[w["id"]] = {"text": ex["kanji"], "needs": unique, "outside": outside}

    # One sentence a line, so a change shows up as one line in a diff.
    lines = [json.dumps(k, ensure_ascii=False) + ": " + json.dumps(v, ensure_ascii=False, separators=(",", ":"))
             for k, v in result.items()]
    OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")

    with_outside = sum(1 for v in result.values() if v["outside"])
    print(f"{len(result)} sentences, {len(result) - with_outside} made of words of the app only")
    print(f"{with_outside} sentences have a word outside the lists ({len(outside_count)} different words), most often:")
    print("  " + "、".join(f"{w} {n}" for w, n in outside_count.most_common(15)))
    print(f"Wrote {OUT.relative_to(ROOT)}")

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import build_content
    build_content.build()


if __name__ == "__main__":
    main()
