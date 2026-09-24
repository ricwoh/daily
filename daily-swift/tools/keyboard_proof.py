#!/usr/bin/env python3
"""TEMPORÄR: Fährt die Schnellerfassung auf einem iPad-Simulator an.

Tippt mit echten Touches (idb) auf den Mikrofon-Knopf und danach in das
Textfeld unter „Was hast du auf dem Herzen?“ und prüft, ob die
Systemtastatur oben ist. Screenshots und Accessibility-Bäume landen im
Ausgabeordner.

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

ALLOW = re.compile(r"^(Allow|OK|Erlauben|Zulassen|Allow While Using App|Weiter)$", re.I)
KEY_LABELS = re.compile(r"^(space|Leerzeichen|delete|Rückschritt|return|Return|shift|Umschalt)$", re.I)


def run(args):
    print("+", " ".join(args), flush=True)
    done = subprocess.run(args, capture_output=True, text=True)
    if done.returncode != 0:
        print(done.stdout[-1500:], flush=True)
        print(done.stderr[-1500:], flush=True)
    return done.stdout


def screenshot(name):
    run(["xcrun", "simctl", "io", UDID, "screenshot", str(OUT / f"{name}.png")])


def elements(name=None):
    raw = ""
    for extra in (["--json"], []):
        raw = run(["idb", "ui", "describe-all", "--udid", UDID] + extra)
        if raw.strip():
            break
    found = []
    try:
        parsed = json.loads(raw)
        found = parsed if isinstance(parsed, list) else [parsed]
    except json.JSONDecodeError:
        for line in raw.splitlines():
            line = line.strip()
            if line:
                try:
                    found.append(json.loads(line))
                except json.JSONDecodeError:
                    pass
    if name:
        (OUT / f"{name}.json").write_text(json.dumps(found, indent=2, ensure_ascii=False))
        print(f"{name}: {len(found)} Elemente", flush=True)
        for el in found:
            print("   ", summarize(el), flush=True)
    return found


def summarize(el):
    return "type={!r} label={!r} value={!r} frame={}".format(
        el.get("type"), el.get("AXLabel"), str(el.get("AXValue"))[:50], el.get("frame")
    )


def center(el):
    frame = el.get("frame") or {}
    return (round(frame.get("x", 0) + frame.get("width", 0) / 2),
            round(frame.get("y", 0) + frame.get("height", 0) / 2))


def tap(el, wait=2.5):
    x, y = center(el)
    run(["idb", "ui", "tap", "--udid", UDID, str(x), str(y)])
    time.sleep(wait)


def find(els, *, types=(), label=None):
    wanted = [t.lower() for t in types]
    hits = []
    for el in els:
        if wanted and (el.get("type") or "").lower() not in wanted:
            continue
        if label is not None:
            text = " ".join(str(el.get(k) or "") for k in ("AXLabel", "AXValue", "title"))
            if not label.search(text):
                continue
        hits.append(el)
    return hits


def dismiss_alerts(tag):
    """Systemdialoge (Mikrofon, Spracherkennung) wegtippen."""
    for round_no in range(6):
        buttons = find(elements(), types=("Button",), label=ALLOW)
        exact = [b for b in buttons if ALLOW.match((b.get("AXLabel") or "").strip())]
        if not exact:
            return
        print(f"{tag}: Dialog {round_no} — tippe {exact[0].get('AXLabel')!r}", flush=True)
        tap(exact[0], wait=2.0)


def keyboard_state(els):
    keys = find(els, types=("Key",))
    if keys:
        return True, f"{len(keys)} Tastenelemente im Baum"
    labelled = [e for e in els if KEY_LABELS.match((e.get("AXLabel") or "").strip())]
    if labelled:
        return True, "Tasten über Label erkannt: " + summarize(labelled[0])
    return False, "keine Tastenelemente im Baum"


def status_lines(els, tag):
    lines = [e for e in els
             if re.search(r"Feld:|Audio:", str(e.get("AXLabel") or "") + str(e.get("AXValue") or ""))]
    for el in lines:
        print(f"STATUSZEILE {tag}:", el.get("AXLabel"), flush=True)
    return lines


def main():
    problems = []

    dismiss_alerts("start")
    screenshot("02-heute")
    today = elements("tree-02-heute")

    fab = find(today, types=("Button",), label=re.compile(r"micro|mikro", re.I))
    if not fab:
        problems.append("Mikrofon-Knopf nicht gefunden")
    else:
        print("Mikrofon-Knopf:", summarize(fab[0]), flush=True)
        tap(fab[0], wait=3.0)

    dismiss_alerts("sheet")
    screenshot("03-sheet")
    sheet = elements("tree-03-sheet")
    status_lines(sheet, "vor dem Tipp")

    before_visible, before_why = keyboard_state(sheet)
    print(f"TASTATUR vor dem Tipp: {before_visible} — {before_why}", flush=True)
    if before_visible:
        problems.append("Tastatur war schon vor dem Tipp oben — Nachweis wertlos")

    field = find(sheet, types=("TextView", "TextField"))
    if not field:
        field = find(sheet, label=re.compile(r"Hier tippen"))
    if not field:
        problems.append("Textfeld nicht gefunden")
    else:
        print("Textfeld:", summarize(field[0]), flush=True)
        tap(field[0], wait=4.0)

    dismiss_alerts("nach dem Tipp")
    screenshot("04-nach-tipp")
    after = elements("tree-04-nach-tipp")
    status_lines(after, "nach dem Tipp")

    visible, why = keyboard_state(after)
    print(f"TASTATUR nach dem Tipp: {visible} — {why}", flush=True)
    if not visible:
        problems.append(f"Tastatur nach dem Tipp nicht sichtbar ({why})")

    run(["idb", "ui", "text", "--udid", UDID, "Brot kaufen"])
    time.sleep(2.5)
    screenshot("05-getippt")
    typed = elements("tree-05-getippt")
    status_lines(typed, "nach dem Tippen")
    if not find(typed, label=re.compile(r"Brot kaufen")):
        problems.append("getippter Text steht nicht im Feld")

    result = "\n".join(problems) if problems else "alles gut"
    (OUT / "ergebnis.txt").write_text(result + "\n")
    print("ERGEBNIS:", result, flush=True)
    if problems:
        raise SystemExit(1)


main()
