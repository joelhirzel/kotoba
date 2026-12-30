#!/usr/bin/env python3
"""Has another model review a pull request and writes under it what it found.

    Tools/review.py 12                review pull request 12, post the result and set its status "review"
    Tools/review.py 12 --one-more     another round after three failed ones: only when the maintainer says so
    Tools/review.py --local [folder]  review the last commits of a checkout against main, and only print the result

Exit code 0: nothing to fix. 1: something to fix. 2: no review came about. 3: three rounds failed, the maintainer decides.
The last line is for the factory: VERDICT, then ok, small or fix, then the risk. "small" is exit code 1 as well, but no failed round.

The reviewer is Codex, because the changes are written with Claude. It works on copies in a temp folder, without network
and without a view of the home folder. What it goes by is in Tools/review/instructions.md: for a pull request as it is on
main, with --local as it is beside this file.
"""
import fcntl
import filecmp
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent
OWN = Path(__file__).resolve().parent / "review"
REPO = "joelhirzel/kotoba"
URL = f"https://github.com/{REPO}"
MODEL, EFFORT = "gpt-6.2-sol", "high"
# The stronger model reviews the files where a mistake is most likely to cost people their progress or to teach them a
# wrong word: those that save, grade and plan it, the views that tell them to, and the words with their ids.
CAREFUL = "gpt-6.3-astra"
CAREFUL_FILES = r"Kotoba/(App|Model)/.*|Kotoba/Views/(TodayView|SessionView|WordListView|WordRow|SettingsView)\.swift|Data/.*|Tools/build_content\.py"
MINUTES = 40
ROUNDS = 3
# The commit, what came of it, its risk, and how far the reviewer has raised that.
MARK = re.compile(r"<!-- kotoba-review ([0-9a-f]{40}) (fix|small|ok)(?: (green|yellow|red))?(?: raised to (yellow|red))? -->")

# What a change touches decides who has to look at it, not what its author calls it. The highest of all changed files counts.
# Green merges by itself. Yellow and red wait for the maintainer, and red gets the longest look at the app.
LEVELS = ("green", "yellow", "red")
SMALL = 80  # lines of the app, added and removed. With more it is no small change
FIX = 20  # lines of anything, for what nobody reviews because it only mends small things that a review has found
TEXTS = r"docs/.*|README\.md|\.claude/skills/verify/features\.md"
RULES = r"docs/(guide|development)\.md|\.claude/skills/verify/features\.md"  # what a change is held against
CASES = r"KotobaUITests/.*\.swift|Tools/checks/session_rules/main\.swift"
HELPERS = r"KotobaUITests/AppTest\.swift"  # what all tests share
SCREENS = r"Kotoba/Views/[^/]+\.swift"
ANSWERS = r"Kotoba/Views/(SessionView|WordRow)\.swift"  # a swipe there is an answer
SHARED = r"Kotoba/(Views|Design|Audio|Assets\.xcassets)/.*"
# A line that can end a test early or keep a part of it from running.
OFF = re.compile(r"XCTSkip|XCTExpectFailure|continueAfterFailure|\breturn\s*(true|false)?\s*[;}]?\s*(//.*)?$|\b(guard|if|continue|break)\b|#if|/\*|\bexit\(")
JAPANESE = re.compile(r"[\u3040-\u30ff\u3400-\u9fff]+")

# What a line of a view has to do with saved progress. Everything counts but what is known to be harmless: a name that is new
# or was forgotten here makes a change red, and not green.
SHOWN = re.compile(r"\b(progress\.(startedCount|streak|nextReviewText|lastSeenText|loadProblem)|session\.(walked|share|doneRounds|isDone)|pass\.isOpen)\b"
                   r"|@Environment\([^)]*\)\s*(private\s+)?var\s+\w+")
# Looked up word by word. Harmless too, unless the page saves something: it can decide for which words.
ASKED = re.compile(r"\b(progress\.(isStarted|level|topLevel|records|wasAnsweredToday)|session\.hasMore|pass\.marks)\b")
SAVES = re.compile(r"(?<![(\s,\[]\.)\b(progress|session|store|pass|goal)\b([?!]?\.\w|\s*([,):\]}]|$))|\b(Pass|Session|Goal|Way|ProgressStore)\b\s*[.(]"
                   r"|\b(way|knew):|\.(way|fixedWay|forget|undo)\b|AppStorage|UserDefaults|FileManager|\.write\(")
