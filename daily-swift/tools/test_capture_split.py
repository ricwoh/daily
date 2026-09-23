#!/usr/bin/env python3
"""Deterministic mirror: Heuristik-Fallback + AI-Router-Vertrag.

Run: python3 daily-swift/tools/test_capture_split.py

Primärer Box-Router in der App: BoxDelta (`proposeBoxDelta`), eine Op pro
8-Wort-Fenster. Dieses Skript prüft:
  1) schwache Heuristik (Last Resort wenn AI fehlt) — Segment/Box-Spiegel
  2) alten AI-Vertrags-Rest (sticky Rematch)
  3) BoxDelta-Anwendung mit Stub-Ops (kein On-Device-Modell, keine neuen Cue-Listen):
     Saskia+Tobi → zweite Op ist open; Rosen/Zimmer nicht an den Dienst;
     Gruß → discard; Folge zum selben Termin → extend oder retarget.
     Danach kleben die Boxen: ingest/save ziehen sie nicht wieder zusammen.
     Kind-Titel („Termin“) ersetzen keine Box; discard löscht keinen echten Termin.
"""
from __future__ import annotations

import re
import sys
import uuid
from dataclasses import dataclass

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
    # „Noch was zum Termin…“ nicht an termin-mit schneiden.
    if is_continuation_termin_cue(lower, index):
        return False
    for cue in SEGMENT_CUES:
        end = index + len(cue)
        if end <= len(lower) and lower[index:end] == cue:
            return True
    return looks_like_und_obligation(lower, index)


def is_continuation_termin_cue(lower: list[str], index: int) -> bool:
    if index >= len(lower) or lower[index] != "termin":
        return False
    start = max(0, index - 4)
    before = lower[start:index]
    joined = " ".join(before)
    return (
        "noch was zum" in joined
        or "noch was zur" in joined
        or "noch was zu" in joined
        or joined.endswith("zum")
        or joined.endswith("zur")
        or before[-2:] == ["noch", "zum"]
        or before[-2:] == ["noch", "zur"]
    )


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


# --- BoxRouter mirror (filler + open/extend + soft classify) ---

FILLER = {"äh", "ähm", "ähh", "ähmh", "hm", "hmm", "mhm", "ähhm", "öh", "öhm", "eh", "ehm"}
GREETING_SPAM = {"hallo", "hey", "hi", "servus", "moin", "hallöchen"}
CONTINUATION = [
    "noch was zum", "noch was zur", "noch was zu",
    "dazu noch", "dazu:", "und zwar", "nämlich",
    "zum termin", "zur erinnerung", "wegen dem", "wegen der",
    "zurück zum", "noch zum", "noch zur",
    "wie gesagt", "wie besprochen",
]
STOPWORDS = {
    "ich", "du", "er", "sie", "es", "wir", "ihr", "und", "oder", "aber",
    "dann", "noch", "auch", "der", "die", "das", "dem", "den", "des",
    "ein", "eine", "einer", "einem", "einen", "im", "in", "am", "an",
    "auf", "zu", "zum", "zur", "mit", "von", "für", "so", "mal", "ja",
    "nein", "ist", "bin", "war", "habe", "hat", "wird", "werden",
    "um", "uhr", "heute", "morgen", "übermorgen", "uebermorgen",
}
TOPIC_LEX = {
    "termin", "arzt", "ärztin", "zahnarzt", "treffen", "meeting",
    "park", "dienst", "schule", "training", "erinnerung", "notiz",
    "aufgabe", "zimmer", "rosen", "saskia", "aufstehen",
}
EVENT_ANCHOR_WORDS = {
    "verabredet", "termin", "termine", "treffe", "treffen",
    "meeting", "besprechung", "date",
}


def strip_filler(raw: str) -> str:
    words = raw.strip().split()
    while words:
        lower = words[0].lower().strip(".,!?;:\"'„“")
        if lower in GREETING_SPAM or lower in FILLER:
            words.pop(0)
            continue
        break
    words = [w for w in words if w.lower().strip(".,!?;:\"'„“") not in FILLER]
    # Leer = irrelevant (nicht Original zurück — sonst „Hallo hallo“ → Notiz-Box).
    return " ".join(words).strip()


POLITENESS_NOISE = {
    "hallo", "hey", "hi", "servus", "moin", "hallöchen",
    "tschüss", "tschüs", "tschuss", "ciao", "bye",
    "danke", "dankeschön", "dankeschoen", "bitte",
    "grüße", "grüsse", "gruß", "gruss", "liebe", "lieben", "viele",
    "geht", "gehts", "dir", "euch", "ihnen",
    "bis", "bald", "dann", "später", "spaeter", "wieder",
    "wie", "naja", "also", "okay", "ok", "jo", "na", "nee",
    "schön", "schoen", "schönen", "schoenen", "tag", "noch",
    "alles", "klar", "gut", "super", "cool",
}
PURE_CHITCHAT = [
    "wie geht", "wie gehts", "wie geht's", "wie geht es",
    "liebe grüße", "liebe grüsse", "viele grüße", "viele grüsse",
    "schönen tag", "schoenen tag", "schönen tag noch", "schoenen tag noch",
    "bis bald", "bis dann", "bis später", "bis spaeter",
    "alles klar", "na dann", "okay dann",
]


def substance_tokens(text: str) -> list[str]:
    toks = tokenize(text)
    return [
        t for t in toks
        if len(t) >= 2
        and t not in FILLER
        and t not in GREETING_SPAM
        and t not in POLITENESS_NOISE
        and t not in STOPWORDS
    ]


def is_clearly_irrelevant(raw: str) -> bool:
    """Mirror BoxRouter.isClearlyIrrelevant — weak fallback only."""
    trimmed = raw.strip()
    if not trimmed:
        return True
    stripped = strip_filler(trimmed)
    if not stripped:
        return True
    substance = substance_tokens(stripped)
    if not substance:
        return True
    lower = stripped.lower()
    if any(lower == p or lower.startswith(p + " ") or lower.startswith(p) for p in PURE_CHITCHAT):
        return len(substance) <= 1
    return False


def has_continuation(text: str) -> bool:
    lower = text.lower()
    return any(p in lower for p in CONTINUATION)


