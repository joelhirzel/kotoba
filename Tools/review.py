#!/usr/bin/env python3
"""Has another model review a pull request and writes under it what it found.

    Tools/review.py 12                review pull request 12, post the result and set its status "review"
    Tools/review.py 12 --one-more     another round after three failed ones: only when the maintainer says so
    Tools/review.py --local [folder]  review the last commits of a checkout against main, and only print the result

Exit code 0: nothing to fix. 1: something to fix. 2: no review came about. 3: three rounds failed, the maintainer decides.

The reviewer is Codex, because the changes are written with Claude. It works on copies in a temp folder, without network
and without a view of the home folder. What it goes by is in Tools/review/instructions.md, always as it is on main.
"""
import filecmp
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OWN = Path(__file__).resolve().parent / "review"
REPO = "joelhirzel/kotoba"
URL = f"https://github.com/{REPO}"
MODEL, EFFORT = "gpt-6.3-astra", "high"
MINUTES = 40
ROUNDS = 3
MARK = re.compile(r"<!-- kotoba-review ([0-9a-f]{40}) (fix|ok) -->")

# What a change touches decides how much can go wrong, not what its author calls it. The first line that fits counts,
# and what no line knows is high.
RISKS = [
    ("medium", r"docs/guide\.md"),  # the rules every review goes by
    ("low", r"docs/.*|README\.md"),
    ("low if added", r"KotobaUITests/.*|Tools/checks/session_rules/main\.swift"),
    ("high", r"Kotoba/(App|Model)/.*|Kotoba/Views/WordRow\.swift"),  # saving, grading, planning, and the swipe that answers
    ("medium", r"Kotoba/(Views|Design|Audio|Assets\.xcassets)/.*"),
]


class NoReview(Exception):
    pass


def run(*args, **options):
    done = subprocess.run([str(a) for a in args], capture_output=True, text=True, **options)
    if done.returncode:
        raise NoReview(f"{' '.join(str(a) for a in args[:4])}: {done.stderr.strip()[-600:]}")
    return done.stdout


def github(path, *options, **more):
    return json.loads(run("gh", "api", f"repos/{REPO}/{path}", *options, **more))


def risk(folder, base):
    """The highest risk of all changed files, and the files that make it so."""
    found = {}
    # Without renames: a moved file counts at both places.
    for line in run("git", "-C", folder, "diff", "--numstat", "--no-renames", "-z", f"{base}...HEAD").split("\0"):
        if not line:
            continue
        _, deleted, path = line.split("\t", 2)
        level = next((level for level, pattern in RISKS if re.fullmatch(pattern, path)), "high")
        if level == "low if added":
            level = "low" if deleted == "0" else "high"
        found.setdefault(level, []).append(path)
    return next(((level, found[level]) for level in ("high", "medium", "low") if level in found), ("low", []))


