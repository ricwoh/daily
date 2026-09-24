#!/usr/bin/env python3
"""TEMPORÄR: Wählt Runtime bzw. iPad-Gerätetyp aus `simctl list --json`.

    xcrun simctl list runtimes --json    | python3 pick_simulator.py runtime
    xcrun simctl list devicetypes --json | python3 pick_simulator.py devicetype
"""

import json
import sys

what = sys.argv[1]
data = json.load(sys.stdin)

if what == "runtime":
    runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and "iOS" in r["name"]]
    runtimes.sort(key=lambda r: [int(part) for part in r["version"].split(".")])
    print(runtimes[-1]["identifier"])
else:
    pads = [d for d in data["devicetypes"] if "iPad" in d["name"]]
    preferred = [d for d in pads if "iPad Pro" in d["name"] and "11" in d["name"]]
    print((preferred or pads)[-1]["identifier"])