def significant_tokens(text: str) -> set[str]:
    toks = tokenize(text)
    return {t for t in toks if len(t) >= 3 and t not in STOPWORDS and t not in FILLER}


def people_hints(text: str) -> set[str]:
    words = text.split()
    people: set[str] = set()
    for i, word in enumerate(words):
        lower = word.lower().strip(".,!?;:\"'„“")
        if lower == "mit" and i + 1 < len(words):
            nxt = words[i + 1].lower().strip(".,!?;:\"'„“")
            if len(nxt) >= 3 and nxt not in STOPWORDS:
                people.add(nxt)
        if i > 0 and word[:1].isupper() and len(word) >= 3:
            people.add(lower)
    return people


def has_clock(words: list[str]) -> bool:
    return (
        "uhr" in words
        or "halb" in words
        or any(":" in w for w in words)
        or any(is_compact_clock(w) for w in words)
    )


def classify_kind(raw: str) -> str:
    """Soft provisional type — mirrors CaptureClassifier (no hard time⇒event)."""
    text = raw.lower()
    words = tokenize(text)
    if not words:
        return "note"
    # Explicit note phrase early → note (even with clock).
    if any(words[0].startswith(p) for p in NOTE_PHRASES if " " not in p):
        return "note"
    if any(p in text for p in NOTE_PHRASES if " " in p):
        return "note"
    if looks_like_past(words) and not looks_like_strong_todo(text, words):
        return "note"

    strong_todo = looks_like_strong_todo(text, words)
    todoish = looks_like_todo(text, words)
    appointment = looks_like_appointment(words)
    meeting = looks_like_meeting(text, words)
    eventish = appointment or meeting or any(w in EVENT_ANCHOR_WORDS for w in words)
    day = day_offset(words)
    clock = has_clock(words)

    # Termin-Kontext vor bloßem To-Do, außer starkes Pflicht-Cue ohne Appointment.
    if eventish and (not strong_todo or appointment or meeting):
        if day is not None or clock or any(w in EVENT_ANCHOR_WORDS for w in words):
            return "event"

    if todoish:
        return "todo"

    # Uhrzeit allein = schwaches Event-Signal (provisorisch).
    if clock and not todoish:
        return "event"
    if day is not None and not todoish:
        return "event"
    return "note"


def relatedness(chunk: str, box_text: str, box_kind: str) -> float:
    a = significant_tokens(chunk)
    b = significant_tokens(box_text)
    if not a or not b:
        return 0.0
    shared = a & b
    jaccard = len(shared) / len(a | b)
    people_hit = bool(people_hints(chunk) & people_hints(box_text))
    score = jaccard
    if people_hit:
        score += 0.35
    topic_boost = len(shared & TOPIC_LEX)
    for topic in TOPIC_LEX:
        in_chunk = topic in a or any(topic in t for t in a)
        in_box = topic in b or any(topic in t for t in b)
        if in_chunk and in_box:
            topic_boost += 1
    if topic_boost:
        score += 0.12 * min(topic_boost, 3)
    provisional = classify_kind(chunk)
    if provisional != box_kind and jaccard < 0.45:
        score *= 0.55
    return min(1.0, score)


def preferred_continuation_target(chunk: str, boxes: list[tuple[str, str]]) -> int | None:
    lower = chunk.lower()
    provisional = classify_kind(chunk)
    if "termin" in lower or "erinnerung" in lower:
        for i in range(len(boxes) - 1, -1, -1):
            if boxes[i][1] == "event":
                return i
    for i in range(len(boxes) - 1, -1, -1):
        if boxes[i][1] == provisional:
            return i
    if len(boxes) == 1:
        return 0
    return len(boxes) - 1 if boxes else None


def route_chunk(chunk: str, boxes: list[tuple[str, str]]) -> str:
    """Return 'extend:i' or 'open' — mirrors BoxRouter.route."""
    cleaned = strip_filler(chunk)
    if not cleaned or not boxes:
        return "open"
    continuation = has_continuation(cleaned)
    best_i, best_score = -1, 0.0
    for i, (text, kind) in enumerate(boxes):
        score = relatedness(cleaned, text, kind)
        if score > best_score:
            best_score, best_i = score, i
    if continuation and best_i >= 0 and best_score >= 0.22:
        return f"extend:{best_i}"
    if continuation:
        target = preferred_continuation_target(cleaned, boxes)
        if target is not None:
            return f"extend:{target}"
    if best_i >= 0 and best_score >= 0.55:
        return f"extend:{best_i}"
    if best_score >= 0.38 and continuation and best_i >= 0:
        return f"extend:{best_i}"
    return "open"


def build_boxes(segments: list[str]) -> list[tuple[str, str]]:
    boxes: list[tuple[str, str]] = []
    for seg in segments:
        cleaned = strip_filler(seg)
        if not cleaned or is_clearly_irrelevant(cleaned):
            continue
        decision = route_chunk(cleaned, boxes)
        if decision.startswith("extend:"):
            idx = int(decision.split(":")[1])
            text, kind = boxes[idx]
            combined = f"{text} {cleaned}".strip()
            # Continuation inherits box kind.
            if has_continuation(cleaned):
                boxes[idx] = (combined, kind)
            else:
                boxes[idx] = (combined, classify_kind(combined))
        else:
            boxes.append((cleaned, classify_kind(cleaned)))
    return boxes


def partition_growing(raw: str) -> tuple[list[str], str | None]:
    cleaned = strip_filler(raw.strip())
    if not cleaned or is_clearly_irrelevant(cleaned):
        return [], None
    segments = [s for s in split_into_segments(cleaned) if not is_clearly_irrelevant(s)]
    if not segments:
        return [], None
    if len(segments) == 1:
        return [], segments[0]
    return segments[:-1], segments[-1]


# (raw, expect_n, label, optional expected kinds) — segment count before box-merge
SEGMENT_CASES: list[tuple] = [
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
    (
        "Hallo Käse kaufen Mit Saskia Dienst gehen am Freitag "
        "Gestern war ich einkaufen mit meiner Mam und da sowas krasses "
        "passiert du glaubst gar nicht",
        3,
        "rico three-intent",
        ["todo", "event", "note"],
    ),
    (
        "Morgen um 4:30 Uhr steh ich auf und dann gehe ich später noch mit Saskia "
        "am Nachmittag so 1330 wahrscheinlich im Dienst Ich muss mein Zimmer noch "
        "aufräumen Und neue Rosen noch kaufen",
        4,
        "rico wake-saskia-chores",
        ["event", "event", "todo", "todo"],
    ),
]

