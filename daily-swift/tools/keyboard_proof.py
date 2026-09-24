#!/usr/bin/env python3
"""TEMPORÄR: Fährt die Schnellerfassung auf einem iPad-Simulator an.

Tippt mit echten Touches (idb) auf den Mikrofon-Knopf und danach in das
Textfeld unter „Was hast du auf dem Herzen?“ und prüft im
Accessibility-Baum, ob die Systemtastatur oben ist. Screenshots und Bäume
landen im Ausgabeordner.

    python3 tools/keyboard_proof.py <udid> <ausgabeordner>
"""

import json
import re
import subprocess
import sys
import time
from pathlib import Path

UDID = sys.argv[1]
OUT = Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)


def run(args, check=False):
    print("+", " ".join(args), flush=True)
    done = subprocess.run(args, capture_output=True, text=True)
    if done.returncode != 0:
        print(done.stdout[-2000:], flush=True)
        print(done.stderr[-2000:], flush=True)
        if check:
            raise SystemExit(f"Kommando fehlgeschlagen: {args}")
    return done.stdout


def screenshot(name):
    path = OUT / f"{name}.png"
    run(["xcrun", "simctl", "io", UDID, "screenshot", str(path)])
    return path


def describe(name):
    raw = ""
    for extra in (["--json"], []):
        raw = run(["idb", "ui", "describe-all", "--udid", UDID] + extra)
        if raw.strip():
            break
    (OUT / f"{name}.raw.json").write_text(raw)
    elements = []
    try:
        parsed = json.loads(raw)
        elements = parsed if isinstance(parsed, list) else [parsed]
    except json.JSONDecodeError:
        for line in raw.splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                elements.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    (OUT / f"{name}.json").write_text(json.dumps(elements, indent=2, ensure_ascii=False))
    print(f"{name}: {len(elements)} Elemente", flush=True)
    for el in elements:
        print("   ", summarize(el), flush=True)
    return elements


def summarize(el):
    return "type={type!r} label={label!r} value={value!r} frame={frame}".format(
        type=el.get("type"),
        label=el.get("AXLabel"),
        value=str(el.get("AXValue"))[:40],
        frame=el.get("frame"),
    )


def center(el):
    frame = el.get("frame") or {}
    x = frame.get("x", 0) + frame.get("width", 0) / 2
    y = frame.get("y", 0) + frame.get("height", 0) / 2
    return round(x), round(y)


def tap(x, y):
    run(["idb", "ui", "tap", "--udid", UDID, str(x), str(y)])
    time.sleep(2.5)


def find(elements, *, types=(), label_pattern=None):
    hits = []
    for el in elements:
        el_type = (el.get("type") or "").lower()
        label = " ".join(
            str(el.get(key) or "") for key in ("AXLabel", "AXValue", "title", "AXUniqueId")
        )
        if types and el_type not in [t.lower() for t in types]:
            continue
        if label_pattern and not re.search(label_pattern, label, re.I):
            continue
        hits.append(el)
    return hits


def keyboard_visible(elements):
    """Tastatur ist oben, wenn Tasten im Baum stehen.

    „Key“-Elemente gibt es nur, solange die Tastatur eingeblendet ist.
    """
    keys = find(elements, types=("Key",))
    if keys:
        return True, f"{len(keys)} Tasten im Baum"
    space = find(elements, label_pattern=r"\b(space|Leerzeichen|Return|Rückschritt|delete)\b")
    if space:
        return True, "Tastaturtasten über Label erkannt: " + summarize(space[0])
    return False, "keine Tastenelemente im Baum"


def main():
    problems = []

    screenshot("02-today")
    today = describe("tree-02-today")

    # Mikrofon-Knopf auf „Heute“ öffnet die Schnellerfassung.
    fab = find(today, types=("Button",), label_pattern=r"mic")
    if not fab:
        fab = [el for el in find(today, types=("Button",))
               if (el.get("frame") or {}).get("width", 0) == 60]
    if not fab:
        problems.append("Mikrofon-Knopf nicht gefunden")
    else:
        print("Mikrofon-Knopf:", summarize(fab[0]), flush=True)
        tap(*center(fab[0]))

    screenshot("03-sheet")
    sheet = describe("tree-03-sheet")

    status = find(sheet, label_pattern=r"Feld:|Audio:")
    for el in status:
        print("STATUSZEILE:", summarize(el), flush=True)

    field = find(sheet, types=("TextView", "TextField"))
    if not field:
        field = find(sheet, label_pattern=r"Hier tippen")
    if not field:
        problems.append("Textfeld nicht gefunden")
        print("ABBRUCH: kein Textfeld", flush=True)
    else:
        print("Textfeld:", summarize(field[0]), flush=True)
        tap(*center(field[0]))

    screenshot("04-nach-tipp")
    after = describe("tree-04-nach-tipp")

    visible, why = keyboard_visible(after)
    print(f"TASTATUR: {'sichtbar' if visible else 'NICHT sichtbar'} — {why}", flush=True)
    if not visible:
        problems.append("Tastatur nach dem Tipp nicht sichtbar")

    for el in find(after, label_pattern=r"Feld:|Audio:"):
        print("STATUSZEILE nach Tipp:", summarize(el), flush=True)

    # Tippen über die Tastatur — beweist, dass die Eingabe wirklich ankommt.
    run(["idb", "ui", "text", "--udid", UDID, "Brot kaufen"])
    time.sleep(2)
    screenshot("05-getippt")
    typed = describe("tree-05-getippt")
    if not find(typed, label_pattern=r"Brot kaufen"):
        problems.append("getippter Text steht nicht im Feld")

    summary = "\n".join(problems) if problems else "alles gut"
    (OUT / "ergebnis.txt").write_text(summary + "\n")
    print("ERGEBNIS:", summary, flush=True)
    if problems:
        raise SystemExit(1)


main()
