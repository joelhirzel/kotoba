#!/usr/bin/env python3
"""Checks how Tools/review.py rates the risk of a change, and what it makes of the rounds, one case each.

    Tools/checks/review_rules.py       prints what is wrong. Exit code 0 only when nothing is

A green change merges without the maintainer, so nothing may be green by mistake. The cases make small repositories in a
temp folder. The reviewer and GitHub are stand-ins: no model is asked, and nothing leaves this computer.
"""
import importlib.util
import os
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("review", Path(__file__).resolve().parents[1] / "review.py")
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)

VIEW, LIST = "Kotoba/Views/SettingsView.swift", "Kotoba/Views/WordListView.swift"
MAIN = {
    VIEW: """@AppStorage(Session.dayKey) private var dayWords = 20
Text("Words")
Text("ことば")
Button("Reset") { ask = true }
.confirmationDialog("Reset all progress?") {
    Button("Reset everything") { progress.resetAll() }
}
Row(open: true)
""",
    LIST: """let fresh = all.filter { !progress.isStarted($0.id) }
Button("Mark as known") { progress.markKnown(fresh) }
WordRow(word: word, way: facing.way(word.id, in: progress), pass: pass)
Text("\\(progress.streak) days")
""",
    "Kotoba/Views/WordRow.swift": "swipe(60)\n",
    "Kotoba/Views/ListsView.swift": "List()\n",
    "Kotoba/Views/ListenView.swift": "let toGo = words.filter { progress.isStarted($0) }.count\n",
    "Kotoba/Design/Theme.swift": "let page = 1\n",
    "Kotoba/Audio/Music.swift": "volume = 1\n",
    "Kotoba/Model/ProgressStore.swift": "save()\n",
    "KotobaUITests/SettingsTests.swift": "func testReset() {\n    tap()\n    check()\n}\n",
    "KotobaUITests/AppTest.swift": "func tap() {}\n",
    "Tools/checks/session_rules/main.swift": "check(1)\ncheck(2)\n",
    "Tools/check.sh": "all\n",
    "Data/words.tsv": "a\tb\n",
    "docs/guide.md": "A miss never shrinks a plant.\n",
    "docs/development.md": "How it works.\n",
    ".claude/skills/verify/features.md": "- Search\n",
    "AGENTS.md": "Rules\n",
}
wrong = []

# Git as it comes, whatever is set on this computer, and without waiting for the disk.
QUICK = {"user.name": "a", "user.email": "a@b", "core.fsync": "none", "init.templateDir": "", "gc.auto": "0", "advice.detachedHead": "false"}
os.environ.update({"GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_COUNT": str(len(QUICK)),
                   **{f"GIT_CONFIG_{what}_{i}": text for i, pair in enumerate(QUICK.items()) for what, text in zip(("KEY", "VALUE"), pair)}})


def git(folder, *args):
    return subprocess.run(["git", "-C", folder, *args], capture_output=True, text=True, check=True).stdout.strip()


def commit(folder, files):
    """Writes these files, with None for one that goes, and gives the commit."""
    for path, text in files.items():
        file = Path(folder) / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.unlink() if text is None else file.write_text(text, encoding="utf-8")
    git(folder, "add", "-A")
    git(folder, "commit", "-qm", "x", "--allow-empty")
    return git(folder, "rev-parse", "HEAD")


def expect(name, found, wanted):
    if found != wanted:
        wrong.append(f"{name}: {found}, not {wanted}")


def more(path, text):
    return {path: MAIN[path] + text}


def instead(path, old, new):
    assert old in MAIN[path]
    return {path: MAIN[path].replace(old, new)}