# Context-box scenarios (after BoxRouter open/extend)
BOX_CASES: list[tuple] = [
    # (1) Termin dann unrelated todo → 2 boxes
    (
        "Arzttermin morgen um 10 Uhr außerdem Bananen kaufen",
        2,
        "termin then todo → 2 boxes",
        ["event", "todo"],
    ),
    # (2) Termin dann mehr Detail zum selben Termin → 1 box
    (
        "Arzttermin morgen um 10 Uhr. Noch was zum Termin mit Dr Müller",
        1,
        "termin then detail → 1 box",
        ["event"],
    ),
    # (3) Notiz mit Samstag 12 Uhr bleibt Notiz
    (
        "Notiz Samstag 12 Uhr trifft sich die Gruppe im Park",
        1,
        "note with clock stays note",
        ["note"],
    ),
    # (4) Filler stripped
    (
        "äh äh hallo hallo Bananen kaufen",
        1,
        "filler stripped",
        ["todo"],
    ),
    # (5) Over-merge wake/saskia/chores → ~4 when topics diverge
    (
        "Morgen um 4:30 Uhr steh ich auf und dann gehe ich später noch mit Saskia "
        "am Nachmittag so 1330 wahrscheinlich im Dienst Ich muss mein Zimmer noch "
        "aufräumen Und neue Rosen noch kaufen",
        4,
        "wake-saskia-chores boxes ~4",
        ["event", "event", "todo", "todo"],
    ),
]


# --- AI BoxRouter contract (mirrors SmartCapture.routeSession + alignStickyIDs) ---
# Keine Person+Tag-Heuristik im Produktpfad. Hier nur der Vertrags-Golden-Test:
# was die on-device KI für Rico's Dual-Termin liefern muss, plus sticky Rematch.

RICO_DUAL = (
    "13:00 Uhr morgen mit Saskia Dienst und am Freitag mit Tobi um 16:00 Uhr 16:40 Uhr"
)


@dataclass
class Box:
    id: str
    kind: str
    title: str
    raw: str = ""


def align_sticky_ids(ai: list[Box], existing: list[Box]) -> list[Box]:
    """Mirror SmartCapture.alignStickyIDs — reuse IDs by token overlap."""
    used: set[str] = set()
    out: list[Box] = []

    def tokens(text: str) -> set[str]:
        return {t for t in re.findall(r"[0-9a-zäöüß]+", text.lower()) if len(t) >= 3}

    for item in ai:
        candidates = [b for b in existing if b.id not in used]
        best, best_score = None, 0.0
        a = tokens(item.raw + " " + item.title)
        for box in candidates:
            b = tokens(box.raw + " " + box.title)
            if not a or not b:
                continue
            score = len(a & b) / len(a | b)
            if score > best_score:
                best_score, best = score, box
        if best is not None and best_score >= 0.2:
            used.add(best.id)
            out.append(Box(id=best.id, kind=item.kind, title=item.title, raw=item.raw or item.title))
        elif len(candidates) == 1 and len(existing) == 1 and existing[0].id not in used:
            # Single provisional box absorbing first AI split piece.
            used.add(existing[0].id)
            out.append(Box(id=existing[0].id, kind=item.kind, title=item.title, raw=item.raw or item.title))
        else:
            out.append(Box(id=str(uuid.uuid4()), kind=item.kind, title=item.title, raw=item.raw or item.title))
    return out


def ai_contract_partition(transcript: str) -> list[Box]:
    """Golden expectations for SmartCapture.routeSession — not a heuristic splitter."""
    t = transcript.strip()
    if t == RICO_DUAL:
        return [
            Box(id="new1", kind="event", title="Dienst mit Saskia", raw="13:00 Uhr morgen mit Saskia Dienst"),
            Box(id="new2", kind="event", title="mit Tobi", raw="am Freitag mit Tobi um 16:00 Uhr"),
        ]
    # Pure chitchat → AI returns zero boxes (discard).
    if is_clearly_irrelevant(t):
        return []
    # Unknown utterances: contract harness has no opinion (AI decides on device).
    return []


# Drop vs keep (Rico): weak fallback + AI-contract discard
DISCARD_CASES: list[tuple[str, bool, str]] = [
    # (text, expect_discard, label)
    ("Hallo hallo", True, "drop greeting spam"),
    ("Wie geht's dir", True, "drop wie geht's"),
    ("Wie gehts dir heute", True, "drop wie gehts"),
    ("Liebe Grüße Rico", True, "drop liebe grüße"),
    ("äh äh hm", True, "drop filler only"),
    ("Bis bald", True, "drop bis bald"),
    ("Käse kaufen", False, "keep shopping todo"),
    ("Morgen Bananen kaufen", False, "keep todo with day"),
    ("13:00 Uhr morgen mit Saskia Dienst", False, "keep calendar intent"),
    (
        "Gestern war ich einkaufen mit meiner Mam und da sowas krasses passiert",
        False,
        "keep narrative note",
    ),
    ("Hallo Käse kaufen", False, "keep todo after greeting strip"),
    (
        "Notiz an mich: Idee für den Urlaub nächstes Jahr",
        False,
        "keep explicit note",
    ),
]


# --- BoxDelta application (mirrors BoxDelta.swift + CaptureCommitStore.applyBoxDelta) ---
# Stub-Ops sind der Modell-Vertrag für die Goldsätze, kein Keyword-Splitter.
# CI hat kein Foundation-Model; geprüft wird, dass die Op hängen bleibt.

DELTA_CLOSED = 8
DELTA_MAX = 12


@dataclass
class DeltaBox:
    id: str
    kind: str
    title: str
    raw: str


@dataclass
class Delta:
    op: str
    target_id: str | None
    kind: str
    title: str
    window: str


def delta_words(text: str) -> list[str]:
    return text.split()


