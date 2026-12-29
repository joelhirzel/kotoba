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

# The newest iOS can be there for a single new phone only, so look for the pair, not for the newest of each.
pairs = [([int(n) for n in runtime["version"].split(".")], int(phone["name"].split()[1]), phone["identifier"], runtime["identifier"])
         for runtime in simctl("runtimes")["runtimes"] if runtime["isAvailable"] and runtime["platform"] == "iOS"
         for phone in runtime["supportedDeviceTypes"] if re.fullmatch(r"iPhone \d+ Pro", phone["name"])]
if not pairs:
    sys.exit("No simulator for an iPhone Pro. Add one in Xcode › Settings › Components.")
_, _, phone, runtime = max(pairs)
made = subprocess.run(["xcrun", "simctl", "create", NAME, phone, runtime], capture_output=True, check=True, text=True)
print(made.stdout.strip())
