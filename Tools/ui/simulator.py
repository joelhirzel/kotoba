#!/usr/bin/env python3
"""Prints the id of the simulator "Kotoba checks", and makes it when there is none: an iPhone Pro with the newest iOS."""
import json
import re
import subprocess
import sys

NAME = "Kotoba checks"


def simctl(*args):
    return json.loads(subprocess.run(["xcrun", "simctl", "list", "-j", *args], capture_output=True, check=True, text=True).stdout)


for devices in simctl("devices", "available")["devices"].values():
    for device in devices:
        if device["name"] == NAME:
            print(device["udid"])
            sys.exit()

runtimes = [r for r in simctl("runtimes")["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
runtime = max(runtimes, key=lambda r: [int(n) for n in r["version"].split(".")])
phones = [d for d in runtime["supportedDeviceTypes"] if re.fullmatch(r"iPhone \d+ Pro", d["name"])]
phone = max(phones, key=lambda d: int(d["name"].split()[1]))
made = subprocess.run(["xcrun", "simctl", "create", NAME, phone["identifier"], runtime["identifier"]], capture_output=True, check=True, text=True)
print(made.stdout.strip())