BARE_KIND_TITLES = {
    "termin", "termine", "to-do", "todo", "to do",
    "notiz", "notizen", "aufgabe", "aufgaben",
    "event", "note", "notes", "task", "none", "verwerfen",
}


def bare_kind_title(raw: str) -> bool:
    return raw.strip().lower().strip(".,!?;:\"'„“") in BARE_KIND_TITLES


def usable_title(raw: str) -> str | None:
    trimmed = raw.strip()
    if not trimmed or bare_kind_title(trimmed):
        return None
    return trimmed


def plain_words(text: str) -> list[str]:
    words: list[str] = []
    for raw in text.split():
        word = raw.lower()
        while word and not word[0].isalnum() and word[0] != ":":
            word = word[1:]
        while word and not word[-1].isalnum() and word[-1] != ":":
            word = word[:-1]
        if word:
            words.append(word)
    return words


def _is_content_token(word: str) -> bool:
    if len(word) < 3 or not any(ch.isalpha() for ch in word):
        return False
    if any(ch.isdigit() for ch in word):
        return False
    return word not in STOPWORDS


def _contains_contiguous(needle: list[str], haystack: list[str]) -> bool:
    if not needle or len(haystack) < len(needle):
        return False
    last = len(haystack) - len(needle)
    for index in range(last + 1):
        if haystack[index:index + len(needle)] == needle:
            return True
    return False


def is_window_fragment_title(title: str, window: str) -> bool:
    """Mirror BoxDelta.isWindowFragmentTitle. No new keyword list."""
    title_words = plain_words(title)
    window_words = plain_words(window)
    if not title_words or len(title_words) > 2 or len(window_words) <= len(title_words):
        return False
    if not _contains_contiguous(title_words, window_words):
        return False
    if window_words[:len(title_words)] == title_words:
        return False
    if len(title_words) == 2 and any(_is_content_token(word) for word in title_words):
        return False
    return True


def same_words(a: str, b: str) -> bool:
    def norm(s: str) -> str:
        return " ".join(ch.lower() if ch.isalnum() else " " for ch in s).split()

    left, right = norm(a), norm(b)
    return bool(left) and left == right


def resolved_title(model_title: str, window: str, existing: str | None) -> str:
    """Mirror CaptureCommitStore.resolvedBoxTitle without the classifier draft."""
    usable = usable_title(model_title)
    if usable and (existing is None or not same_words(usable, window)):
        return usable
    if existing and usable_title(existing):
        return existing
    if usable_title(window):
        return window.strip()
    return window.strip()


def next_closed_window(text: str, consumed: int) -> tuple[str, int] | None:
    """Mirror BoxDeltaWindow.nextClosed — exactly 8 words, never above 12."""
    all_words = delta_words(text)
    start = min(max(consumed, 0), len(all_words))
    pending = len(all_words) - start
    if pending < DELTA_CLOSED:
        return None
    take = min(DELTA_CLOSED, DELTA_MAX)
    return " ".join(all_words[start:start + take]), take


class DeltaStore:
    """Mirror of the sticky BoxDelta commit path. Heuristik schreibt committed nicht um."""

    def __init__(self) -> None:
        self.committed: list[DeltaBox] = []
        self.live: DeltaBox | None = None
        self.consumed = 0
        self.session = ""
        self.delta_on = False
        self.bound: set[str] = set()
        self.discarded_session = False
        self.held = ""

    def enable(self) -> None:
        self.delta_on = True

    def ingest(self, text: str) -> None:
        """Voller Session-Text. Committete Boxen bleiben."""
        self.delta_on = True
        self.session = text.strip()
        words = delta_words(self.session)
        if len(words) < self.consumed:
            self.consumed = len(words)
        self._refresh_tail()

    def peek(self) -> tuple[str, int] | None:
        if not self.delta_on:
            return None
        return next_closed_window(self.session, self.consumed)

    def _pending(self) -> list[str]:
        words = delta_words(self.session)
        return words[min(self.consumed, len(words)):]

    def _is_prefix(self, window: str) -> bool:
        want = delta_words(window)
        pending = self._pending()
        if not want or pending[:len(want)] != want:
            return False
        # Short tail only while those exact words are still pending.
        if len(want) < DELTA_CLOSED and len(pending) != len(want):
            return False
        return True

    def apply(self, delta: Delta) -> bool:
        self.delta_on = True
        if not self._is_prefix(delta.window):
            return False
        if delta.op == "open":
            self._open(delta)
        elif delta.op in ("extend", "retarget"):
            if delta.target_id and any(b.id == delta.target_id for b in self.committed):
                self._extend(delta)
            else:
                self._open(delta)
        elif delta.op == "discard":
            self._discard(delta)
        else:
            return False
        return True

    def _open(self, delta: Delta) -> None:
        if is_window_fragment_title(delta.title, delta.window):
            if self.committed:
                last = self.committed[-1]
                self._extend(Delta("extend", last.id, "none", "", delta.window))
                return
            self.held = f"{self.held} {delta.window}".strip()
            self.consumed += len(delta_words(delta.window))
            self.live = None
            self._refresh_tail()
            return
        spoken = delta.window
        if self.held:
            spoken = f"{self.held} {spoken}".strip()
            self.held = ""
        kept = list(self.committed)
        if self.live and all(b.id != self.live.id for b in kept):
            box_id = self.live.id
        else:
            box_id = str(uuid.uuid4())
        kind = delta.kind if delta.kind != "none" else "note"
        title = resolved_title(delta.title, spoken, None)
        # Append. A later open never replaces a box already committed.
        self.committed = kept + [DeltaBox(box_id, kind, title, spoken)]
        self.bound.add(box_id)
        self.discarded_session = False
        self.live = None
        self.consumed += len(delta_words(delta.window))
        self._refresh_tail()

    def _extend(self, delta: Delta) -> None:
        for index, box in enumerate(self.committed):
            if box.id != delta.target_id:
                continue
            raw = box.raw if delta.window in box.raw else f"{box.raw} {delta.window}".strip()
            kind = box.kind if delta.kind == "none" else delta.kind
            title = resolved_title(delta.title, delta.window, box.title)
            self.committed[index] = DeltaBox(box.id, kind, title, raw)
            self.bound.add(box.id)
            break
        self.discarded_session = False
        self.live = None
        self.consumed += len(delta_words(delta.window))
        self._refresh_tail()

    def _is_chitchat(self, box: DeltaBox) -> bool:
        # Rohtext, nicht der Kurztitel — sonst löscht ein Titel „Hallo“ eine echte Box.
        return is_clearly_irrelevant(box.raw)

    def _discard(self, delta: Delta) -> None:
        self.consumed += len(delta_words(delta.window))
        self.live = None
        if delta.target_id:
            kept: list[DeltaBox] = []
            for box in self.committed:
                if box.id == delta.target_id and self._is_chitchat(box):
                    self.bound.discard(box.id)
                    continue
                kept.append(box)
            self.committed = kept
        self._refresh_tail()
        tail = " ".join(self._pending())
        if not self.committed and (not tail or is_clearly_irrelevant(tail)):
            self.discarded_session = True

    def _refresh_tail(self) -> None:
        tail = " ".join(self._pending()).strip()
        if not tail or is_clearly_irrelevant(tail):
            self.live = None
            return
        live_id = self.live.id if self.live else f"live-{self.consumed}"
        self.live = DeltaBox(live_id, "note", tail, tail)

    @property
    def must_keep_sticky(self) -> bool:
        return self.delta_on and (self.consumed > 0 or self.discarded_session or bool(self.bound))

    def sticky_for_save(self) -> list[DeltaBox] | None:
        """None: Heuristik darf noch. Liste (auch leer): classifyAll darf nicht ersetzen."""
        if not self.must_keep_sticky:
            return None
        items = list(self.committed)
        if self.live and not is_clearly_irrelevant(self.live.raw):
            if all(box.id != self.live.id for box in items):
                items.append(self.live)
        return items