KEPT = re.compile(r"AppStorage(?:\([^)]*\))?\s+(?:private\s+)?var\s+(\w+)")  # a setting, by the name it has in a view
CONDITION = re.compile(r"\b(if|guard|else|while|switch|case|where)\b")  # there, what is only shown decides something
QUESTION = re.compile(r"\b(confirmationDialog|alert)\(")
# What is played and said, which nobody who checks a change can hear. Everything about the player but what a page only shows.
HEARD = re.compile(r"\bspeaker\b|\bspeech|\bListenSources\b|\bsources\.|\bplayer\b(?!\.(isPlaying|isDrill|hasQueue|current|currentLine|index|count|unit|step"
                   r"|source|episode|sentencesOnly|hidesAnswer|sleepEnd)\b(?!\s*=[^=]))")


class NoReview(Exception):
    pass


def run(*args, **options):
    done = subprocess.run([str(a) for a in args], capture_output=True, text=True, **options)
    if done.returncode:
        raise NoReview(f"{' '.join(str(a) for a in args[:4])}: {done.stderr.strip()[-600:]}")
    return done.stdout


def github(path, *options, **more):
    return json.loads(run("gh", "api", f"repos/{REPO}/{path}", *options, **more))


def changed(folder, base, head="HEAD"):
    """Each changed file with what happened to it: A for added, M, D. Without renames: a moved file counts at both places."""
    parts = run("git", "-C", folder, "diff", "--name-status", "--no-renames", "-z", base, head).split("\0")
    return list(zip(parts[::2], parts[1::2]))


def added_and_removed(folder, base, head, path):
    """The lines of a file that came and that went. None for one that isn't text."""
    diff = run("git", "-C", folder, "diff", "--no-renames", "--no-color", "--no-ext-diff", "--unified=0", base, head, "--", f":(literal){path}")
    if "\n@@" not in diff:
        return [], []
    body = diff[diff.index("\n@@"):].split("\n")
    return [l[1:].strip() for l in body if l.startswith("+")], [l[1:].strip() for l in body if l.startswith("-")]


def reviewer(folder, base):
    """The model for this change, by the files it touches."""
    return CAREFUL if any(re.fullmatch(CAREFUL_FILES, path) for _, path in changed(folder, base)) else MODEL


def code(line):
    """A line without its texts and its comment, when it is simple enough to tell them apart. Or as it is."""
    if line.startswith("//"):
        return ""
    if "\\" in line or line.count('"') % 2:
        return line
    return re.sub(r"//.*", "", re.sub(r'"[^"]*"', '""', line))


def heard(line):
    """Whether a line has to do with what is played or said."""
    line = code(line)
    return bool(HEARD.search(line) or "player" in line and CONDITION.search(line))


def saving(folder, base, head, path, added, removed):
    """What a change to a view does about saved progress: a level and why, or None."""
    def about(lines, *harmless):
        """The lines that have to do with it, when what is harmless doesn't count."""
        def left(line):
            line = code(line)
            for pattern in harmless if ASKED in harmless or not CONDITION.search(line) else ():
                line = pattern.sub("", line)
            return line
        return Counter(l for l in lines if SAVES.search(left(l)))

    now, before = about(added, SHOWN, ASKED), about(removed, SHOWN, ASKED)
    if now != before:
        return "red", "does something else with progress"
    questions = [{l for l in lines if QUESTION.search(l)} for lines in (added, removed)]
    if questions[0] != questions[1] or (now and not questions[0]):
        return "yellow", "asks something else first, or nothing"
    whole = [subprocess.run(["git", "-C", folder, "show", f"{at}:{path}"], capture_output=True, text=True).stdout.split("\n") for at in (base, head)]
    if any(about(lines, SHOWN, ASKED) for lines in whole) and about(added, SHOWN) != about(removed, SHOWN):
        return "yellow", "looks at other words, and saves something"
    kept = "|".join({name for lines in whole for l in lines for name in KEPT.findall(l)})
    if kept:
        sets = re.compile(rf"\$({kept})\b|\b({kept})\s*([-+]?=(?!=)|\.toggle\()")
        if Counter(l for l in added if sets.search(l)) != Counter(l for l in removed if sets.search(l)):
            return "yellow", "sets a setting"
    return None


def size(folder, base, head="HEAD"):
    """How many lines come and go. Tests and cases that are added don't count: a finding often asks for one."""
    count = 0
    for _, path in changed(folder, base, head):
        added, removed = added_and_removed(folder, base, head, path)
        count += len(removed) + (0 if re.fullmatch(CASES, path) else len(added))
    return count


