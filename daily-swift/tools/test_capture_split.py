#!/usr/bin/env python3
"""Deterministic mirror of CaptureClassifier.splitIntoSegments / partitionGrowing.

Run: python3 daily-swift/tools/test_capture_split.py
Keeps multi-item German cues honest without an iPad.
"""
from __future__ import annotations

import re
import sys

SEGMENT_CUES = [
    ["notiz"], ["notizen"],
    ["erinnere"], ["erinner"],
    ["außerdem"], ["ausserdem"], ["danach"], ["übrigens"], ["uebrigens"],
    ["und", "dann"], ["dann", "noch"], ["und", "noch"],
    ["ich", "muss", "noch"], ["ich", "soll", "noch"], ["ich", "will", "noch"],
    ["ich", "bin", "verabredet"], ["ich", "treffe"], ["ich", "habe", "termin"],
    ["termin", "mit"], ["aufgabe"],
]
LEAD_IN_ONLY = [
    ["notiz", "an", "mich"], ["kurze", "notiz"], ["notiz"],
    ["erinnere", "mich", "daran"], ["erinnere", "mich"], ["erinner", "mich"],
    ["aufgabe"], ["termin"], ["außerdem"], ["ausserdem"], ["danach"],
    ["übrigens"], ["uebrigens"],
    ["und", "dann"], ["dann", "noch"], ["und", "noch"],
]
EVENT_ANCHOR = {
    "verabredet", "termin", "termine", "treffe", "treffen",
    "meeting", "besprechung", "date",
}
TIME_ANCHOR = {"uhr", "halb"}
STARTER = {
    "ich", "wir", "und", "dann", "außerdem", "ausserdem", "danach",
    "übrigens", "noch", "auch", "notiz", "notizen", "termin",
    "erinnere", "erinner", "aufgabe",
}
SOFT_EVENT = {
    "mit", "um", "am", "beim", "bei",
    "heute", "morgen", "übermorgen", "uebermorgen",
    "montag", "dienstag", "mittwoch", "donnerstag",
    "freitag", "samstag", "sonnabend", "sonntag",
}
WEEKDAYS = {
    "sonntag", "montag", "dienstag", "mittwoch",
    "donnerstag", "freitag", "samstag", "sonnabend",
}
TODO_INF = {
    "kaufen", "holen", "bringen", "anrufen", "schreiben", "besorgen",
    "erledigen", "bezahlen", "buchen", "fragen", "aufräumen", "putzen",
    "waschen", "gießen", "melden", "schicken", "senden", "drucken",
    "bestellen", "stornieren", "kündigen", "prüfen", "abholen",
    "absagen", "zurückrufen", "aufschreiben", "mitnehmen", "einpacken",
    "abchecken", "abhaken",
}
NOTE_PHRASES = ["notiz", "idee", "gedanke", "merken", "gemerkt", "eingefallen"]
DAY_MIT = {"mit", "heute", "morgen", "übermorgen", "uebermorgen"}


def matches_cue(lower: list[str], index: int) -> bool:
    for cue in SEGMENT_CUES:
        end = index + len(cue)
        if end <= len(lower) and lower[index:end] == cue:
            return True
    return False


def split_at_cues(sentence: str) -> list[str]:
    words = sentence.split()
    if len(words) <= 3:
        return [sentence]
    lower = [w.lower().strip(".,!?;:\"'„“") for w in words]
    cuts: list[int] = []
    index = 1
    while index < len(words):
        if matches_cue(lower, index) and index - (cuts[-1] if cuts else 0) >= 2:
            cuts.append(index)
            index += 1
            continue
        index += 1
    if not cuts:
        return [sentence]
    segments = []
    start = 0
    for cut in cuts + [len(words)]:
        part = " ".join(words[start:cut]).strip()
        if part:
            segments.append(part)
        start = cut
    return segments


def anchor_kind(word: str, is_first: bool) -> str | None:
    if any(word.startswith(p) for p in NOTE_PHRASES):
        return "note"
    if word in EVENT_ANCHOR or word in TIME_ANCHOR:
        return "event"
    if ":" in word:
        left = word.split(":", 1)[0]
        if left.isdigit():
            return "event"
    if word in TODO_INF or (is_first and False):
        return "todo"
    return None