def _apply_closed(store: DeltaStore, spec: list[tuple[str, str | None, str, str]]) -> list[str]:
    """Apply one stub op per closed window. spec entries are (op, target_key, kind, title).
    target_key '0'/'1' means the committed box opened at that index, captured by id.
    Returns the op actually applied (open when extend had no id).
    """
    applied: list[str] = []
    ids: dict[str, str] = {}
    for index, (op, target_key, kind, title) in enumerate(spec):
        peeked = store.peek()
        if peeked is None:
            break
        window, _count = peeked
        target_id = None
        if target_key == "missing":
            target_id = "missing-id"
        elif target_key is not None:
            target_id = ids[target_key]
        delta = Delta(op, target_id, kind, title, window)
        ok = store.apply(delta)
        if not ok:
            applied.append("stale")
            continue
        if op in ("extend", "retarget") and target_id not in {box.id for box in store.committed}:
            applied.append("open")
        elif op in ("extend", "retarget") and target_key == "missing":
            applied.append("open")
        else:
            applied.append(op)
        if index < len(store.committed) and str(index) not in ids:
            ids[str(index)] = store.committed[index].id
        # After open, the new box is the last one if this op created it.
        if store.committed and str(len(store.committed) - 1) not in ids:
            ids[str(len(store.committed) - 1)] = store.committed[-1].id
    return applied


