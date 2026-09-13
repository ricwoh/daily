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
    ["ich", "muss"], ["ich", "soll"], ["ich", "will"],
    ["ich", "muss", "noch"], ["ich", "soll", "noch"], ["ich", "will", "noch"],
    ["muss", "ich"], ["soll", "ich"],
    ["ich", "bin", "verabredet"], ["ich", "treffe"], ["ich", "habe", "termin"],
    ["termin", "mit"], ["aufgabe"],
]
LEAD_IN_ONLY = [
    ["notiz", "an", "mich"], ["kurze", "notiz"], ["notiz"],
    ["erinnere", "mich", "daran"], ["erinnere", "mich"], ["erinner", "mich"],
    ["aufgabe"], ["termin"], ["außerdem"], ["ausserdem"], ["danach"],
    ["übrigens"], ["uebrigens"],
    ["und", "dann"], ["dann", "noch"], ["und", "noch"],
    ["hallo"], ["hey"], ["hi"], ["servus"], ["moin"],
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
    "gestern", "vorgestern", "heute", "morgen",
    "hallo", "hey",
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
RELATIVE_DAYS = {"heute", "morgen", "übermorgen", "uebermorgen"}
TODO_INF = {
    "kaufen", "holen", "bringen", "anrufen", "schreiben", "besorgen",
    "erledigen", "bezahlen", "buchen", "fragen", "aufräumen", "putzen",
    "waschen", "gießen", "melden", "schicken", "senden", "drucken",
    "bestellen", "stornieren", "kündigen", "prüfen", "abholen",
    "absagen", "zurückrufen", "aufschreiben", "mitnehmen", "einpacken",
    "abchecken", "abhaken",
}
TODO_IMP = {
    "kauf", "kaufe", "hol", "hole", "bring", "bringe", "ruf", "rufe",
    "schreib", "schreibe", "besorg", "besorge", "erledige", "bezahl",
    "bezahle", "buch", "buche", "frag", "frage", "denk", "denke",
    "mach", "mache", "bestell", "bestelle",
}
TODO_PHRASES = [
    "nicht vergessen", "ich muss", "muss ich", "ich sollte", "sollte ich",
    "denk dran", "denke daran", "erinnere mich", "to-do", "todo",
    "auf die liste", "steht noch aus",
]
NOTE_PHRASES = ["notiz", "idee", "gedanke", "merken", "gemerkt", "eingefallen"]
PAST_STARTERS = {"gestern", "vorgestern"}
PAST_CUES = [
    ["war", "ich"], ["habe", "ich"], ["bin", "ich"],
    ["hatte", "ich"], ["wurde", "ich"],
]
MIT_NON_PERSON = {
    "meiner", "meinem", "meine", "mein",
    "deiner", "deinem", "deine", "dein",
    "seiner", "seinem", "seine", "sein",
    "ihrer", "ihrem", "ihre", "ihr",
    "unserer", "unserem", "unsere", "unser",
    "eurer", "eurem", "eure", "euer",
    "dem", "der", "den", "des", "einem", "einer", "einen",
    "ihm", "uns", "euch",
}
DAY_PARTS = {
    "früh", "morgens", "vormittag", "vormittags",
    "mittag", "mittags", "nachmittag", "nachmittags",
    "abend", "abends", "nacht", "nachts",
}
PLACE_PREP = {"im", "in", "am", "beim", "bei", "aufs", "auf", "zum", "zur"}
DAY_MIT = {"mit", "heute", "morgen", "übermorgen", "uebermorgen"}
MEETING_CUES = ["verabredet", "treffen", "treffe", "meeting", "besprechung"]


def is_compact_clock(word: str) -> bool:
    if len(word) != 4 or not word.isdigit():
        return False
    h, m = int(word[:2]), int(word[2:])
    return 0 <= h <= 23 and 0 <= m <= 59


def looks_like_und_obligation(lower: list[str], index: int) -> bool:
    if index < 2 or index >= len(lower) or lower[index] != "und":
        return False
    if index + 1 < len(lower) and lower[index + 1] in ("dann", "noch"):
        return False
    window = lower[index + 1:index + 7]
    if not any(w in TODO_INF for w in window):
        return False
    if "noch" in window:
        return True
    for i, w in enumerate(window):
        if w in TODO_INF and i <= 4:
            return True
    return False


def matches_cue(lower: list[str], index: int) -> bool:
    for cue in SEGMENT_CUES:
        end = index + len(cue)
        if end <= len(lower) and lower[index:end] == cue:
            return True
    return looks_like_und_obligation(lower, index)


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


def appointment_start_index(words: list[str]) -> int | None:
    if len(words) < 3:
        return None
    for i in range(len(words) - 1):
        if words[i] != "mit":
            continue
        person = words[i + 1]
        if person in MIT_NON_PERSON or person in PLACE_PREP:
            continue
        if person in TODO_INF or person in TODO_IMP:
            continue
        end = min(i + 12, len(words))
        window = words[i + 1:end]
        if any(
            w in WEEKDAYS
            or w in RELATIVE_DAYS
            or w in DAY_PARTS
            or is_compact_clock(w)
            or ":" in w
            for w in window
        ):
            return i
    return None


def past_narrative_start_index(words: list[str]) -> int | None:
    for i, word in enumerate(words):
        if word in PAST_STARTERS:
            return i
    for cue in PAST_CUES:
        for i in range(len(words) - len(cue) + 1):
            if words[i:i + len(cue)] == cue:
                return i
    if "passiert" in words or any(w.startswith("krass") for w in words):
        if "war" in words:
            return words.index("war")
        if "habe" in words:
            return words.index("habe")
    return None


def anchor_kind(word: str, is_first: bool, past_context: bool) -> str | None:
    if any(word.startswith(p) for p in NOTE_PHRASES):
        return "note"
    if word in PAST_STARTERS:
        return "note"
    if word in EVENT_ANCHOR or word in TIME_ANCHOR:
        return "event"
    if ":" in word:
        left = word.split(":", 1)[0]
        if left.isdigit():
            return "event"
    if is_compact_clock(word):
        return "event"
    if past_context:
        return None
    if word in TODO_INF or (is_first and word in TODO_IMP):
        return "todo"
    return None


def kind_priority(kind: str) -> int:
    return {"note": 3, "event": 2, "todo": 1}.get(kind, 0)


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
        if (lower[anchor] in SOFT_EVENT or lower[anchor] in EVENT_ANCHOR) and anchor >= 2:
            return anchor
    if prev == "event" and nxt == "todo":
        index = floor + 1
        while index < anchor:
            if lower[index] in {
                "ich", "und", "außerdem", "ausserdem", "danach", "übrigens", "uebrigens",
            } and index >= 2:
                return index
            index += 1
        if (lower[anchor] in TODO_INF or lower[anchor] in TODO_IMP) and anchor >= 3:
            return anchor
    if nxt == "note" and prev != "note":
        if lower[anchor] in PAST_STARTERS:
            return anchor
        for cue in PAST_CUES:
            if (
                len(cue) == 2
                and lower[anchor] == cue[0]
                and anchor + 1 < len(lower)
                and lower[anchor + 1] == cue[1]
                and anchor >= 2
            ):
                return anchor
    return None


def und_todo_cut(floor: int, anchor: int, lower: list[str]) -> int | None:
    for i in range(floor + 1, anchor):
        if lower[i] == "und" and i >= 2:
            return i
    return None


def split_at_type_changes(sentence: str) -> list[str]:
    words = sentence.split()
    if len(words) < 6:
        return [sentence]
    lower = [w.lower().strip(".,!?;:\"'„“") for w in words]
    found: list[tuple[int, str]] = []
    past_context = False
    for i, w in enumerate(lower):
        kind = anchor_kind(w, i == 0, past_context)
        if kind:
            found.append((i, kind))
            if kind == "note":
                past_context = True
    appt = appointment_start_index(lower)
    if appt is not None:
        found.append((appt, "event"))
    past = past_narrative_start_index(lower)
    if past is not None:
        found.append((past, "note"))

    found.sort(key=lambda x: (x[0], -kind_priority(x[1])))
    deduped: list[tuple[int, str]] = []
    for item in found:
        if deduped and deduped[-1][0] == item[0]:
            continue
        if deduped and deduped[-1][1] == "note" and item[1] == "todo":
            continue
        deduped.append(item)
    found = deduped

    if len(found) < 2:
        return [sentence]
    cuts: list[int] = []
    previous = found[0]
    for anchor in found[1:]:
        if anchor[1] != previous[1]:
            cut = boundary(anchor[0], previous[0], lower, previous[1], anchor[1])
            if cut is not None and cut > (cuts[-1] if cuts else 0) + 1 and cut < len(words):
                cuts.append(cut)
        elif anchor[1] == "todo" and previous[1] == "todo":
            und = und_todo_cut(previous[0], anchor[0], lower)
            if und is not None and und > (cuts[-1] if cuts else 0) + 1 and und < len(words):
                cuts.append(und)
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


def tokenize(text: str) -> list[str]:
    return re.findall(r"[0-9a-zäöüß:]+", text.lower())


def looks_like_appointment(words: list[str]) -> bool:
    return appointment_start_index(words) is not None


def looks_like_meeting(text: str, words: list[str]) -> bool:
    if any(c in text for c in MEETING_CUES):
        return True
    if "mit" not in words:
        return False
    mit = words.index("mit")
    after = words[mit + 1:]
    return any(w in PLACE_PREP for w in after)


def looks_like_past(words: list[str]) -> bool:
    return past_narrative_start_index(words) is not None


def looks_like_strong_todo(text: str, words: list[str]) -> bool:
    if any(p in text for p in TODO_PHRASES):
        return True
    return bool(words) and words[0] in TODO_IMP


def looks_like_todo(text: str, words: list[str]) -> bool:
    if any(p in text for p in TODO_PHRASES):
        return True
    if words and words[0] in TODO_IMP:
        return True
    if any(w in TODO_INF for w in words):
        return True
    return False


def day_offset(words: list[str]) -> int | None:
    if "übermorgen" in words or "uebermorgen" in words:
        return 2
    if "morgen" in words:
        return 1
    if "heute" in words:
        return 0
    for w in words:
        if w in WEEKDAYS:
            return 1  # any weekday → day cue present
    return None


def classify_kind(raw: str) -> str:
    text = raw.lower()
    words = tokenize(text)
    if not words:
        return "note"
    if any(words[0].startswith(p) for p in NOTE_PHRASES if " " not in p):
        return "note"
    if looks_like_past(words) and not looks_like_strong_todo(text, words):
        return "note"
    # Uhrzeit → Termin (wie CaptureClassifier.timeOfDay), inkl. „1330“.
    if (
        "uhr" in words
        or "halb" in words
        or any(":" in w for w in words)
        or any(is_compact_clock(w) for w in words)
    ):
        return "event"
    day = day_offset(words)
    if (looks_like_appointment(words) or looks_like_meeting(text, words)) and day is not None:
        return "event"
    # Explizites „Termin…“ ohne Infinitiv-Einkauf.
    if "termin" in words and not any(w in TODO_INF for w in words):
        return "event"
    if looks_like_todo(text, words):
        return "todo"
    if day is not None:
        return "event"
    return "note"


# (raw, expect_n, label, optional expected kinds)
CASES: list[tuple] = [
    (
        "Bananen kaufen und dann morgen mit Saskia um 13 Uhr in den Park",
        2,
        "und dann",
        None,
    ),
    (
        "Bananen kaufen außerdem morgen mit Saskia um 13 Uhr in den Park",
        2,
        "außerdem",
        None,
    ),
    (
        "Bananen kaufen morgen mit Saskia um 13 Uhr in den Park",
        2,
        "type-change",
        None,
    ),
    (
        "Milch holen und dann Arzttermin morgen um 10 Uhr",
        2,
        "und dann",
        None,
    ),
    (
        "Kauf Bananen und Milch und dann Termin mit Saskia",
        2,
        "lead-in merge",
        None,
    ),
    (
        "Zehn Eier morgen kaufen ich bin verabredet mit Saskia am Freitag",
        2,
        "verabredet cue",
        None,
    ),
    (
        "Arzttermin morgen um 10 Uhr",
        1,
        "single event",
        None,
    ),
    # Rico: eine Mic-Session, drei Absichten — ohne „und dann“.
    (
        "Hallo Käse kaufen Mit Saskia Dienst gehen am Freitag "
        "Gestern war ich einkaufen mit meiner Mam und da sowas krasses "
        "passiert du glaubst gar nicht",
        3,
        "rico three-intent",
        ["todo", "event", "note"],
    ),
    # Rico: Aufstehen / Saskia / Zimmer / Rosen — Pflicht-Cues + Und-Split.
    (
        "Morgen um 4:30 Uhr steh ich auf und dann gehe ich später noch mit Saskia "
        "am Nachmittag so 1330 wahrscheinlich im Dienst Ich muss mein Zimmer noch "
        "aufräumen Und neue Rosen noch kaufen",
        4,
        "rico wake-saskia-chores",
        ["event", "event", "todo", "todo"],
    ),
]


def main() -> int:
    failed = 0
    for row in CASES:
        raw, expect_n, label = row[0], row[1], row[2]
        expect_kinds = row[3] if len(row) > 3 else None
        segs = split_into_segments(raw)
        complete, live = partition_growing(raw)
        ok = len(segs) == expect_n
        if expect_n > 1:
            ok = ok and len(complete) == expect_n - 1 and live == segs[-1]
        kinds = [classify_kind(s) for s in segs]
        if expect_kinds is not None:
            ok = ok and kinds == expect_kinds
        status = "PASS" if ok else "FAIL"
        if not ok:
            failed += 1
        print(f"{status} [{label}] n={len(segs)} expect={expect_n} kinds={kinds}")
        print(f"  segs: {segs}")
        print(f"  complete={complete!r} live={live!r}")
    if failed:
        print(f"\n{failed} failed")
        return 1
    print(f"\nAll {len(CASES)} cases passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