def risk(folder, base, head="HEAD"):
    """How much can go wrong, one of LEVELS, and what makes it so. Whatever isn't known here is red."""
    found, app = [], 0
    for kind, path in changed(folder, base, head):
        added, removed = added_and_removed(folder, base, head, path)
        if kind not in ("A", "M", "D"):
            found.append(("red", f"`{path}`"))  # a link where a file was, for one
        elif re.fullmatch(TEXTS, path):
            if re.fullmatch(RULES, path) and removed:
                found.append(("yellow", f"`{path}`: a rule reads differently"))
        elif re.fullmatch(CASES, path):
            # A bug that is fixed gets a case, so adding one has to be fine. Whoever takes one away is asked.
            if kind == "D" or removed or (kind == "M" and (re.fullmatch(HELPERS, path) or any(OFF.search(code(l)) for l in added))):
                found.append(("red" if path.startswith("Tools/") else "yellow", f"`{path}`: a check that was there changes"))
        elif re.fullmatch(SHARED, path):
            app += len(added) + len(removed)
            saves = saving(folder, base, head, path, added, removed)
            if saves:
                found.append((saves[0], f"`{path}`: {saves[1]}"))
            elif kind != "M":
                found.append(("yellow", f"`{path}`: {'new' if kind == 'A' else 'gone'}"))
            elif re.fullmatch(ANSWERS, path):
                found.append(("yellow", f"`{path}`: words are answered there"))
            elif not re.fullmatch(SCREENS, path):
                found.append(("yellow", f"`{path}`: every page shares it"))
            elif Counter(filter(heard, added)) != Counter(filter(heard, removed)):
                found.append(("yellow", f"`{path}`: plays something else"))
            elif Counter(JAPANESE.findall("\n".join(added))) != Counter(JAPANESE.findall("\n".join(removed))):
                found.append(("yellow", f"`{path}`: Japanese text"))
        else:
            found.append(("red", f"`{path}`"))
    if app > SMALL:
        found.append(("yellow", f"{app} lines of the app"))
    level = max((l for l, _ in found), key=LEVELS.index, default="green")
    return level, [why for l, why in found if l == level]


def with_main(folder, commit, base):
    """An earlier commit as it is with this state of main merged in, so that only what the author did is left to compare.
    None when git can't tell."""
    merged = subprocess.run(["git", "-C", folder, "merge-tree", "--write-tree", commit, base], capture_output=True, text=True)
    return merged.stdout.split()[0] if merged.returncode == 0 else None