def boundary(anchor: int, floor: int, lower: list[str], prev: str, nxt: str) -> int | None:
    if lower[anchor] in STARTER:
        return anchor
    index = anchor
    while index > floor + 1:
        index -= 1
        if lower[index] in STARTER:
            return index
    if prev == "todo" and nxt == "event":
        candidate = None
        index = floor + 1
        while index < anchor:
            word = lower[index]
            if word in SOFT_EVENT and index >= 2:
                if candidate is None:
                    candidate = index
                if word in DAY_MIT or word in WEEKDAYS:
                    return index
            index += 1
        if candidate is not None:
            return candidate
        if lower[anchor] in EVENT_ANCHOR and anchor >= 2:
            return anchor
    return None


def split_at_type_changes(sentence: str) -> list[str]:
    words = sentence.split()
    if len(words) < 6:
        return [sentence]
    lower = [w.lower().strip(".,!?;:\"'„“") for w in words]
    found = []
    for i, w in enumerate(lower):
        kind = anchor_kind(w, i == 0)
        if kind:
            found.append((i, kind))
    if len(found) < 2:
        return [sentence]
    cuts: list[int] = []
    previous = found[0]
    for anchor in found[1:]:
        if anchor[1] != previous[1]:
            cut = boundary(anchor[0], previous[0], lower, previous[1], anchor[1])
            if cut is not None and cut > (cuts[-1] if cuts else 0) + 1 and cut < len(words):
                cuts.append(cut)
        previous = anchor
    if not cuts:
        return [sentence]
    segments = []
    start = 0
    for cut in cuts + [len(words)]:
        part = " ".join(words[start:cut]).strip()
        if part:
            segments.append(part)
        start = cut
    return segments


def merge_lead_in_only(segments: list[str]) -> list[str]:
    result: list[str] = []
    pending = ""
    for segment in segments:
        lower = [w.lower().strip(".,!?;:\"'„“") for w in segment.split()]
        if lower in LEAD_IN_ONLY:
            pending = segment if not pending else pending + " " + segment
            continue
        result.append(segment if not pending else pending + " " + segment)
        pending = ""
    if pending:
        result.append(pending)
    return result or segments


def split_into_segments(raw: str) -> list[str]:
    sentences = [s.strip() for s in re.split(r"[.!?;]", raw) if s.strip()]
    if not sentences:
        sentences = [raw]
    result: list[str] = []
    for sentence in sentences:
        for part in split_at_cues(sentence):
            result.extend(split_at_type_changes(part))
    result = merge_lead_in_only(result)
    return result or [raw]


def partition_growing(raw: str) -> tuple[list[str], str | None]:
    trimmed = raw.strip()
    if not trimmed:
        return [], None
    segments = split_into_segments(trimmed)
    if len(segments) == 1:
        return [], segments[0]
    return segments[:-1], segments[-1]


CASES = [
    (
        "Bananen kaufen und dann morgen mit Saskia um 13 Uhr in den Park",
        2,
        "und dann",
    ),
    (
        "Bananen kaufen außerdem morgen mit Saskia um 13 Uhr in den Park",
        2,
        "außerdem",
    ),
    (
        "Bananen kaufen morgen mit Saskia um 13 Uhr in den Park",
        2,
        "type-change",
    ),
    (
        "Milch holen und dann Arzttermin morgen um 10 Uhr",
        2,
        "und dann",
    ),
    (
        "Kauf Bananen und Milch und dann Termin mit Saskia",
        2,
        "lead-in merge",
    ),
    (
        "Zehn Eier morgen kaufen ich bin verabredet mit Saskia am Freitag",
        2,
        "verabredet cue",
    ),
    (
        "Arzttermin morgen um 10 Uhr",
        1,
        "single event",
    ),
]


def main() -> int:
    failed = 0
    for raw, expect_n, label in CASES:
        segs = split_into_segments(raw)
        complete, live = partition_growing(raw)
        ok = len(segs) == expect_n
        # Multi-item: first complete sticky, live is last
        if expect_n > 1:
            ok = ok and len(complete) == expect_n - 1 and live == segs[-1]
        status = "PASS" if ok else "FAIL"
        if not ok:
            failed += 1
        print(f"{status} [{label}] n={len(segs)} expect={expect_n}")
        print(f"  segs: {segs}")
        print(f"  complete={complete!r} live={live!r}")
    if failed:
        print(f"\n{failed} failed")
        return 1
    print(f"\nAll {len(CASES)} cases passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
