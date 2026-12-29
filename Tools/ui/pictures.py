#!/usr/bin/env python3
"""Gives the exported pictures of a test run the names they have in the tests, and drops everything else."""
import json
import re
import sys
from pathlib import Path

folder = Path(sys.argv[1])
keep = {}
for test in json.loads((folder / "manifest.json").read_text()):
    for a in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.png$)", "", a["suggestedHumanReadableName"])
        failed = a.get("isAssociatedWithFailure")
        if name.endswith(".png") and "Screenshot" not in name:
            keep[a["exportedFileName"]] = name
        elif failed and name.endswith((".png", ".mp4")):
            keep[a["exportedFileName"]] = "failed-" + test["testIdentifier"].split("/")[-1].strip("()") + Path(name).suffix
for file in folder.iterdir():
    if file.name in keep:
        file.rename(folder / keep[file.name])
    else:
        file.unlink()