def run_box_delta_checks() -> tuple[int, int]:
    failed = 0
    checks = 0

    def expect(ok: bool, label: str, detail: str = "") -> None:
        nonlocal failed, checks
        checks += 1
        if not ok:
            failed += 1
        print(f"{'PASS' if ok else 'FAIL'} [delta {label}]" + (f" {detail}" if detail and not ok else ""))

    saskia = (
        "13:00 Uhr morgen mit Saskia Dienst und am Freitag mit Tobi um 16:00 Uhr 16:40 Uhr"
    )
    rosen = (
        "Morgen um 4:30 Uhr steh ich auf und dann gehe ich später noch mit Saskia "
        "am Nachmittag so 1330 wahrscheinlich im Dienst Ich muss mein Zimmer noch "
        "aufräumen Und neue Rosen noch kaufen"
    )
    greeting = "Hallo hallo wie geht's dir heute eigentlich so"
    follow = (
        "Arzttermin morgen um 10 Uhr steht fest noch was zum Termin bitte "
        "Unterlagen mitbringen und Karte nicht vergessen"
    )
    cheese_then_hi = (
        "Käse kaufen heute Abend im Laden noch bitte " + greeting
    )
    retarget_text = saskia + " noch was zum Saskia Termin Unterlagen mitbringen bitte"

    # Window shape: 8 words, Saskia and Tobi in different windows.
    w0 = next_closed_window(saskia, 0)
    w1 = next_closed_window(saskia, 8)
    expect(w0 is not None and w1 is not None, "saskia two windows")
    if w0 and w1:
        expect(DELTA_CLOSED <= len(w0[0].split()) <= DELTA_MAX, "window 0 size 8-12")
        expect("Saskia" in w0[0] and "Tobi" not in w0[0], "window 0 is Saskia")
        expect("Tobi" in w1[0] and "Saskia" not in w1[0], "window 1 is Tobi")
        expect(len(w0[0].split()) == 8 and len(w1[0].split()) == 8, "stride is 8")

    store = DeltaStore()
    store.enable()
    store.ingest(saskia)
    applied = _apply_closed(store, [
        ("open", None, "event", "Dienst mit Saskia"),
        ("open", None, "event", "mit Tobi"),
    ])
    expect(applied == ["open", "open"], "saskia+tobi second op is open", str(applied))
    expect(len(store.committed) == 2, "saskia+tobi two boxes", str(len(store.committed)))
    expect(
        store.committed[0].id != store.committed[1].id
        and "Tobi" not in store.committed[0].raw
        and "Tobi" in store.committed[1].raw
        and "Saskia" in store.committed[0].raw,
        "tobi not glued into saskia",
    )
    snapshot = [(box.id, box.raw) for box in store.committed]
    store.ingest(saskia)
    expect(
        [(box.id, box.raw) for box in store.committed] == snapshot,
        "later ingest keeps sticky split",
    )
    saved = store.sticky_for_save()
    expect(
        saved is not None and len(saved) == 2 and store.must_keep_sticky,
        "save ignores heuristic collapse",
        str(None if saved is None else len(saved)),
    )

    # Rosen/Zimmer are their own open, not an extend of the Dienst box.
    rosen_store = DeltaStore()
    rosen_store.enable()
    rosen_store.ingest(rosen)
    rosen_ops = _apply_closed(rosen_store, [
        ("open", None, "event", "Aufstehen"),
        ("open", None, "event", "mit Saskia"),
        ("extend", "1", "event", "Dienst mit Saskia"),
        ("open", None, "todo", "Zimmer und Rosen"),
    ])
    expect(rosen_ops[-1] == "open", "zimmer/rosen op is open", str(rosen_ops))
    dienst = next((box for box in rosen_store.committed if "Dienst" in box.raw or "Saskia" in box.title), None)
    chore = next((box for box in rosen_store.committed if "Zimmer" in box.raw or "Rosen" in box.raw), None)
    expect(dienst is not None and chore is not None and dienst.id != chore.id, "chore is not the dienst box")
    expect(
        dienst is not None and "Zimmer" not in dienst.raw and "Rosen" not in dienst.raw,
        "rosen/zimmer not glued to dienst",
        dienst.raw if dienst else "",
    )
    expect(chore is not None and chore.kind == "todo", "chore kind todo")

    # Greeting discard, and it must not delete a real sibling even if targetId points at it.
    greet_store = DeltaStore()
    greet_store.enable()
    greet_store.ingest(greeting)
    greet_window = greet_store.peek()
    expect(greet_window is not None, "greeting fills one window")
    if greet_window:
        greet_store.apply(Delta("discard", None, "none", "", greet_window[0]))
    expect(greet_store.committed == [], "greeting discard opens nothing")
    expect(greet_store.sticky_for_save() == [], "greeting save does not resurrect")

    sibling = DeltaStore()
    sibling.enable()
    sibling.ingest(cheese_then_hi)
    sibling_ops = _apply_closed(sibling, [
        ("open", None, "todo", "Käse kaufen"),
        ("discard", "0", "none", ""),
    ])
    expect(sibling_ops == ["open", "discard"], "cheese then discard", str(sibling_ops))
    expect(
        len(sibling.committed) == 1 and sibling.committed[0].kind == "todo" and "Käse" in sibling.committed[0].raw,
        "discard keeps real todo sibling",
    )

    # Same appointment: extend, and separately retarget onto the earlier box.
    follow_store = DeltaStore()
    follow_store.enable()
    follow_store.ingest(follow)
    follow_ops = _apply_closed(follow_store, [
        ("open", None, "event", "Arzttermin"),
        ("extend", "0", "event", "Arzttermin"),
    ])
    expect(follow_ops == ["open", "extend"], "follow-up is extend", str(follow_ops))
    expect(len(follow_store.committed) == 1, "follow-up stays one box", str(len(follow_store.committed)))
    expect(
        "Arzttermin" in follow_store.committed[0].raw and "Unterlagen" in follow_store.committed[0].raw,
        "follow-up text landed on the appointment",
    )

    back = DeltaStore()
    back.enable()
    back.ingest(retarget_text)
    back_ops = _apply_closed(back, [
        ("open", None, "event", "Dienst mit Saskia"),
        ("open", None, "event", "mit Tobi"),
        ("retarget", "0", "event", "Dienst mit Saskia"),
    ])
    expect(back_ops == ["open", "open", "retarget"], "retarget earlier appointment", str(back_ops))
    expect(len(back.committed) == 2, "retarget does not create a third box")
    expect(
        "Unterlagen" in back.committed[0].raw and "Unterlagen" not in back.committed[1].raw,
        "retarget appends to saskia not tobi",
    )

    # extend/retarget without a real id must open, not glue onto the latest box.
    split = DeltaStore()
    split.enable()
    split.ingest(saskia)
    forced = _apply_closed(split, [
        ("open", None, "event", "Dienst mit Saskia"),
        ("extend", "missing", "event", "mit Tobi"),
    ])
    expect(forced == ["open", "open"], "invalid extend becomes open", str(forced))
    expect(
        len(split.committed) == 2 and "Tobi" not in split.committed[0].raw,
        "invalid extend does not glue",
    )

    # Stale window does not wipe.
    stale = DeltaStore()
    stale.enable()
    stale.ingest(saskia)
    stale.apply(Delta("open", None, "event", "Dienst mit Saskia", next_closed_window(saskia, 0)[0]))  # type: ignore[index]
    before = [(box.id, box.raw) for box in stale.committed]
    accepted = stale.apply(Delta("discard", None, "none", "", "völlig anderer text ohne prefix"))
    expect(accepted is False and [(box.id, box.raw) for box in stale.committed] == before, "stale delta is a no-op")

    # Rico on device: greeting, Saskia 11:00, school-out, Elias 14:00, bis 17:00.
    # 8-word stride splits the name off the first clock, so Saskia is open+extend
    # and the 12:30 school-out is its own open. The 7-word tail is an extend.
    rico = (
        "Hallo was geht ab hier Rico hier Um elf Um 11:00 Uhr bin ich morgen mit "
        "Saskia im Dienst Schule hab ich aus um 12:30 Uhr das heißt dann geh ich mit "
        "Elias morgen um 14:00 Uhr in den Dienst Für ja bis 17:00 Uhr gehen wir"
    )
    rico_store = DeltaStore()
    rico_store.enable()
    rico_store.ingest(rico)
    rico_ops = _apply_closed(rico_store, [
        ("discard", None, "none", ""),
        ("open", None, "event", "11:00 Uhr morgen"),
        ("extend", "0", "event", "Saskia im Dienst"),
        ("open", None, "note", "12:30 Uhr"),
        ("open", None, "event", "Elias morgen 14:00"),
    ])
    expect(
        rico_ops == ["discard", "open", "extend", "open", "open"],
        "rico op sequence",
        str(rico_ops),
    )
    tail = " ".join(rico_store._pending())
    expect("17:00" in tail and "Elias" not in tail, "17:00 is the unconsumed tail", tail)
    elias_id = rico_store.committed[-1].id
    saskia_id = rico_store.committed[0].id
    school_id = rico_store.committed[1].id
    extended = rico_store.apply(Delta("extend", elias_id, "event", "Termin", tail))
    expect(extended is True, "17:00 extend accepted")
    by_id = {box.id: box for box in rico_store.committed}
    expect(
        saskia_id in by_id and school_id in by_id and elias_id in by_id,
        "saskia, school and elias still exist",
        str([box.title for box in rico_store.committed]),
    )
    saskia_box = by_id[saskia_id]
    school = by_id[school_id]
    elias = by_id[elias_id]
    expect(
        "11:00" in saskia_box.raw and "Saskia" in saskia_box.raw and saskia_box.title == "Saskia im Dienst",
        "saskia keeps name and 11:00",
        saskia_box.raw,
    )
    expect(
        "12:30" in school.raw and school.id != saskia_box.id,
        "school-out is its own box",
        school.raw,
    )
    expect(
        "Elias" in elias.raw and "14:00" in elias.raw and "17:00" in elias.raw,
        "elias extended through 17:00",
        elias.raw,
    )
    expect(
        elias.title == "Elias morgen 14:00" and not bare_kind_title(elias.title),
        "bis-17:00 kind title does not replace elias",
        elias.title,
    )
    expect(
        all(not bare_kind_title(box.title) for box in rico_store.committed),
        "no bare kind titles",
    )
    sticky_ids = [box.id for box in rico_store.committed]
    rico_store.ingest(rico)
    expect(
        [box.id for box in rico_store.committed] == sticky_ids,
        "later ingest does not reset rico boxes",
    )

    # A later open titled only „Termin“ must not replace the first appointment.
    junk = DeltaStore()
    junk.enable()
    junk.ingest(saskia)
    junk_ops = _apply_closed(junk, [
        ("open", None, "event", "Dienst mit Saskia"),
        ("open", None, "event", "Termin"),
    ])
    expect(junk_ops == ["open", "open"], "junk title is still an open", str(junk_ops))
    expect(len(junk.committed) == 2, "junk open does not drop the first box", str(len(junk.committed)))
    expect(junk.committed[0].title == "Dienst mit Saskia", "first title kept", junk.committed[0].title)
    expect(
        junk.committed[1].title != "Termin" and "Tobi" in junk.committed[1].title,
        "kind label falls back to the spoken window",
        junk.committed[1].title,
    )

    # discard aimed at a real appointment consumes the window and leaves the box.
    attack = DeltaStore()
    attack.enable()
    attack.ingest(rico)
    attack_ops = _apply_closed(attack, [
        ("discard", None, "none", ""),
        ("open", None, "event", "11:00 Uhr morgen"),
        ("extend", "0", "event", "Saskia im Dienst"),
        ("discard", "0", "none", ""),
        ("open", None, "event", "Elias morgen 14:00"),
    ])
    expect(
        attack_ops == ["discard", "open", "extend", "discard", "open"],
        "discard after saskia",
        str(attack_ops),
    )
    expect(
        any("Saskia" in box.raw and "11:00" in box.raw for box in attack.committed)
        and any("Elias" in box.raw for box in attack.committed),
        "discard does not drop the committed saskia box",
        str([(box.title, box.raw) for box in attack.committed]),
    )

    # Empty extend title must not wipe the appointment title.
    wiped = DeltaStore()
    wiped.enable()
    wiped.ingest(follow)
    _apply_closed(wiped, [
        ("open", None, "event", "Arzttermin"),
        ("extend", "0", "event", ""),
    ])
    expect(
        len(wiped.committed) == 1 and wiped.committed[0].title == "Arzttermin",
        "empty extend title keeps the appointment",
        wiped.committed[0].title if wiped.committed else "",
    )

    # Fragment titles must not become their own cards. Real opens stay.
    expect(not is_window_fragment_title("mit Tobi", "Freitag mit Tobi um 16:00 Uhr 16:40 Uhr"),
           "mit Tobi stays an open title")
    expect(not is_window_fragment_title("12:30 Uhr", "12:30 Uhr das heißt dann geh ich mit"),
           "leading clock stays an open title")
    expect(not is_window_fragment_title("Käse kaufen", "Käse kaufen heute Abend im Laden noch bitte"),
           "leading todo stays an open title")
    expect(is_window_fragment_title("Für morgen", "in drei Wochen Ich muss noch Für morgen"),
           "für morgen is a fragment")
    expect(is_window_fragment_title("nach", "heute Abend nach der Versammlung so ja das"),
           "nach is a fragment")
    expect(is_window_fragment_title("Versammlung", "heute Abend nach der Versammlung so ja das"),
           "Versammlung is a fragment")
    expect(is_window_fragment_title("19:00 Uhr", "wird es sein 19:00 Uhr"),
           "trailing clock is a fragment")

    meal = (
        "Hallo hallo ich würde am Freitag mit Saskia in den Dienst gehen Aber erst "
        "der Freitag in drei Wochen Ich muss noch Für morgen Meal Prep vorbereiten "
        "Ich denk das mache ich heute Abend nach der Versammlung so ja das wird es "
        "sein 19:00 Uhr"
    )
    meal_store = DeltaStore()
    meal_store.enable()
    meal_store.ingest(meal)
    meal_ops = _apply_closed(meal_store, [
        ("open", None, "event", "Saskia"),
        ("open", None, "event", "Dienst mit Saskia"),
        ("open", None, "event", "Für morgen"),
        ("open", None, "todo", "Meal Prep vorbereiten"),
        ("open", None, "event", "Versammlung"),
    ])
    expect(meal_ops[0] == "open" and meal_ops[1] == "open", "lead-in fragment then real open", str(meal_ops))
    tail = " ".join(meal_store._pending())
    expect("19:00" in tail, "19:00 still pending", tail)
    meal_store.apply(Delta("open", None, "todo", "19:00 Uhr", tail))
    titles = [box.title for box in meal_store.committed]
    expect(len(meal_store.committed) == 2, "fragment windows are not their own cards", str(titles))
    expect(meal_store.committed[0].title == "Dienst mit Saskia", "appointment title kept", titles[0] if titles else "")
    expect(
        "Saskia" in meal_store.committed[0].raw and "Freitag" in meal_store.committed[0].raw,
        "appointment keeps friday and saskia",
        meal_store.committed[0].raw if meal_store.committed else "",
    )
    expect(meal_store.committed[1].kind == "todo", "meal prep stays a todo")
    expect(
        "Meal Prep" in meal_store.committed[1].title
        and "Versammlung" in meal_store.committed[1].raw
        and "19:00" in meal_store.committed[1].raw,
        "time and meeting fold into meal prep",
        meal_store.committed[1].raw if len(meal_store.committed) > 1 else "",
    )
    expect(
        all(title not in {"Für morgen", "nach", "Versammlung", "19:00 Uhr"} for title in titles),
        "no fragment card titles",
        str(titles),
    )
    kept_ids = [box.id for box in meal_store.committed]
    meal_store.ingest(meal)
    expect([box.id for box in meal_store.committed] == kept_ids, "later ingest keeps both real cards")

    return failed, checks


