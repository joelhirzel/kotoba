#!/usr/bin/env python3
"""Puts the app into a known state in the simulator "Kotoba checks", and shows what it has saved.

    python3 Tools/ui/state.py prepare weeks     build, install, and start from this state (see STATES)
    python3 Tools/ui/state.py prepare weeks --no-build
    python3 Tools/ui/state.py saved             the words whose progress differs from the prepared state
    python3 Tools/ui/state.py saved 食べる       one word, by kana, kanji or English

It doesn't open the app: that is up to whoever looks at it. Prepare again to go back to the start.
"""
import json
import random
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "build" / "check"
APP = "com.joelhirzel.kotoba"
START = OUT / "state.json"
LEVELS = ["seed", "sprout", "young plant", "bud", "flower", "full bloom"]

STATES = {
    "empty": "a new phone: nothing started, the swipe is shown once",
    "day": "ten words a day: eight reviews are due, so two new words, and a last page",
    "weeks": "after some weeks: 180 words and kanji of every size, a few of them due",
    "months": "ten weeks of learning with their log, some days without: for the Progress page",
    "behind": "back after a break: 60 words due, some missed at their last review",
}


def run(*args):
    return subprocess.run(args, capture_output=True, text=True)


def simctl(*args):
    done = run("xcrun", "simctl", *args)
    if done.returncode:
        sys.exit(f"simctl {args[0]}: {done.stderr.strip()}")
    return done.stdout.strip()


def device():
    return run(sys.executable, str(ROOT / "Tools/ui/simulator.py")).stdout.strip()


def content():
    return json.loads((ROOT / "Kotoba/Resources/content.json").read_text(encoding="utf-8"))


def midnight(days):
    """The start of a day in this time zone, as the app writes it."""
    day = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0) + timedelta(days=days)
    return day.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def side(level, due, recovering=False):
    wait = [1, 3, 8, 20, 50, 125][level]
    seen = midnight(min(due - wait, -1))
    return {"level": level, "wait": wait, "due": midnight(due), "started": midnight(-60), "last": seen, "reviewed": seen,
            "reviews": level + 1, "lapses": int(recovering), "recovering": recovering, "recent": [not recovering]}