DIALOG = """.confirmationDialog("Reset all progress?") {
    Button("Reset everything") { progress.resetAll() }
}
"""
TEST, RULE = "KotobaUITests/SettingsTests.swift", "Tools/checks/session_rules/main.swift"
RISKS = [
    ("a text of a page", "green", instead(VIEW, '"Words"', '"All words"')),
    ("with a test, a line in the guide and one in the checklist", "green",
     {**instead(VIEW, '"Words"', '"All words"'), **more(TEST, "func testMore() {\n    check()\n}\n"),
      **more("docs/guide.md", "Words says All words.\n"), **more(".claude/skills/verify/features.md", "- Words\n")}),
    ("a question that moves with what it asks about", "green", {VIEW: DIALOG + MAIN[VIEW].replace(DIALOG, "")}),
    ("showing the days in a row in another way", "green", instead(LIST, "progress.streak)", "progress.streak.formatted())")),
    ("the word progress in texts and comments", "green",
     more(VIEW, 'Text("Your progress, list by list. Start the session!")\n// Today\'s session, for one.\nrouter.open(.session) // progress.\n')),
    ("a case that says if", "green", more(RULE, 'check(3, "a miss comes back if it was new") // if so\n')),
    ("looking up words on a page that saves nothing", "green", instead("Kotoba/Views/ListenView.swift", ".count", ".count + 1")),
    ("documents", "green", {**more("docs/development.md", "And why.\n"), "docs/new.md": "x\n", "README.md": "x\n"}),
    ("a new test", "green", {"KotobaUITests/NewTests.swift": "func testNew() {\n    guard ready else { return }\n}\n"}),
    ("one more case of the rules", "green", more(RULE, "check(3)\n")),
    ("nothing", "green", {}),
    ("81 lines of a page", "yellow", more("Kotoba/Views/ListsView.swift", "line()\n" * 81)),
    ("80 lines of a page", "green", more("Kotoba/Views/ListsView.swift", "line()\n" * 80)),
    ("Japanese text", "yellow", instead(VIEW, "ことば", "ことは")),
    ("a new page", "yellow", {"Kotoba/Views/NewView.swift": "Text()\n"}),
    ("a page that goes", "yellow", {"Kotoba/Views/ListsView.swift": None}),
    ("where words are answered", "yellow", instead("Kotoba/Views/WordRow.swift", "60", "40")),
    ("what all pages share", "yellow", instead("Kotoba/Design/Theme.swift", "1", "2")),
    ("sound, which no simulator can judge", "yellow", instead("Kotoba/Audio/Music.swift", "1", "2")),
    ("a rule of the guide", "yellow", instead("docs/guide.md", "never", "always")),
    ("how this very thing works", "yellow", instead("docs/development.md", "How", "Why")),
    ("a line of the checklist goes", "yellow", {".claude/skills/verify/features.md": "\n"}),
    ("a test that checks something else", "yellow", instead(TEST, "check()", "look()")),
    ("a test that stops early", "yellow", instead(TEST, "    tap()", "    return\n    tap()")),
    ("a test that is skipped", "yellow", instead(TEST, "    tap()", '    try XCTSkipIf(true, "x")\n    tap()')),
    ("a test that looks at less", "yellow", instead(TEST, "    check()", '    if !name.contains("settings") {\n    check()\n    }')),
    ("a test that lets something pass", "yellow", instead(TEST, "    tap()", "    tap()\n    return true")),
    ("what all tests share", "yellow", more("KotobaUITests/AppTest.swift", "func more() {}\n")),
    ("a test that goes", "yellow", {TEST: None}),
    ("a restore that isn't asked about any more", "yellow", {VIEW: MAIN[VIEW].replace("    Button(\"Reset everything\") { progress.resetAll() }\n", "") + 'Button("Reset everything") { progress.resetAll() }\n'}),
    ("no question any more, with the same call below", "yellow", instead(VIEW, '.confirmationDialog("Reset all progress?") {', ".swipeActions {")),
    ("other words that are played", "yellow", more("Kotoba/Views/ListenView.swift", "player.start(source, words: learning)\n")),
    ("other words for Today's words", "yellow", more("Kotoba/Views/ListenView.swift", "let today = sources.learning\n")),
    ("a speed that is set", "yellow", more("Kotoba/Views/ListenView.swift", "player.speed = 2\n")),
    ("when a tap plays", "yellow", more("Kotoba/Views/ListenView.swift", "if player.isPlaying { open() }\n")),
    ("when a page that saves shows something", "yellow", more(LIST, "if session.isDone { more() }\n")),
    ("another place to play from", "yellow", more("Kotoba/Views/ListenView.swift", "player.index = 0\n")),
    ("showing what plays", "green", more("Kotoba/Views/ListenView.swift", 'Text("The player").opacity(player.isPlaying ? 1 : 0.5)\n')),
    ("what is said", "yellow", more(LIST, "speaker.say(word.kana)\n")),
    ("other words that get marked as known", "yellow", instead(LIST, "!progress.isStarted($0.id)", "(progress.topLevel($0.id) ?? 0) < 3")),
    ("a setting that is set", "yellow", more(VIEW, "Button(a) { dayWords = 40 }\n")),
    ("a setting that is picked", "yellow", more(VIEW, "Picker(a, selection: $dayWords)\n")),
    ("a case of the rules that changes", "red", instead(RULE, "check(2)", "check(3)")),
    ("a case of the rules that isn't reached", "red", instead(RULE, "check(2)", "exit(0)\ncheck(2)")),
    ("a page that resets progress", "red", more(VIEW, "Button(a) { progress.resetAll() }\n")),
    ("the same call with something else", "red", instead(VIEW, "resetAll()", "resetAll(copy: false)")),
    ("a reset without brackets", "red", more(VIEW, "Button(a, action: progress.resetAll)\n")),
    ("words that are forgotten one by one", "red", more(LIST, "ids.forEach(progress.forget)\n")),
    ("progress that is handed on", "red", more(LIST, "pass.toggle(id, knew: true, way: .say, progress: progress)\n")),
    ("a call inside a text", "red", more(LIST, 'Text("\\(progress.forget(id))")\n')),
    ("progress of the page itself", "red", more(LIST, "self.progress.newThing()\n")),
    ("progress under another name", "red", more(LIST, "let p = progress\n")),
    ("the side a swipe counts for", "red", instead(LIST, "facing.way(word.id, in: progress)", "facing.fixedWay")),
    ("the side on a line of its own", "red", more(LIST, "way: .say,\n")),
    ("practice that counts as a review", "red", more(LIST, "var pass = Pass(session: true)\n")),
    ("a call nobody knows yet", "red", more("Kotoba/Views/ListenView.swift", "progress.newThing\n")),
    ("a new page that saves an answer", "red", {"Kotoba/Views/NewView.swift": "progress.mark(id, knew: true)\n"}),
    ("a page that sets a setting", "red", more(VIEW, "@AppStorage(\"list.size\") var size = 1\n")),
    ("how progress is saved", "red", more("Kotoba/Model/ProgressStore.swift", "x\n")),
    ("the words", "red", more("Data/words.tsv", "c\td\n")),
    ("the checks", "red", more("Tools/check.sh", "x\n")),
    ("the house rules", "red", more("AGENTS.md", "x\n")),
    ("something nobody has thought of", "red", {"Package.swift": "x\n"}),
    ("a small text and the words", "red", {**instead(VIEW, '"Words"', '"All words"'), **more("Data/words.tsv", "c\td\n")}),
]