def ask(work):
    """Lets the reviewer loose on the copies in this folder and returns its answer."""
    codex = Path(shutil.which("codex") or sys.exit("The reviewer needs codex on this Mac.")).resolve()
    home = Path.home()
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
        command += ["-m", MODEL, "--effort", EFFORT, "--output-schema", OWN / "answer.json", "-o", answer, "-"]
        try:
            done = subprocess.run([str(c) for c in command], cwd=work, input=(OWN / "instructions.md").read_text(encoding="utf-8"),
                                  capture_output=True, text=True, timeout=MINUTES * 60, env={**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null"})
            return json.loads(answer.read_text(encoding="utf-8"))
        except subprocess.TimeoutExpired:
            raise NoReview(f"The reviewer took more than {MINUTES} minutes.")
        except (OSError, ValueError):
            raise NoReview(f"The reviewer gave no answer (exit code {done.returncode}):\n{done.stderr[-1500:]}")


def prepare(work, base):
    """What the reviewer finds beside the two copies."""
    (work / "temp").mkdir()
    (work / "bin").mkdir()
    shutil.copy(OWN / "swiftc", work / "bin")
    diff = run("git", "-C", work / "change", "diff", f"{base}...HEAD")
    if not diff:
        raise NoReview("There is no difference to main.")
    (work / "change.diff").write_text(diff, encoding="utf-8")


def report(answer, commit, level, files, number_of_round, work):
    fixes = [f for f in answer["findings"] if f["kind"] == "fix"]
    notes = [f for f in answer["findings"] if f["kind"] == "note"]

    def text(value):
        value = re.sub(rf"({re.escape(str(work))}/)?\b(change|main)/(?=(Kotoba|KotobaUITests|Tools|Data|docs)/)", "", value.strip())
        # A comment can call people and link to other pull requests. The reviewer has no reason to.
        return re.sub(r"(?<![\w`])([@#])(?=\w)", "\\1\u200b", value)

    def place(finding):
        path = finding["file"].removeprefix("change/")
        return f"[{path}:{finding['line']}]({URL}/blob/{commit}/{path}#L{finding['line']})"

    def lines(items):
        return "\n".join(f"- {text(i)}" for i in items)

    title = "nothing to fix" if not fixes else "one thing to fix" if len(fixes) == 1 else f"{len(fixes)} things to fix"
    named = ", ".join(f"`{f}`" for f in files[:4]) + (f" and {len(files) - 4} more" if len(files) > 4 else "")
    parts = [f"<!-- kotoba-review {commit} {'fix' if fixes else 'ok'} -->",
             f"## Review: {title}",
             f"Commit {commit[:7]}, round {number_of_round}, by {MODEL}, which didn't write the change. Risk: **{level}** ({named}).",
             text(answer["does"])]
    for i, f in enumerate(fixes, 1):
        parts.append(f"### {i}. {text(f['title'])}\n\n{place(f)}\n\n{text(f['happens'])}\n\n**How it was found:** {text(f['proof'])}")
    if notes:
        parts.append("### Worth knowing\n\n" + "\n".join(f"- **{text(f['title'])}** {place(f)}: {text(f['happens'])}" for f in notes))
    if answer["look_at"]:
        parts.append("### To try in the app\n\n" + lines(answer["look_at"]))
    parts.append("<details><summary>What was checked</summary>\n\n" + lines(answer["checked"]) + "\n\n</details>")
    if answer["not_checked"]:
        parts.append("<details><summary>What wasn't checked</summary>\n\n" + lines(answer["not_checked"]) + "\n\n</details>")
    return "\n\n".join(parts), fixes


def local(folder):
    folder = Path(folder).resolve()
    with tempfile.TemporaryDirectory(prefix="kotoba-review-") as temp:
        work = Path(temp).resolve()
        run("git", "clone", "-q", "--no-hardlinks", folder, work / "change")
        base = run("git", "-C", folder, "merge-base", "origin/main", "HEAD").strip()
        commit = run("git", "-C", folder, "rev-parse", "HEAD").strip()
        run("git", "clone", "-q", work / "change", work / "main")
        run("git", "-C", work / "main", "checkout", "-q", "--detach", base)
        prepare(work, base)
        about = run("git", "-C", folder, "log", "--reverse", "--format=%s%n%n%b", f"{base}..HEAD")
        (work / "about.md").write_text(about, encoding="utf-8")
        level, files = risk(work / "change", base)
        text, fixes = report(ask(work), commit, level, files, 1, work)
    print(text)
    return 1 if fixes else 0


def pull_request(number, one_more):
    owner = REPO.split("/")[0]
    pr = github(f"pulls/{number}")
    # The reviewer runs what is in the change. That is only for changes from this repository, by the maintainer's account.
    if pr["state"] != "open" or pr["base"]["ref"] != "main":
        raise NoReview("Only an open pull request to main is reviewed.")
    if (pr["head"]["repo"] or {}).get("full_name") != REPO or pr["user"]["login"] != owner:
        raise NoReview("This comes from someone else. The maintainer looks at it first, no agent runs it.")
    commit = pr["head"]["sha"]

    comments = [c for page in github(f"issues/{number}/comments", "--paginate", "--slurp") for c in page if c["user"]["login"] == owner]
    rounds = [(i, *MARK.match(c["body"]).groups()) for i, c in enumerate(comments) if MARK.match(c["body"])]
    failed = 0
    for _, _, result in reversed(rounds):
        if result == "ok":
            break
        failed += 1
    if rounds and rounds[-1][1] == commit and rounds[-1][0] == len(comments) - 1:
        print(f"This commit has been reviewed, and nothing was said since: {comments[-1]['html_url']}")
        return 1 if failed else 0

    def status(state, description, url=None):
        fields = {"state": state, "context": "review", "description": description[:140], "target_url": url or pr["html_url"]}
        github(f"statuses/{commit}", *(x for k, v in fields.items() for x in ("-f", f"{k}={v}")))

    if failed >= ROUNDS and not one_more:
        status("failure", f"{failed} rounds failed: the maintainer decides")
        print(f"{failed} rounds failed in a row. Stop here and tell the maintainer what the reviewer and you disagree on.")
        return 3

    with tempfile.TemporaryDirectory(prefix="kotoba-review-") as temp:
        work = Path(temp).resolve()
        run("git", "clone", "-q", URL, work / "main")
        theirs = work / "main" / "Tools" / "review"
        if not theirs.is_dir():
            raise NoReview("main has no reviewer yet.")
        same = filecmp.dircmp(theirs, OWN)
        if same.left_only or same.right_only or same.diff_files or not filecmp.cmp(work / "main/Tools/review.py", __file__, shallow=False):
            print("This checkout has another reviewer than main. Using the one from main.")
            return subprocess.run([sys.executable, work / "main/Tools/review.py", *sys.argv[1:]]).returncode
        run("git", "clone", "-q", work / "main", work / "change")
        run("git", "-C", work / "change", "fetch", "-q", URL, commit)
        run("git", "-C", work / "change", "checkout", "-q", "--detach", commit)
        base = run("git", "-C", work / "change", "merge-base", "origin/main", commit).strip()
        prepare(work, base)
        (work / "about.md").write_text(f"# {pr['title']}\n\n{pr['body'] or ''}\n", encoding="utf-8")
        if rounds:
            (work / "earlier.md").write_text("\n\n---\n\n".join(c["body"] for c in comments), encoding="utf-8")
        level, files = risk(work / "change", base)
        status("pending", f"Round {len(rounds) + 1} is running")
        try:
            text, fixes = report(ask(work), commit, level, files, len(rounds) + 1, work)
        except BaseException as problem:
            status("error", f"No review came about: {str(problem).splitlines()[0] if str(problem) else type(problem).__name__}")
            raise
        url = github(f"issues/{number}/comments", "--input", "-", input=json.dumps({"body": text}))["html_url"]
        status("failure" if fixes else "success", f"{len(fixes)} to fix, {level} risk" if fixes else f"Nothing to fix, {level} risk", url)
    print(f"{text}\n\n{url}")
    return 1 if fixes else 0


def main():
    args = sys.argv[1:]
    try:
        if args and args[0] == "--local" and len(args) <= 2:
            return local(args[1] if len(args) == 2 else ROOT)
        if args and args[0].isdigit() and args[1:] in ([], ["--one-more"]):
            return pull_request(int(args[0]), "--one-more" in args)
    except NoReview as problem:
        print(problem, file=sys.stderr)
        return 2
    print(__doc__.strip())
    return 2


sys.exit(main())