def ask(work, model):
    """Lets the reviewer loose on the copies in this folder and returns its answer."""
    codex = shutil.which("codex")
    if not codex:
        raise NoReview("The reviewer needs codex on this Mac.")
    codex, home = Path(codex).resolve(), Path.home().resolve()
    # The reviewer has to read the folder Codex is in. In the home folder that is only fine when nothing else is there.
    if codex.is_relative_to(home) and not codex.is_relative_to(home / ".codex/packages"):
        raise NoReview(f"Codex is in {codex.parent}. Opening that to the reviewer could open private files. Install it with its own installer.")
    # It reads the system and writes in its folder. The home folder is closed, but for Codex itself.
    files = {":root": "read", ":project_roots": {".": "write"}, str(home): "none", str(codex.parent.parent): "read"}
    # Xcode's tools by their real paths: the ones in /usr/bin look them up first, which the sandbox makes slow and noisy.
    xcode = run("xcode-select", "-p").strip()
    shell = {"inherit": "core", "set": {"PATH": f"{work}/bin:{xcode}/usr/bin:/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": f"{work}/temp",
                                        "DEVELOPER_DIR": xcode, "SDKROOT": run("xcrun", "--sdk", "macosx", "--show-sdk-path").strip(),
                                        "GIT_CONFIG_GLOBAL": "/dev/null"}}

    def toml(value):
        if isinstance(value, dict):
            return "{" + ",".join(f"{json.dumps(k)}={toml(v)}" for k, v in value.items()) + "}"
        return json.dumps(value)

    settings = {"default_permissions": "review", "permissions.review.filesystem": files, "approval_policy": "never",
                "allow_login_shell": False, "shell_environment_policy": shell}
    command = [codex, "exec", "--ignore-user-config", "--ephemeral", "--skip-git-repo-check", "--color", "never",
               "--web-search", "disabled", "--no-subagents", "--no-read-memories"]
    for feature in ("apps", "plugins", "image_generation", "goals", "multi_agent"):
        command += ["--disable", feature]
    for name, value in settings.items():
        command += ["-c", f"{name}={toml(value)}"]
    # The answer lands beside its folder, where only Codex itself can write.
    with tempfile.TemporaryDirectory(prefix="kotoba-answer-") as temp:
        answer = Path(temp) / "answer.json"
        command += ["-m", model, "--effort", EFFORT, "--output-schema", OWN / "answer.json", "-o", answer, "-"]
        try:
            done = subprocess.run([str(c) for c in command], cwd=work, input=(OWN / "instructions.md").read_text(encoding="utf-8"),
                                  capture_output=True, text=True, timeout=MINUTES * 60, env={**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null"})
        except subprocess.TimeoutExpired:
            raise NoReview(f"The reviewer took more than {MINUTES} minutes.")
        if done.returncode or not answer.exists():
            raise NoReview(f"The reviewer gave no answer (exit code {done.returncode}):\n{done.stderr[-1500:]}")
        return json.loads(answer.read_text(encoding="utf-8"))


def prepare(work, base, raised=None):
    """What the reviewer finds beside the two copies. Gives the risk of the change as well."""
    (work / "temp").mkdir()
    (work / "bin").mkdir()
    shutil.copy(OWN / "swiftc", work / "bin")
    diff = run("git", "-C", work / "change", "diff", base, "HEAD")
    if not diff:
        raise NoReview("There is no difference to main.")
    (work / "change.diff").write_text(diff, encoding="utf-8")
    level, why = higher(*risk(work / "change", base), raised)
    (work / "risk.md").write_text("\n- ".join([level, *why]) + "\n", encoding="utf-8")
    return level, why


def higher(level, why, raised, reason="the reviewer raised it in an earlier round"):
    """The reviewer can raise the risk, never lower it."""
    if not raised or LEVELS.index(raised) <= LEVELS.index(level):
        return level, why
    return raised, [reason]


def verdict(answer, again):
    """fix: something stops the change. small: it only has small things. `again`: that was so the last time, too, and then
    what is left of them stays. Or there would always be one more."""
    kinds = {f["kind"] for f in answer["findings"]}
    return "fix" if "stop" in kinds else "small" if "fix" in kinds and not again else "ok"


def mark(commit, result, level, raised):
    return f"<!-- kotoba-review {commit} {result} {level}{f' raised to {raised}' if raised else ''} -->"


def report(answer, model, commit, base, level, why, number_of_round, work, raised=None, again=False):
    """The text, what came of it, and the risk. `level` is the risk so far, and `raised` how far a reviewer has raised it before."""
    if LEVELS.index(answer["risk"]) > LEVELS.index(level):
        raised = answer["risk"]
        level, why = higher(level, why, raised, f"the reviewer: {answer['risk_why'].strip()}")
    stops, small, notes = ([f for f in answer["findings"] if f["kind"] == kind] for kind in ("stop", "fix", "note"))
    result = verdict(answer, again)

    def text(value):
        value = re.sub(rf"({re.escape(str(work))}/)?\b(change|main)/(?=(Kotoba|KotobaUITests|Tools|Data|docs)/)", "", value.strip())
        value = value.replace(f"{work}/", "").replace(str(Path.home()), "~")
        # A comment can call people and link to other pull requests. The reviewer has no reason to.
        return re.sub(r"(?<![\w`])([@#])(?=\w)", "\\1\u200b", value)

    def place(finding):
        path = finding["file"].removeprefix("change/")
        gone = subprocess.run(["git", "-C", work / "change", "cat-file", "-e", f"{commit}:{path}"], capture_output=True).returncode
        return f"[{path}:{finding['line']}]({URL}/blob/{base if gone else commit}/{quote(path)}#L{finding['line']})"

    def lines(items):
        return "\n".join(f"- {text(i)}" for i in items)

    title = {"fix": f"{len(stops)} {'thing stops' if len(stops) == 1 else 'things stop'} it", "small": "only small things to fix",
             "ok": "small things stay" if small else "nothing to fix"}[result]
    reasons = "; ".join(text(w) for w in why[:4]) + (f"; and {len(why) - 4} more" if len(why) > 4 else "")
    parts = [mark(commit, result, level, raised),
             f"## Review: {title}",
             f"Commit {commit[:7]}, round {number_of_round}, by {model}, which didn't write the change. "
             f"Risk: **{level}**{f' ({reasons})' if reasons else ''}.",
             text(answer["does"])]

    def full(findings, first):
        for i, f in enumerate(findings, first):
            parts.append(f"### {i}. {text(f['title'])}\n\n{place(f)}\n\n{text(f['happens'])}\n\n**How it was found:** {text(f['proof'])}")

    full(stops, 1)
    if small:
        parts.append("**Small things**, which don't stop it:")
        full(small, len(stops) + 1)
    if notes:
        parts.append("### Worth knowing\n\n" + "\n".join(f"- **{text(f['title'])}** {place(f)}: {text(f['happens'])}" for f in notes))
    if answer["look_at"]:
        parts.append("### To try in the app\n\n" + lines(answer["look_at"]))
    parts.append("<details><summary>What was checked</summary>\n\n" + lines(answer["checked"]) + "\n\n</details>")
    if answer["not_checked"]:
        parts.append("<details><summary>What wasn't checked</summary>\n\n" + lines(answer["not_checked"]) + "\n\n</details>")
    return "\n\n".join(parts), result, level


def local(folder):
    folder = Path(folder).resolve()
    with tempfile.TemporaryDirectory(prefix="kotoba-review-") as temp:
        work = Path(temp).resolve()
        run("git", "clone", "-q", "--no-hardlinks", folder, work / "change")
        base = run("git", "-C", folder, "merge-base", "origin/main", "HEAD").strip()
        commit = run("git", "-C", folder, "rev-parse", "HEAD").strip()
        run("git", "clone", "-q", work / "change", work / "main")
        run("git", "-C", work / "main", "checkout", "-q", "--detach", base)
        level, why = prepare(work, base)
        about = run("git", "-C", folder, "log", "--reverse", "--format=%s%n%n%b", f"{base}..HEAD")
        (work / "about.md").write_text(about, encoding="utf-8")
        model = reviewer(work / "change", base)
        text, result, _ = report(ask(work, model), model, commit, base, level, why, 1, work)
    print(text)
    return 0 if result == "ok" else 1


def pull_request(number, one_more):
    global OWN
    # One at a time: two runs would review the same commit twice and overwrite each other's status.
    with open("/tmp/kotoba-review.lock", "a") as lock, tempfile.TemporaryDirectory(prefix="kotoba-review-") as temp:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise NoReview("Another review is running on this Mac.")
        work = Path(temp).resolve()
        run("git", "clone", "-q", URL, work / "main")
        # Before anything is decided: this has to be the reviewer from main, not one that came with a change.
        theirs = work / "main" / "Tools"
        if not (theirs / "review.py").is_file():
            raise NoReview("main has no reviewer yet.")
        OWN = theirs / "review"
        if not filecmp.cmp(theirs / "review.py", __file__, shallow=False):
            print("This checkout has another reviewer than main. Using the one from main.", flush=True)
            fcntl.flock(lock, fcntl.LOCK_UN)
            return subprocess.run([sys.executable, theirs / "review.py", *sys.argv[1:]]).returncode
        return review(number, one_more, work)


def review(number, one_more, work):
    owner = REPO.split("/")[0]
    if run("gh", "api", "user", "--jq", ".login").strip() != owner:
        raise NoReview(f"gh has to be signed in as {owner}: only that account's reviews count.")
    pr = github(f"pulls/{number}")
    # The reviewer runs what is in the change. That is only for changes from this repository, by the maintainer's account.
    if pr["state"] != "open" or pr["base"]["ref"] != "main":
        raise NoReview("Only an open pull request to main is reviewed.")
    if (pr["head"]["repo"] or {}).get("full_name") != REPO or pr["user"]["login"] != owner:
        raise NoReview("This comes from someone else. The maintainer looks at it first, no agent runs it.")
    commit = pr["head"]["sha"]

    comments = [c for page in github(f"issues/{number}/comments", "--paginate", "--slurp") for c in page if c["user"]["login"] == owner]
    rounds = [MARK.match(c["body"]) for c in comments]  # None for a comment that is no review
    results = [r[2] for r in rounds if r]
    failed = results[max((i for i, r in enumerate(results, 1) if r == "ok"), default=0):].count("fix")
    again = results[-1:] == ["small"]
    one_more = one_more and failed >= ROUNDS

    def status(state, description, url=None):
        fields = {"state": state, "context": "review", "description": description[:140], "target_url": url or pr["html_url"]}
        github(f"statuses/{commit}", *(x for k, v in fields.items() for x in ("-f", f"{k}={v}")))

    def end(result, url, level):
        """The status that goes with a review, the last line, and the exit code. `failed` counts this review too."""
        if result == "fix" and failed >= ROUNDS:
            print(f"{failed} rounds failed. Stop here and tell the maintainer what the reviewer and you disagree on.")
        print(f"VERDICT {result} {level}")
        if result != "fix":
            status(*(("success", "Nothing to fix") if result == "ok" else ("pending", "Only small things to fix")), url)
            return 0 if result == "ok" else 1
        status("failure", f"{failed} rounds failed: the maintainer decides" if failed >= ROUNDS else "Something to fix", url)
        return 3 if failed >= ROUNDS else 1

    raised = max((r[4] for r in rounds if r and r[4]), key=LEVELS.index, default=None)
    last = max((i for i, r in enumerate(rounds) if r and r[1] == commit), default=None)
    if last is not None and all(rounds[last:]) and not one_more:
        print(f"This commit has been reviewed, and nothing was said since: {comments[last]['html_url']}")
        return end(rounds[last][2], comments[last]["html_url"], higher(rounds[last][3] or "red", [], raised)[0])
    if failed >= ROUNDS and not one_more and not again:
        return end("fix", pr["html_url"], "red")

    run("git", "clone", "-q", work / "main", work / "change")
    run("git", "-C", work / "change", "fetch", "-q", URL, commit)
    run("git", "-C", work / "change", "checkout", "-q", "--detach", commit)
    base = run("git", "-C", work / "change", "merge-base", "origin/main", commit).strip()
    level, why = prepare(work, base, raised)
    (work / "about.md").write_text(f"# {pr['title']}\n\n{pr['body'] or ''}\n", encoding="utf-8")
    if results:
        (work / "earlier.md").write_text("\n\n---\n\n".join(c["body"] for c in comments), encoding="utf-8")
        for r in filter(None, rounds):  # gone from the branch after a rebase, but GitHub still has them
            subprocess.run(["git", "-C", work / "change", "fetch", "-q", URL, r[1]], capture_output=True)

    def post(text):
        return github(f"issues/{number}/comments", "--input", "-", input=json.dumps({"body": text}))["html_url"]

    if again:
        # The small things have been seen to. Only when that was more than a small change does it take another review.
        at, reviewed = [(r, c) for r, c in zip(rounds, comments) if r][-1]
        before = with_main(work / "change", at[1], base)
        mended = changed(work / "change", before) if before else None
        if mended == [] and not any(r is None for r in rounds[rounds.index(at) + 1:]):
            print(f"Nothing was done about the last review, and nothing was said: {reviewed['html_url']}")
            return end("small", reviewed["html_url"], level)
        # An answer without a change is for the reviewer to read, and so is a change that leaves out a file with a finding.
        named = set(re.findall(r"^\[(.+):\d+\]\(", reviewed["body"], re.M))
        if mended and named <= {path for _, path in mended} and size(work / "change", before) <= FIX and risk(work / "change", before)[0] == "green":
            text = (f"{mark(commit, 'ok', level, raised)}\n\n## Review: the small things are done\n\n"
                    f"Commit {commit[:7]}, round {len(results) + 1}. Risk: **{level}**.\n\n"
                    f"Little has changed since [the review]({reviewed['html_url']}) of {at[1][:7]}, and nothing that has to be reviewed again. "
                    f"So nobody has: [what has changed]({URL}/compare/{at[1]}..{commit}).")
            url = post(text)
            print(f"{text}\n\n{url}")
            return end("ok", url, level)

    model = reviewer(work / "change", base)
    status("pending", f"Round {len(results) + 1} is running")
    try:
        text, result, level = report(ask(work, model), model, commit, base, level, why, len(results) + 1, work, raised, again)
        url = post(text)
    except BaseException:
        status("error", "No review came about")  # why is for the terminal: it can name private paths
        raise
    print(f"{text}\n\n{url}")
    failed += result == "fix"
    return end(result, url, level)


def main():
    args = sys.argv[1:]
    try:
        if args and args[0] == "--local" and len(args) <= 2:
            return local(args[1] if len(args) == 2 else ROOT)
        if args and args[0].isdigit() and args[1:] in ([], ["--one-more"]):
            return pull_request(int(args[0]), "--one-more" in args)
    except (NoReview, OSError, ValueError) as problem:
        print(problem, file=sys.stderr)
        return 2
    print(__doc__.strip())
    return 2


if __name__ == "__main__":
    sys.exit(main())