def finding(kind):
    return {"kind": kind, "title": f"A {kind}.", "file": VIEW, "line": 1, "happens": "It happens.", "proof": "Tried."}


def pull(folder, name, steps, wanted, one_more=False):
    """Goes through the rounds of a pull request. A step is what the author changes and what the reviewer then says: the kinds of
    what it finds, with "yellow" or "red" when it raises the risk. Each has to end as wanted: exit code or "small", risk, asked or not."""
    up, main = Path(folder) / "up", Path(folder) / "main"
    up.mkdir()
    git(up, "init", "-qb", "main")
    commit(up, MAIN)
    comments, asked = [], []

    def github(path, *options, **data):
        if path.startswith("pulls/"):
            repo = {"full_name": review.REPO}
            return {"state": "open", "base": {"ref": "main"}, "head": {"repo": repo, "sha": now}, "user": {"login": owner}, "title": "x", "body": "", "html_url": "pr"}
        if path.startswith("issues/") and data:
            comments.append({"user": {"login": owner}, "body": review.json.loads(data["input"])["body"], "html_url": f"c{len(comments)}"})
            return comments[-1]
        return [comments] if path.startswith("issues/") else {}

    def ask(work, model):
        asked.append((work / "risk.md").read_text().split()[0])
        raised = [s for s in says if s in review.LEVELS]
        return {"does": "x", "findings": [finding(s) for s in says if s not in review.LEVELS], "risk": raised[0] if raised else "green",
                "risk_why": "It asks less.", "checked": [], "not_checked": [], "look_at": []}

    owner, usual = review.REPO.split("/")[0], review.run
    review.github, review.ask, review.URL = github, ask, str(up)
    review.run = lambda *args, **o: f"{owner}\n" if args[:3] == ("gh", "api", "user") else usual(*args, **o)
    review.print = lambda *args, **o: printed.append(" ".join(map(str, args)))
    git(up, "config", "uploadpack.allowAnySHA1InWant", "true")
    git(up, "checkout", "-qb", "change")
    found = []
    for i, (files, says) in enumerate(steps):
        if files == "answer":
            comments.append({"user": {"login": owner}, "body": "This one is wrong.", "html_url": "a"})
        elif files == "main":
            git(up, "checkout", "-q", "main")
            commit(up, more("Data/words.tsv", "c\td\n"))
            git(up, "checkout", "-q", "change")
            git(up, "merge", "-q", "-m", "main", "main")
            continue
        elif files == "back":
            git(up, "reset", "-q", "--hard", "HEAD~1")
        elif files is not None:
            commit(up, files)
        now, printed, before = git(up, "rev-parse", "change"), [], len(asked)
        work = Path(folder) / f"work-{i}"
        work.mkdir()
        usual("git", "clone", "-q", "-b", "main", up, work / "main")
        code = review.review(1, one_more and i == len(steps) - 1, work)
        _, result, level = printed[-1].split()
        if (code, result) not in ((0, "ok"), (1, "fix"), (3, "fix"), (1, "small")):
            wrong.append(f"{name}: {result} with exit code {code}")
        found.append((result if result == "small" else code, level, len(asked) > before))
    review.run = usual
    expect(name, found, wanted)