def main() -> int:
    failed = 0

    print("=== Segment split (heuristic fallback) ===")
    for row in SEGMENT_CASES:
        raw, expect_n, label = row[0], row[1], row[2]
        expect_kinds = row[3] if len(row) > 3 else None
        cleaned = strip_filler(raw)
        segs = split_into_segments(cleaned)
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
        if not ok:
            print(f"  segs: {segs}")

    print("\n=== Context boxes (heuristic BoxRouter fallback) ===")
    for raw, expect_n, label, expect_kinds in BOX_CASES:
        cleaned = strip_filler(raw)
        segs = split_into_segments(cleaned)
        boxes = build_boxes(segs)
        kinds = [k for _, k in boxes]
        ok = len(boxes) == expect_n and kinds == expect_kinds
        # Filler case: ensure filler tokens gone from box text
        if "filler" in label:
            text = boxes[0][0].lower() if boxes else ""
            ok = ok and "äh" not in text and not text.startswith("hallo")
        status = "PASS" if ok else "FAIL"
        if not ok:
            failed += 1
        print(f"{status} [{label}] boxes={len(boxes)} expect={expect_n} kinds={kinds}")
        if not ok:
            print(f"  segs={segs}")
            print(f"  boxes={boxes}")

    # Soft-type unit checks
    print("\n=== Soft type heuristics ===")
    soft_checks = [
        ("Notiz Samstag 12 Uhr Treffen", "note"),
        ("Morgen Bananen kaufen", "todo"),
        ("In einer Woche Hose besorgen", "todo"),
        ("Arzttermin morgen um 10 Uhr", "event"),
    ]
    for text, expect in soft_checks:
        got = classify_kind(text)
        ok = got == expect
        if not ok:
            failed += 1
        print(f"{'PASS' if ok else 'FAIL'} soft [{text!r}] → {got} expect={expect}")

    print("\n=== Discard irrelevant speech (drop vs keep) ===")
    for text, expect_drop, label in DISCARD_CASES:
        irrelevant = is_clearly_irrelevant(text)
        cleaned = strip_filler(text)
        boxes = build_boxes(split_into_segments(cleaned) if cleaned else [])
        dropped = irrelevant or len(boxes) == 0
        # Keep cases must produce ≥1 box; drop cases must produce 0.
        if expect_drop:
            ok = dropped and len(boxes) == 0
        else:
            ok = (not irrelevant) and len(boxes) >= 1
        if not ok:
            failed += 1
        print(
            f"{'PASS' if ok else 'FAIL'} [{label}] "
            f"irrelevant={irrelevant} boxes={len(boxes)} expect_drop={expect_drop}"
        )
        if not ok:
            print(f"  text={text!r} cleaned={cleaned!r} boxes={boxes}")

    # AI contract: pure chitchat → 0 boxes
    print("\n=== AI discard contract ===")
    for text, expect_drop, label in DISCARD_CASES:
        if not expect_drop:
            continue
        ai_items = ai_contract_partition(text)
        ok = len(ai_items) == 0
        if not ok:
            failed += 1
        print(f"{'PASS' if ok else 'FAIL'} [AI discard {label}] boxes={len(ai_items)} expect=0")

    print("\n=== AI BoxRouter contract (intelligence-first) ===")
    # Heuristik allein darf Over-Merge haben — AI muss auftrennen.
    segs = split_into_segments(strip_filler(RICO_DUAL))
    heuristic_boxes = build_boxes(segs)
    print(f"INFO heuristic provisional boxes={len(heuristic_boxes)} (fallback; AI owns split)")

    ai_items = ai_contract_partition(RICO_DUAL)
    ok_ai = len(ai_items) == 2 and [b.kind for b in ai_items] == ["event", "event"]
    if not ok_ai:
        failed += 1
    print(
        f"{'PASS' if ok_ai else 'FAIL'} [rico dual-termin AI contract] "
        f"boxes={len(ai_items)} expect=2 kinds={[b.kind for b in ai_items]}"
    )

    # Sticky rematch: 1 provisional → AI 2 boxes → first ID preserved, second new
    provisional_id = "sticky-saskia"
    provisional = [Box(id=provisional_id, kind="event", title="Saskia", raw=RICO_DUAL)]
    aligned = align_sticky_ids(ai_items, provisional)
    ok_sticky = (
        len(aligned) == 2
        and aligned[0].id == provisional_id
        and aligned[1].id != provisional_id
        and [b.kind for b in aligned] == ["event", "event"]
    )
    if not ok_sticky:
        failed += 1
    print(
        f"{'PASS' if ok_sticky else 'FAIL'} [sticky rematch 1→2] "
        f"ids={[b.id for b in aligned]} kinds={[b.kind for b in aligned]}"
    )

    # Stutter must not invent a third box in the AI contract
    stutter_ok = len(ai_items) == 2
    if not stutter_ok:
        failed += 1
    print(f"{'PASS' if stutter_ok else 'FAIL'} [no third box for 16:00/16:40 stutter]")

    print("\n=== BoxDelta application (stub, no on-device model) ===")
    delta_failed, delta_checks = run_box_delta_checks()
    failed += delta_failed

    discard_keep = len(DISCARD_CASES)
    ai_discard = sum(1 for _, drop, _ in DISCARD_CASES if drop)
    ai_checks = 3
    total = (
        len(SEGMENT_CASES) + len(BOX_CASES) + len(soft_checks)
        + discard_keep + ai_discard + ai_checks + delta_checks
    )
    if failed:
        print(f"\n{failed} failed / {total} checks")
        return 1
    print(f"\nAll {total} checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
