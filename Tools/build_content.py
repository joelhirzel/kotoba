#!/usr/bin/env python3
"""Builds Kotoba/Resources/content.json from the TSV sources in Data/.

Data/lists.tsv        the N5 lists (id, title, kana, writer)
Data/n5/*.tsv         N5 words: list_id kana kanji english pos example_kana example_kanji example_en
Data/extra/           words of your own. Optional and not in the repository: without them the app has the
                      N5 words, the kanji and the episodes
Data/extra/words/*.tsv    1.tsv, 2.tsv and so on (Japanese, English with the reading in brackets)
Data/extra/readings.tsv   readings for kanji words listed without one
Data/extra/topics.tsv     topic list for each extra word that isn't N5 (id, topic)
Data/more_topics.tsv        extra topic lists for those words (id, title, kana)
Data/stages.tsv       round for each N5 word (id, stage): 1 essentials, 2 everyday, 3 the rest of N5.
                      Each list is shown in that order, so every topic starts with its most useful words
Data/kanji_n5.tsv     the N5 kanji list: kanji, readings in kana, english, example words.
                      The example words are words of the app, named by their written form
Data/sentence_words.json  for each example sentence the words of the app it uses, written by
                      Tools/sentence_words.py. Listen's "Japanese only" plays a sentence only when
                      every one of them has been met
Data/episodes/*.tsv   longer listening conversations, one file each, in file-name order. Header lines
                      start with "#": title, kana, about, symbol, color, and one "speaker" line per voice
                      (letter, name in kana, who it is, voice key). Then a line each:
                      who, the text for the voice, kana, English
Data/episodes/voices.tsv    voice key -> ElevenLabs voice id, for Tools/generate_audio.py
Data/episode_words.json     the words of the app each episode uses, written by Tools/sentence_words.py.
                      An episode is "ready" in the app once every one of them has been met
                      Each episode also gets a level, 1 to 3, worked out here (episode_level):
                      from how many different words it uses and how long its lines are

Data/word_ids.txt     every word id the app has had, extra words aside. Written here, only ever added to: progress
                      is saved per id, so the build stops when one of them is gone

Run from the project folder:  python3 Tools/build_content.py
    --allow-removed   a word is taken out on purpose, with the progress on it
"""
import csv
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "Data"
EXTRA = DATA / "extra"
IDS = DATA / "word_ids.txt"
OUT = ROOT / "Kotoba" / "Resources" / "content.json"

# Learning order of the N5 lists, with an SF Symbol and colour each.
N5_ORDER = [
    ("greetings", "hand.wave.fill", "sakura"),
    ("people", "person.2.fill", "lavender"),
    ("family", "figure.2.and.child.holdinghands", "persimmon"),
    ("numbers", "number", "sky"),
    ("time", "clock.fill", "sky"),
    ("food", "fork.knife", "matcha"),
    ("verbs_daily", "sunrise.fill", "yuzu"),
    ("adj_things", "scalemass.fill", "teal"),
    ("home", "house.fill", "persimmon"),
    ("things", "bag.fill", "lavender"),
    ("questions", "questionmark.bubble.fill", "sakura"),
    ("verbs_move", "figure.walk", "teal"),
    ("town", "building.2.fill", "yuzu"),
    ("travel", "tram.fill", "sky"),
    ("position", "arrow.up.and.down.and.arrow.left.and.right", "teal"),
    ("calendar", "calendar", "sky"),
    ("counting", "list.number", "lavender"),
    ("adj_feel", "face.smiling", "sakura"),
    ("adj_na", "sparkles", "lavender"),
    ("body", "heart.fill", "persimmon"),
    ("clothes", "tshirt.fill", "sakura"),
    ("nature", "cloud.sun.fill", "matcha"),
    ("school", "book.fill", "yuzu"),
    ("work", "briefcase.fill", "teal"),
    ("verbs_do", "hammer.fill", "persimmon"),
    ("verbs_more", "gift.fill", "sakura"),
    ("adverbs", "slider.horizontal.3", "lavender"),
    ("linking", "link", "teal"),
]
EXTRA_COLORS = ["lavender", "matcha", "sky", "persimmon", "yuzu", "sakura", "teal"]