A, B, C, D = (instead(VIEW, '"Words"', f'"{t}"') for t in ("One", "Two", "Three", "Four"))
STORE = more("Kotoba/Model/ProgressStore.swift", "x\n")
ROUNDS = [
    ("nothing to fix", [(A, [])], [(0, "green", True)]),
    ("a note is nothing to fix", [(A, ["note"])], [(0, "green", True)]),
    ("the reviewer raises the risk", [(A, ["yellow"])], [(0, "yellow", True)]),
    ("the reviewer can't lower it", [(STORE, [])], [(0, "red", True)]),
    ("something stops it, and small things with it", [(A, ["fix", "stop"]), (B, [])], [(1, "green", True), (0, "green", True)]),
    ("small things that are fixed take no new review", [(A, ["fix"]), (B, ["stop"])], [("small", "green", True), (0, "green", False)]),
    ("a risk that was raised stays", [(A, ["fix", "yellow"]), (B, [])], [("small", "yellow", True), (0, "yellow", False)]),
    ("also when the next reviewer doesn't say so", [(A, ["stop", "yellow"]), (B, [])], [(1, "yellow", True), (0, "yellow", True)]),
    ("and for good", [(A, ["yellow"]), (B, ["fix"]), (C, []), (D, [])], [(0, "yellow", True), ("small", "yellow", True), (0, "yellow", False), (0, "yellow", True)]),
    ("a risk that came from a file goes with it", [({**A, **STORE}, ["stop"]), ({"Kotoba/Model/ProgressStore.swift": MAIN["Kotoba/Model/ProgressStore.swift"]}, [])],
     [(1, "red", True), (0, "green", True)]),
    ("something else is changed, and not what was found", [(A, ["fix"]), ({"README.md": "x\n"}, ["fix"])], [("small", "green", True), (0, "green", True)]),
    ("a fix of 20 lines", [(A, ["fix"]), ({**B, **more("Kotoba/Views/ListsView.swift", "line()\n" * 18)}, ["stop"])], [("small", "green", True), (0, "green", False)]),
    ("a fix with 21 lines of the guide is reviewed", [(A, ["fix"]), ({**B, **more("docs/guide.md", "line\n" * 19)}, ["stop"])], [("small", "green", True), (1, "green", True)]),
    ("a fix with a long case isn't", [(A, ["fix"]), ({**B, **more(RULE, "check(3)\n" * 30)}, ["stop"])], [("small", "green", True), (0, "green", False)]),
    ("a fix of 21 lines is reviewed", [(A, ["fix"]), ({**B, **more("Kotoba/Views/ListsView.swift", "line()\n" * 19)}, ["stop"])], [("small", "green", True), (1, "green", True)]),
    ("so is one that takes 21 lines away", [(more("Kotoba/Views/ListsView.swift", "line()\n" * 21), ["fix"]), ({"Kotoba/Views/ListsView.swift": MAIN["Kotoba/Views/ListsView.swift"], **A}, ["stop"])],
     [("small", "green", True), (1, "green", True)]),
    ("a fix that forgets words is reviewed", [(A, ["fix"]), ({**B, **more(LIST, "ids.forEach(progress.forget)\n")}, ["stop"])], [("small", "green", True), (1, "red", True)]),
    ("only main has moved: they are still to do", [(A, ["fix"]), ("main", []), (None, [])], [("small", "green", True), ("small", "green", False)]),
    ("an answer without a change is read by the reviewer", [(A, ["fix"]), ("answer", ["fix"])], [("small", "green", True), (0, "green", True)]),
    ("back to a commit from before the risk was raised", [(A, []), (B, ["yellow"]), ("back", [])], [(0, "green", True), (0, "yellow", True), (0, "yellow", False)]),
    ("neither fixed nor answered", [(A, ["fix"]), (None, [])], [("small", "green", True), ("small", "green", False)]),
    ("fixed by changing how progress is saved", [(A, ["fix"]), ({**B, **STORE}, ["stop"])], [("small", "green", True), (1, "red", True)]),
    ("small things after small things stay", [(STORE, ["fix"]), (more("Data/words.tsv", "e\tf\n"), ["fix"])], [("small", "red", True), (0, "red", True)]),
    ("main merged in doesn't count as a fix", [(A, ["fix"]), ("main", []), (B, ["stop"])], [("small", "green", True), (0, "green", False)]),
    ("only once: what comes after that is reviewed", [(A, ["fix"]), (B, []), (C, ["stop"])], [("small", "green", True), (0, "green", False), (1, "green", True)]),
    ("three failed rounds", [(A, ["stop"]), (B, ["stop"]), (C, ["stop"]), (D, [])], [(1, "green", True), (1, "green", True), (3, "green", True), (3, "red", False)]),
    ("small things are no failed round, and don't forgive one", [(A, ["stop"]), (B, ["fix"]), (STORE, ["stop"]), (more("Data/words.tsv", "e\tf\n"), ["stop"])],
     [(1, "green", True), ("small", "green", True), (1, "red", True), (3, "red", True)]),
    ("one more round, on the maintainer's word", [(A, ["stop"]), (B, ["stop"]), (C, ["stop"]), (D, ["fix"])],
     [(1, "green", True), (1, "green", True), (3, "green", True), ("small", "green", True)], True),
]

with tempfile.TemporaryDirectory(prefix="kotoba-review-rules-") as temp:
    git(temp, "init", "-qb", "main")
    base = commit(temp, MAIN)
    for name, wanted, files in RISKS:
        git(temp, "checkout", "-q", "--detach", base)
        head = commit(temp, files)
        expect(name, review.risk(temp, base, head)[0], wanted)
    for i, (name, steps, wanted, *one_more) in enumerate(ROUNDS):
        folder = Path(temp) / f"round-{i}"
        folder.mkdir()
        pull(folder, name, steps, wanted, *one_more)

print("\n".join(f"FAIL {w}" for w in wrong) or f"{len(RISKS) + len(ROUNDS)} cases, nothing wrong")
sys.exit(1 if wrong else 0)