def words(state):
    """Word id → its two sides, あ → A and A → あ."""
    lists = {l["id"]: l["words"] for l in content()["lists"]}
    if state == "day":
        return {w: (side(2, 0),) * 2 for w in lists["greetings"][:8]}
    if state == "weeks":
        out = {}
        for n, name in enumerate(["greetings", "people", "family", "numbers", "time", "food", "verbs_daily", "home", "kanji_n5"]):
            for i, w in enumerate(lists[name][:24 - n]):
                out[w] = (side(max(5 - n // 2 - i // 8, 0), 0 if i % 6 == 0 else 2 + i % 5),) * 2
        return out
    if state == "behind":
        late = (lists["greetings"] + lists["people"] + lists["food"])[:60]
        # A → あ missed the last time, so that side came due a day after the other.
        return {w: (side(i % 5, -(i % 9) - 1), side(i % 5, -(i % 9), recovering=i % 7 == 0)) for i, w in enumerate(late)}
    return {}


def months():
    """Ten weeks, one day after the other: up to five new words and the due ones, some days without. Returns the two
    sides of each word, the log of each day and the study time."""
    dice = random.Random(13)
    path = [w for l in content()["lists"] if l["id"] != "kanji_n5" for w in l["words"][:12]]
    plants, logs, study = {}, {}, {}
    for day in range(-70, 0):
        if dice.random() < 0.15:
            continue
        due = [w for w, p in plants.items() if p["next"] <= day][:20]
        new = path[len(plants):][:min(20 - len(due), dice.choice([3, 5, 5, 5]))]
        answers = {}
        for w in due:
            p = plants[w]
            answers[w] = knew = dice.random() < 0.88
            p["reviews"] += 1
            if not knew:
                p.update(wait=max(p["wait"] // 2, 1), recovering=True, lapses=p["lapses"] + 1)
            elif p["recovering"]:
                p["recovering"] = False
            else:
                p.update(level=min(p["level"] + 1, 5), wait=-(-p["wait"] * 5 // 2))
            p.update(seen=day, next=day + (p["wait"] if knew else 1), recent=(p["recent"] + [knew])[-3:])
        for w in new:
            plants[w] = {"level": 0, "wait": 1, "next": day + 1, "began": day, "seen": day, "reviews": 0, "lapses": 0, "recovering": False, "recent": []}
        key = (datetime.now() + timedelta(days=day)).strftime("%Y-%m-%d")
        logs[key] = {"results": answers, "sayResults": answers, "added": len(new), "practised": 4 * len(new)}
        study[key] = {"words": 30.0 * len(due) + 60 * len(new), "listening": dice.choice([0, 0, 300, 900])}
    sides = {w: {"level": p["level"], "wait": p["wait"], "due": midnight(p["next"]), "started": midnight(p["began"]), "last": midnight(p["seen"]),
                 "reviewed": midnight(p["seen"]) if p["reviews"] else None, "reviews": p["reviews"], "lapses": p["lapses"],
                 "recovering": p["recovering"], "recent": p["recent"]} for w, p in plants.items()}
    return {w: (s, s) for w, s in sides.items()}, logs, study


def support(udid):
    return Path(simctl("get_app_container", udid, APP, "data")) / "Library/Application Support"


def prepare(state, build):
    if state not in STATES:
        sys.exit("States:\n" + "\n".join(f"  {k:<8} {v}" for k, v in STATES.items()))
    OUT.mkdir(parents=True, exist_ok=True)
    udid = device()
    if build:
        run(sys.executable, str(ROOT / "Tools/build_content.py"))
        done = run("xcodebuild", "-project", str(ROOT / "Kotoba.xcodeproj"), "-scheme", "Kotoba", "-destination", f"id={udid}",
                   "-derivedDataPath", str(OUT / "DerivedData"), "CODE_SIGNING_ALLOWED=NO", "-quiet", "build")
        if done.returncode:
            sys.exit(done.stdout[-3000:] + done.stderr[-1000:])
    run("xcrun", "simctl", "boot", udid)
    simctl("bootstatus", udid, "-b")
    # A fresh install: nothing is left from the last time, settings included.
    run("xcrun", "simctl", "uninstall", udid, APP)
    simctl("install", udid, str(OUT / "DerivedData/Build/Products/Debug-iphonesimulator/Kotoba.app"))
    # The simulator keeps the settings of an app that is gone.
    run("xcrun", "simctl", "spawn", udid, "defaults", "delete", APP)
    start, logs, study = months() if state == "months" else (words(state), {}, {})
    tracks = {"words": {w: s[0] for w, s in start.items()}, "say": {w: s[1] for w, s in start.items()}}
    folder = support(udid)
    folder.mkdir(parents=True, exist_ok=True)
    if start:
        text = json.dumps({"version": 3, **tracks, "days": logs}, ensure_ascii=False)
        (folder / "progress.json").write_text(text, encoding="utf-8")
        simctl("spawn", udid, "defaults", "write", APP, "swipe.shown", "-bool", "YES")
    if study:
        (folder / "study.json").write_text(json.dumps(study), encoding="utf-8")
    if state == "day":
        simctl("spawn", udid, "defaults", "write", APP, "day.words", "-int", "10")
    START.write_text(json.dumps({"state": state, **tracks}, ensure_ascii=False), encoding="utf-8")
    print(f"Ready: {STATES[state]}\nSimulator: Kotoba checks, {udid}\nApp: {APP}\nSaved progress: {folder / 'progress.json'}")


def describe(p):
    if not p:
        return "not started"
    due = datetime.strptime(p["due"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).astimezone()
    days = (due.date() - datetime.now().date()).days
    return f"{LEVELS[p['level']]}, wait {p.get('wait', '?')}, due in {days} days" + (", missed last time" if p.get("recovering") else "")


def saved(find):
    file = support(device()) / "progress.json"
    now = json.loads(file.read_text(encoding="utf-8")) if file.exists() else {"words": {}, "say": {}}
    before = json.loads(START.read_text(encoding="utf-8")) if START.exists() else {"words": {}, "say": {}}
    names = {w["id"]: w for w in content()["words"]}
    ids = [w for w in names if any(w in side for side in (now["words"], now["say"], before["words"]))]
    if find:
        ids = [w for w in names if find in (names[w]["kana"], names[w].get("kanji")) or find.lower() in names[w]["en"].lower()]
    else:
        ids = [w for w in ids if any(describe(now[t].get(w)) != describe(before[t].get(w)) for t in ("words", "say"))]
    print(f"{len(now['words'])} words started, {len(ids)} " + ("found" if find else "different from the prepared state"))
    for w in ids[:40]:
        print(f"{w}  ({names[w]['en']})")
        for name, track in (("あ → A", "words"), ("A → あ", "say")):
            print(f"    {name}  {describe(before[track].get(w))}  ⇒  {describe(now[track].get(w))}")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if args[:1] == ["prepare"]:
        prepare(args[1] if len(args) > 1 else "", "--no-build" not in sys.argv)
    elif args[:1] == ["saved"]:
        saved(args[1] if len(args) > 1 else None)
    else:
        sys.exit(__doc__)