# SF Symbol and colour for the extra topic lists in Data/more_topics.tsv.
MORE_STYLE = {
    "dishes": ("frying.pan.fill", "persimmon"),
    "shopping": ("cart.fill", "sakura"),
    "sports": ("figure.run", "sky"),
    "fun": ("music.note", "lavender"),
    "events": ("party.popper.fill", "yuzu"),
    "jobs": ("person.text.rectangle.fill", "teal"),
    "world": ("globe.asia.australia.fill", "matcha"),
    "tech": ("laptopcomputer", "sky"),
    "relations": ("person.2.wave.2.fill", "sakura"),
    "feelings": ("theatermasks.fill", "persimmon"),
    "language": ("bubble.left.and.bubble.right.fill", "lavender"),
    "verb_pairs": ("arrow.left.arrow.right", "teal"),
    "society": ("building.columns.fill", "yuzu"),
    "ideas": ("lightbulb.fill", "matcha"),
}

# Single kanji the voice could read several ways on their own: say the kana instead.
AMBIGUOUS = set("方側辺間先背日月上下中前後外今人生分本何年時円家色所物者気金戸角門店国後北南東西右左元")

# Words whose kanji the voice tends to misread (開く as ひらく, 辛い as つらい): say the kana.
SAY_KANA = {("あく", "開く"), ("からい", "辛い"), ("じょうず", "上手"), ("へた", "下手")}

KANJI = re.compile(r"[一-鿿㐀-䶿々]")
KANA_ONLY = re.compile(r"^[぀-ヿ・ー\s、,]+$")
READINGS = re.compile(r"^[ぁ-ゖー・()]+$")

problems = []


def read_tsv(path):
    with open(path, encoding="utf-8") as f:
        return list(csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE))


def word_id(kana, kanji):
    return f"{kana}|{kanji or kana}"


EPISODES = DATA / "episodes"
# Seconds between two lines of an episode, as PodcastPlayer.lineGap in the app.
LINE_GAP = 0.6


KANA_LETTER = re.compile(r"[ぁ-ゖァ-ヺー]")
# Up to this many different words, and up to this many kana in a line on average, an episode gets
# no point, one point, and above the second number two points.
LEVEL_WORDS = (50, 70)
LEVEL_LINE = (16, 20)


def episode_level(words, line_kana):
    """How hard an episode is to follow by ear, 1 to 3. A rough mark, from the two things that can be
    counted: how many different words of the app it uses, and how long its lines are. The voices speak
    at the same pace in all of them, so pace says nothing. The cuts are set by the episodes that exist:
    move them, or add a step, when harder ones come."""
    points = sum((n > low) + (n > high) for n, (low, high) in ((words, LEVEL_WORDS), (line_kana, LEVEL_LINE)))
    return 1 if points <= 1 else 2 if points <= 3 else 3


def line_audio(voice, text):
    """The file name of one spoken line. Two speakers can say the same words, and a line can be far longer
    than a file name may be, so it is a fingerprint of voice and text instead of the text in hex."""
    return "line-" + hashlib.sha256(f"{voice}|{text.replace(' ', '')}".encode("utf-8")).hexdigest()[:32]


def read_episodes(notes=None):
    """The listening episodes of Data/episodes, in file-name order."""
    notes = [] if notes is None else notes
    voices = {}
    voices_path = EPISODES / "voices.tsv"
    if voices_path.exists():
        voices = {r[0]: r[1] for r in read_tsv(voices_path)[1:] if len(r) >= 2}
    out = []
    for path in sorted(EPISODES.glob("*.tsv")) if EPISODES.exists() else []:
        if path.name == "voices.tsv":
            continue
        ep = {"id": path.stem, "title": path.stem, "kana": "", "speakers": [], "lines": []}
        voice_of = {}
        for n, r in enumerate(read_tsv(path), 1):
            if not r or not r[0].strip() or r[0] == "who":
                continue
            if r[0].startswith("#"):
                field = r[0].lstrip("#").strip()
                if field in ("title", "kana", "about", "symbol", "color") and len(r) > 1:
                    ep[field] = r[1].strip()
                elif field == "speaker" and len(r) >= 3:
                    speaker = {"id": r[1].strip(), "name": r[2].strip()}
                    if len(r) > 3 and r[3].strip():
                        speaker["en"] = r[3].strip()
                    voice = r[4].strip() if len(r) > 4 else ""
                    if voice not in voices:
                        notes.append(f"{path.name}: speaker {speaker['id']} has no voice in voices.tsv ({voice or 'none given'})")
                    voice_of[speaker["id"]] = voices.get(voice, "")
                    ep["speakers"].append(speaker)
                continue
            if len(r) < 4:
                notes.append(f"{path.name}:{n} has {len(r)} fields, expected who, text, kana, english")
                continue
            who, text, kana, en = (x.strip() for x in r[:4])
            if who not in voice_of:
                notes.append(f"{path.name}:{n} unknown speaker {who}")
            if KANJI.search(kana):
                notes.append(f"{path.name}:{n} kanji in the kana: {kana}")
            ep["lines"].append({"who": who, "text": text, "kana": kana, "en": en,
                                "audio": line_audio(voice_of.get(who, ""), text),
                                "voice": voice_of.get(who, "")})
        if ep["lines"]:
            out.append(ep)
    return out


def check_ids(new_ids, renamed, allow_removed):
    """Stops the build before anything is written when progress would be lost: the app saves it per word id,
    so an id has to stay, or lead to the word that replaces it (renamed.tsv)."""
    known = IDS.read_text(encoding="utf-8").splitlines() if IDS.exists() else []
    known_ids = set(known)
    before = set(known)
    if OUT.exists():
        old = json.loads(OUT.read_text(encoding="utf-8"))
        before |= {w["id"] for w in old["words"]} | set(old.get("renamed", {}))
    wrong = [f"{new_id} is not a word in the app" for new_id in renamed.values() if new_id not in new_ids]
    wrong += [f"{old_id} is still a word in the app" for old_id in renamed if old_id in new_ids]
    gone = sorted(before - set(new_ids) - set(renamed))
    if wrong or (gone and not allow_removed):
        for text in wrong:
            print("STOPPED: renamed.tsv:", text)
        if gone and not allow_removed:
            print(f"STOPPED: {len(gone)} word ids are gone, and the progress on them would be too:")
            for i in gone[:30]:
                print("   ", i)
            print("  A corrected word: add 'old_id<TAB>new_id' to Data/renamed.tsv (extra words: Data/extra/renamed.tsv).")
            print("  Taken out on purpose: run again with --allow-removed.")
        print("Nothing was written.")
        sys.exit(1)
    kept = [i for i in known if i not in gone]
    added = [i for i in new_ids if not i.startswith("mm:") and i not in known_ids]
    if added or kept != known:
        IDS.write_text("".join(f"{i}\n" for i in kept + added), encoding="utf-8")
        print(f"{IDS.relative_to(ROOT)}: {len(added)} ids added, {len(known) - len(kept)} taken out. Commit it with the words")


def build(allow_removed=False):
    lists_meta = {r[0]: r for r in read_tsv(DATA / "lists.tsv")[1:] if r}
    words = {}  # id -> word dict
    list_words = {lid: [] for lid, _, _ in N5_ORDER}
    owner = {}  # word id -> list id

    rank = {lid: i for i, (lid, _, _) in enumerate(N5_ORDER)}
    rows = []
    for path in sorted((DATA / "n5").glob("*.tsv")):
        for n, r in enumerate(read_tsv(path)[1:], start=2):
            if not r or not "".join(r).strip():
                continue
            if len(r) != 8:
                problems.append(f"{path.name}:{n} has {len(r)} fields")
                continue
            rows.append((path.name, n, [c.strip() for c in r]))

    # Earlier lists in learning order win when two writers listed the same word.
    for fname, n, (lid, kana, kanji, en, pos, ex_kana, ex_kanji, ex_en) in sorted(
        rows, key=lambda x: (rank.get(x[2][0], 99), x[0], x[1])
    ):
        if lid not in list_words:
            problems.append(f"{fname}:{n} unknown list {lid}")
            continue
        if KANJI.search(kana) or KANJI.search(ex_kana):
            problems.append(f"{fname}:{n} kanji in kana field: {kana} / {ex_kana}")
        kanji = kanji if kanji and kanji != kana else None
        wid = word_id(kana, kanji)
        if wid in words:
            if words[wid]["en"] != en:
                # Same spelling, different meaning: keep both.
                wid = f"{wid}|{en}"
            else:
                problems.append(f"duplicate {kana} ({en}) in {lid}, kept in {owner[wid]}")
                continue
        words[wid] = {
            "id": wid,
            "kana": kana,
            "kanji": kanji,
            "en": en,
            "pos": pos or None,
            "ex": {"kana": ex_kana, "kanji": ex_kanji or ex_kana.replace(" ", ""), "en": ex_en} if ex_kana else None,
            "say": kana if kanji and (kanji in AMBIGUOUS or (kana, kanji) in SAY_KANA) else None,
        }
        owner[wid] = lid
        list_words[lid].append(wid)

    # Rounds: the most useful words of every list first. Words keep their order inside a round.
    stages_path = DATA / "stages.tsv"
    if stages_path.exists():
        stage_of = {}
        for r in read_tsv(stages_path)[1:]:
            if len(r) >= 2 and r[0].strip():
                if r[1].strip() not in ("1", "2", "3"):
                    problems.append(f"stages.tsv: {r[0]} has stage {r[1]!r}, expected 1, 2 or 3")
                    continue
                stage_of[r[0].strip()] = int(r[1])
        for wid in stage_of:
            if wid not in words:
                problems.append(f"stages.tsv: {wid} is not an N5 word")
        unstaged = [wid for wid in words if wid not in stage_of]
        if unstaged:
            problems.append(f"{len(unstaged)} N5 words have no stage in stages.tsv, they go last: " + ", ".join(unstaged[:8]))
        for wid, w in words.items():
            w["stage"] = stage_of.get(wid, 3)
        for lid in list_words:
            list_words[lid].sort(key=lambda wid: words[wid]["stage"])  # stable

    lists = []
    for lid, symbol, color in N5_ORDER:
        meta = lists_meta.get(lid)
        if not meta:
            problems.append(f"list {lid} missing from lists.tsv")
            continue
        if not list_words[lid]:
            problems.append(f"list {lid} has no words yet")
            continue
        lists.append({
            "id": lid, "title": meta[1], "kana": meta[2], "section": "n5",
            "symbol": symbol, "color": color, "words": list_words[lid],
        })

    # Extra words
    by_kanji = {}
    by_kana = {}
    for w in words.values():
        if w["kanji"]:
            by_kanji.setdefault(w["kanji"], []).append(w)
        by_kana.setdefault(w["kana"], []).append(w)

    readings_path = EXTRA / "readings.tsv"
    extra_readings = {}
    if readings_path.exists():
        for r in read_tsv(readings_path)[1:]:
            if len(r) >= 2:
                extra_readings[r[0]] = r[1]

    # Progress is saved per word id ("kana|kanji"). Data/renamed.tsv maps an old id to the one that
    # replaces it, so the app moves the progress over. Two uses: a corrected kana or kanji, and a
    # extra word that is an N5 word in another spelling (子ども and 子供), which then counts as that word.
    # Lines about extra words are in a file of their own, which stays out of the repository.
    renamed = {}
    for renamed_path in (DATA / "renamed.tsv", EXTRA / "renamed.tsv"):
        if not renamed_path.exists():
            continue
        for r in read_tsv(renamed_path)[1:]:
            if len(r) >= 2 and r[0].strip():
                renamed[r[0].strip()] = r[1].strip()

    # The id of an extra word starts with "mm:". Progress is saved under it, so it stays as it is.
    files = sorted((EXTRA / "words").glob("*.tsv"), key=lambda p: (int(p.stem) if p.stem.isdigit() else 0, p.stem))
    missing_readings = []
    extras = []
    extra_lists = []
    stats = {"matched": 0, "new": 0, "kanji_cards": 0}
    for i, path in enumerate(files, start=1):
        ids = []
        for r in read_tsv(path):
            if len(r) < 2 or not r[0].strip():
                continue
            jp, en = r[0].strip(), r[1].strip()
            reading = None
            m = re.match(r"^(.*?)\s*\(([^()]*)\)\s*$", en)
            if m and KANA_ONLY.match(m.group(2)):
                en, reading = m.group(1).strip(), re.split(r"[,、]\s*", m.group(2))[0].strip()
            if len(jp) == 1 and KANJI.match(jp):
                stats["kanji_cards"] += 1
                continue  # single-kanji cards: not words
            if KANJI.search(jp):
                kanji, kana = jp, reading or extra_readings.get(jp)
                cand = by_kanji.get(jp, [])
                if not kana and len(cand) >= 1:
                    kana = cand[0]["kana"]
                if not kana:
                    missing_readings.append((jp, en))
                    continue
            else:
                kanji, kana = None, jp
            match = None
            if kanji:
                match = next((w for w in by_kanji.get(kanji, []) if w["kana"] == kana), None)
            else:
                cands = by_kana.get(kana, [])
                if len(cands) == 1:
                    match = cands[0]
                elif cands:
                    words_en = set(re.findall(r"[a-z]+", en.lower()))
                    match = next((w for w in cands if words_en & set(re.findall(r"[a-z]+", w["en"].lower()))), None)
            if not match:
                match = words.get(renamed.get("mm:" + word_id(kana, kanji)))
            if match:
                wid = match["id"]
                stats["matched"] += 1
            else:
                wid = "mm:" + word_id(kana, kanji)
                if wid not in words:
                    words[wid] = {"id": wid, "kana": kana, "kanji": kanji, "en": en, "pos": None, "ex": None}
                    stats["new"] += 1
            if wid not in ids:
                ids.append(wid)
        for wid in ids:
            if wid.startswith("mm:") and wid not in extras:
                extras.append(wid)
        if ids:
            extra_lists.append({
                "id": f"extra-{i}", "title": f"Extra words {i}", "kana": f"ことば {i}", "section": "more",
                "symbol": "square.stack.3d.up.fill", "color": EXTRA_COLORS[(i - 1) % len(EXTRA_COLORS)], "words": ids,
            })

    # Extra words that aren't N5 join the topic lists, after the N5 words, in the order they were met.
    topics_path = EXTRA / "topics.tsv"
    if topics_path.exists():
        topic_of = {r[0]: r[1].strip() for r in read_tsv(topics_path)[1:] if len(r) >= 2}
        by_id = {l["id"]: l for l in lists}
        for l in lists:
            l["extrasFrom"] = len(l["words"])
        more_path = DATA / "more_topics.tsv"
        for j, r in enumerate(read_tsv(more_path)[1:] if more_path.exists() else []):
            if len(r) < 3 or not r[0].strip():
                continue
            lid = r[0].strip()
            symbol, color = MORE_STYLE.get(lid, ("square.stack.fill", EXTRA_COLORS[j % len(EXTRA_COLORS)]))
            by_id[lid] = {"id": lid, "title": r[1].strip(), "kana": r[2].strip(), "section": "more",
                          "symbol": symbol, "color": color, "words": [], "extrasFrom": 0}
            lists.append(by_id[lid])
        unsorted = []
        for wid in extras:
            lid = topic_of.get(wid)
            if lid in by_id:
                by_id[lid]["words"].append(wid)
            else:
                unsorted.append(wid)
        if unsorted:
            problems.append(f"{len(unsorted)} extra words have no topic in extra/topics.tsv; they're in 'Other words'")
            lists.append({"id": "unsorted", "title": "Other words", "kana": "そのほか", "section": "more",
                          "symbol": "tray.fill", "color": "lavender", "words": unsorted, "extrasFrom": 0})
        lists = [l for l in lists if l["words"]]
    else:
        lists.extend(extra_lists)

    # Meanings that replace a cut-off or misleading one of an extra word.
    meanings_path = EXTRA / "meanings.tsv"
    if meanings_path.exists():
        for r in read_tsv(meanings_path)[1:]:
            if len(r) >= 2 and r[0].strip():
                if r[0].strip() in words:
                    words[r[0].strip()]["en"] = r[1].strip()
                else:
                    problems.append(f"extra/meanings.tsv: {r[0].strip()} is not a word in the app")

    # Example sentences written later for the extra words.
    for path in sorted(EXTRA.glob("examples_*.tsv")):
        for r in read_tsv(path)[1:]:
            if len(r) == 4 and r[0] in words and r[1].strip():
                if KANJI.search(r[1]):
                    problems.append(f"{path.name}: kanji in example for {r[0]}")
                words[r[0]]["ex"] = {"kana": r[1].strip(), "kanji": r[2].strip() or r[1].replace(" ", ""), "en": r[3].strip()}

    # N5 kanji: one entry per character, in the order of Data/kanji_n5.tsv. They are not words: the app
    # shows the character, asks for its readings and meaning, and keeps them out of Listen.
    # An entry's id is "kanji:" plus the character, so readings and meanings can be corrected freely.
    kanji_ids = []
    kanji_path = DATA / "kanji_n5.tsv"
    if kanji_path.exists():
        listed = {wid for l in lists for wid in l["words"]}
        by_form = {}
        for w in words.values():
            if w["id"] in listed:
                by_form.setdefault(w["kanji"] or w["kana"], []).append(w)
        for n, r in enumerate(read_tsv(kanji_path)[1:], start=2):
            if not r or not "".join(r).strip():
                continue
            if len(r) != 4:
                problems.append(f"kanji_n5.tsv:{n} has {len(r)} fields")
                continue
            char, readings, en, forms = (c.strip() for c in r)
            wid = f"kanji:{char}"
            if len(char) != 1 or not KANJI.match(char):
                problems.append(f"kanji_n5.tsv:{n} {char!r} is not one kanji")
                continue
            if wid in words:
                problems.append(f"kanji_n5.tsv:{n} {char} is listed twice")
                continue
            if not READINGS.match(readings):
                problems.append(f"kanji_n5.tsv:{n} readings of {char} must be hiragana, ・ between them: {readings}")
                continue
            uses = []
            for form in forms.split():
                found = by_form.get(form)
                if not found or char not in form:
                    # Some examples are extra words: without those the kanji simply has fewer examples.
                    if files or char not in form:
                        problems.append(f"kanji_n5.tsv:{n} example {form} for {char} is not a word in the app")
                    continue
                w = found[0]
                uses.append({"kanji": form, "kana": w["kana"], "en": w["en"], "say": w.get("say") or w["kanji"] or w["kana"]})
            words[wid] = {
                "id": wid, "kana": readings, "kanji": char, "en": en, "pos": None, "ex": None,
                "kind": "kanji",
                # The voice reads the readings one after the other, okurigana included: たべる、しょく.
                "say": "、".join(re.sub(r"[()]", "", x) for x in readings.split("・")),
                "uses": uses,
            }
            kanji_ids.append(wid)
        if kanji_ids:
            lists.append({"id": "kanji_n5", "title": "N5 kanji", "kana": "かんじ", "section": "kanji",
                          "symbol": "book.closed.fill", "color": "teal", "words": kanji_ids})

    used = {wid for l in lists for wid in l["words"]}
    out_words = []
    for w in words.values():
        if w["id"] not in used:
            continue
        w = {k: v for k, v in w.items() if v not in (None, [])}
        out_words.append(w)

    new_ids = dict.fromkeys(w["id"] for w in out_words)

    # Which words each example sentence uses (Tools/sentence_words.py). A sentence that has changed
    # since that tool ran gets nothing, and "Japanese only" leaves it out until the tool runs again.
    # With extra words in the app, the file that knows them too.
    sentence_path = EXTRA / "sentence_words.json"
    if not files or not sentence_path.exists():
        sentence_path = DATA / "sentence_words.json"
    sentence_words = json.loads(sentence_path.read_text(encoding="utf-8")) if sentence_path.exists() else {}
    unmapped = 0
    for w in out_words:
        ex = w.get("ex")
        if not ex:
            continue
        entry = sentence_words.get(w["id"])
        if not entry or entry["text"] != ex["kanji"]:
            unmapped += 1
            continue
        # A word that left the app since is no longer one he can have met.
        needs = [[i for i in alternatives if i in new_ids] for alternatives in entry["needs"]]
        outside = len(entry["outside"]) + sum(1 for alternatives in needs if not alternatives)
        w["ex"] = dict(ex, needs=[a for a in needs if a], **({"outside": outside} if outside else {}))

    # Listening episodes, with the words each one uses (also from Tools/sentence_words.py).
    episodes = read_episodes(problems)
    episode_path = DATA / "episode_words.json"
    episode_words = json.loads(episode_path.read_text(encoding="utf-8")) if episode_path.exists() else {}
    unmapped_episodes = []
    for ep in episodes:
        entry = episode_words.get(ep["id"])
        if not entry or entry["texts"] != [line["text"] for line in ep["lines"]]:
            unmapped_episodes.append(ep["id"])
            continue
        needs = [[i for i in alternatives if i in new_ids] for alternatives in entry["needs"]]
        outside = len(entry["outside"]) + sum(1 for alternatives in needs if not alternatives)
        ep["needs"] = [a for a in needs if a]
        if outside:
            ep["outside"] = outside
        # The level, with the length of a line it comes from: letters of kana, without spaces and marks.
        line_kana = sum(len(KANA_LETTER.findall(line["kana"])) for line in ep["lines"]) / len(ep["lines"])
        ep["lineKana"] = round(line_kana)
        ep["level"] = episode_level(len(ep["needs"]), line_kana)
    for ep in episodes:
        # How long it plays, once every line is recorded: the files are 128 kbit/s, so size tells length.
        clips = [OUT.parent / "Audio" / f"{line['audio']}.mp3" for line in ep["lines"]]
        if all(c.exists() for c in clips):
            ep["seconds"] = round(sum(c.stat().st_size for c in clips) * 8 / 128000 + LINE_GAP * (len(clips) - 1))
        for line in ep["lines"]:
            del line["voice"]

    # A → あ shows only the English: when two words share it, a right answer can look like a miss.
    prompts = {}
    for i in {i for l in lists if l["section"] != "kanji" for i in l["words"]}:
        prompts.setdefault(words[i]["en"].lower(), []).append(words[i]["kana"])
    for en, kana in sorted(prompts.items()):
        if len(kana) > 1:
            problems.append(f"same English for {', '.join(sorted(kana))}: {en}. Say what tells them apart")

    check_ids(new_ids, renamed, allow_removed)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    payload = {"lists": lists, "words": out_words}
    if renamed:
        payload["renamed"] = renamed
    if episodes:
        payload["episodes"] = episodes
    OUT.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    n5 = sum(l.get("extrasFrom", len(l["words"])) for l in lists if l["section"] == "n5")
    print(f"N5: {n5} words in {sum(1 for l in lists if l['section'] == 'n5')} lists")
    rounds = [0, 0, 0]
    for l in lists:
        core = l.get("extrasFrom", len(l["words"]))
        extra = len(l["words"]) - core
        per = [sum(1 for wid in l["words"][:core] if words[wid].get("stage") == n) for n in (1, 2, 3)]
        for n in range(3):
            rounds[n] += per[n]
        split = f"  rounds {per[0]:>2}/{per[1]:>2}/{per[2]:>2}" if l["section"] == "n5" and stages_path.exists() else ""
        print(f"  {l['section']:<8} {l['id']:<14} {core:>3}" + split + (f" + {extra} extra" if extra else ""))
    if stages_path.exists():
        print(f"Rounds: {rounds[0]} essentials, {rounds[1]} everyday, {rounds[2]} rest of N5")
    if kanji_ids:
        print(f"Kanji: {len(kanji_ids)} in the N5 kanji list, "
              f"{sum(1 for wid in kanji_ids if not words[wid]['uses'])} without an example word")
    no_ex = sum(1 for w in words.values() if w["id"] in used and not w.get("ex") and w.get("kind") != "kanji")
    print(f"Words without an example sentence: {no_ex}")
    if unmapped:
        print(f"! {unmapped} example sentences without their word list: Japanese only in Listen leaves them out.")
        print("  Run Tools/sentence_words.py (see the top of that file).")
    for ep in episodes:
        made = sum(1 for line in ep["lines"] if (OUT.parent / "Audio" / f"{line['audio']}.mp3").exists())
        ready = (f"{len(ep['needs'])} words, about {ep['lineKana']} kana a line, level {ep['level']}"
                 if "needs" in ep else "words not worked out, so no level")
        print(f"Episode {ep['id']}: {len(ep['lines'])} lines, {ready}, {made} of {len(ep['lines'])} lines recorded")
    if unmapped_episodes:
        print(f"! Episodes without their word list ({', '.join(unmapped_episodes)}): the app can't say when you are ready for them.")
        print("  Run Tools/sentence_words.py (see the top of that file).")
    print(f"Extra words: {len(files)} files, "
          f"{stats['matched']} rows matched to N5 words, {stats['new']} extra words, {stats['kanji_cards']} single-kanji cards skipped")
    if missing_readings:
        print(f"Extra words without a reading ({len(missing_readings)}), add them to Data/extra/readings.tsv:")
        for jp, en in missing_readings:
            print(f"  {jp}\t{en}")
    for p in problems:
        print("!", p)
    print(f"Wrote {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build(allow_removed="--allow-removed" in sys.argv[1:])
