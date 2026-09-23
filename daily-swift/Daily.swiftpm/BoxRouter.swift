import Foundation

// MARK: - Context Boxes — schwacher Hot-Path-Fallback
//
// Primärer Box-Router ist **BoxDelta** (`SmartCapture.proposeBoxDelta`):
// eine Op pro Wortfenster, async. Dieser Heuristik-Router
// läuft nur sofort im Hot-Path und als Last Resort wenn AI fehlt.
// Keine wachsenden Keyword-Kataloge (Person+Tag) — Bias bei Unsicherheit:
// lieber neue Box / unsureOpenNew, AI reassigned sticky ohne Wipe.

enum BoxRouteDecision: Equatable {
    case openNew
    /// Bestehende Box erweitern (auch eine frühere, nicht nur die letzte).
    case extend(boxID: UUID)
    /// Hot-Path öffnet trotzdem neu; AI darf später vorsichtig mergen.
    case unsureOpenNew
}

enum BoxRouter {

    /// Fortsetzung / Rückkehr zu früherem Thema — nicht immer „neueste Box“.
    private static let continuationPhrases: [String] = [
        "noch was zum", "noch was zur", "noch was zu",
        "dazu noch", "dazu:", "und zwar", "nämlich",
        "zum termin", "zur erinnerung", "wegen dem", "wegen der",
        "zurück zum", "noch zum", "noch zur",
        "wie gesagt", "wie besprochen",
    ]

    /// Nur Füllsel / Begrüßungs-Spam — keine narrativen Notiz-Inhalte.
    private static let fillerTokens: Set<String> = [
        "äh", "ähm", "ähh", "ähmh", "hm", "hmm", "mhm", "ähhm",
        "öh", "öhm", "eh", "ehm",
    ]
    private static let greetingSpam: Set<String> = [
        "hallo", "hey", "hi", "servus", "moin", "hallöchen",
    ]
    /// Schwacher Fallback: reine Höflichkeit/Smalltalk ohne Substanz.
    /// Kein wachsender Keyword-Katalog — AI entscheidet den Rest.
    private static let politenessNoise: Set<String> = [
        "hallo", "hey", "hi", "servus", "moin", "hallöchen",
        "tschüss", "tschüs", "tschuss", "ciao", "bye",
        "danke", "dankeschön", "dankeschoen", "bitte",
        "grüße", "grüsse", "gruß", "gruss", "liebe", "lieben", "viele",
        "geht", "gehts", "dir", "euch", "ihnen", "euch",
        "bis", "bald", "dann", "später", "spaeter", "wieder",
        "wie", "naja", "also", "okay", "ok", "jo", "na", "nee",
        "schön", "schoen", "schönen", "schoenen", "tag", "noch",
        "alles", "klar", "gut", "super", "cool",
    ]
    /// Ganze Äußerung = klarer Smalltalk (nur wenn sonst nichts Substanz).
    private static let pureChitchatPhrases: [String] = [
        "wie geht", "wie gehts", "wie geht's", "wie geht es",
        "liebe grüße", "liebe grüsse", "viele grüße", "viele grüsse",
        "schönen tag", "schoenen tag", "schönen tag noch", "schoenen tag noch",
        "bis bald", "bis dann", "bis später", "bis spaeter",
        "alles klar", "na dann", "okay dann",
    ]

    // MARK: Filler

    /// Streicht Fülllaute und wiederholte Begrüßungen am Anfang.
    /// Lässt Notiz-Erzählungen unangetastet.
    /// Nur Grüße/Füllsel → leerer String (kein Box-Draft).
    static func stripFiller(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }

        var words = trimmed.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return trimmed }

        // Führende Begrüßungs-Wiederholungen: „Hallo hallo hallo …“ → weg.
        while let first = words.first {
            let lower = first.lowercased()
                .trimmingCharacters(in: .punctuationCharacters)
            if greetingSpam.contains(lower) || fillerTokens.contains(lower) {
                words.removeFirst()
                continue
            }
            break
        }
        // Mitten im Satz nur reine Fülllaute streichen (nicht „Idee“, nicht Story).
        words = words.filter { word in
            let lower = word.lowercased()
                .trimmingCharacters(in: .punctuationCharacters)
            return !fillerTokens.contains(lower)
        }
        let joined = words.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Leer = irrelevant (nicht Original zurückgeben — sonst „Hallo hallo“ → Notiz-Box).
        guard !joined.isEmpty else { return "" }
        return capitalizeFirst(joined)
    }

    /// Schwacher Last-Resort: klarer Smalltalk / Grüße / Füllgerede ohne
    /// Notiz, To-Do oder Erinnerung/Termin. AI entscheidet den Rest async.
    static func isClearlyIrrelevant(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        let stripped = stripFiller(trimmed)
        if stripped.isEmpty { return true }

        let substance = substanceTokens(stripped)
        if substance.isEmpty { return true }

        let lower = stripped.lowercased()
        // „Liebe Grüße Rico“, „Wie geht's dir“ — Phrase + höchstens ein Namens-Rest.
        if pureChitchatPhrases.contains(where: { lower == $0 || lower.hasPrefix($0 + " ")
                                                 || lower.hasPrefix($0) }) {
            return substance.count <= 1
        }
        return false
    }

    private static func substanceTokens(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { token in
                token.count >= 2
                    && !fillerTokens.contains(token)
                    && !greetingSpam.contains(token)
                    && !politenessNoise.contains(token)
                    && !stopwords.contains(token)
            }
    }

    // MARK: Routing

    /// Entscheidet open / extend / unsure für einen neuen Chunk gegen offene Boxes.
    static func route(chunk: String, boxes: [CaptureSuggestion]) -> BoxRouteDecision {
        let cleaned = stripFiller(chunk)
        guard !cleaned.isEmpty else { return .openNew }
        guard !boxes.isEmpty else { return .openNew }

        let continuation = hasContinuationCue(cleaned)
        var bestID: UUID?
        var bestScore: Double = 0

        for box in boxes {
            let score = relatedness(chunk: cleaned, box: box)
            if score > bestScore {
                bestScore = score
                bestID = box.id
            }
        }

        // Rückkehr zum früheren Thema: Fortsetzungs-Cue + erkennbare Nähe.
        if continuation, let bestID, bestScore >= 0.22 {
            return .extend(boxID: bestID)
        }
        // Fortsetzung ohne starke Token-Nähe: einzige passende Typ-Box retargeten.
        if continuation, let target = preferredContinuationTarget(chunk: cleaned, boxes: boxes) {
            return .extend(boxID: target)
        }
        // Klare semantische Nähe ohne Cue → erweitern (auch frühere Box).
        if let bestID, bestScore >= 0.55 {
            return .extend(boxID: bestID)
        }
        // Schwache Nähe → eher neue Box (Anti-Over-Merge).
        if bestScore >= 0.38, let bestID, continuation {
            return .extend(boxID: bestID)
        }
        if bestScore >= 0.38, bestScore < 0.55 {
            return .unsureOpenNew
        }
        return .openNew
    }

    /// Schwache semantische Nähe (Token-Overlap + Personen/Themen-Wörter).
    /// Kein Embedding — Hot-Path, deterministisch.
    static func relatedness(chunk: String, box: CaptureSuggestion) -> Double {
        let a = significantTokens(chunk)
        let b = significantTokens(box.rawSpoken + " " + box.title)
        guard !a.isEmpty, !b.isEmpty else { return 0 }

        let shared = a.intersection(b)
        let jaccard = Double(shared.count) / Double(a.union(b).count)

        // Person nach „mit“ / Eigennamen-Hinweis: starkes Retarget-Signal.
        let chunkPeople = peopleHints(in: chunk)
        let boxPeople = peopleHints(in: box.rawSpoken + " " + box.title)
        let peopleHit = !chunkPeople.isEmpty && !chunkPeople.isDisjoint(with: boxPeople)

        var score = jaccard
        if peopleHit { score += 0.35 }

        // Gleiches Lexem aus Termin/Thema („termin“, „arzt“, „park“…).
        let topicBoost = shared.filter { topicLexemes.contains($0) }.count
            + topicSubstringHits(a, in: b)
        if topicBoost > 0 { score += 0.12 * Double(min(topicBoost, 3)) }

        // Typ-Divergenz dämpft Merge (Termin-Chunk vs. To-Do-Box).
        let provisional = CaptureClassifier.provisionalType(for: chunk)
        if provisional != box.type, jaccard < 0.45 {
            score *= 0.55
        }

        return min(1.0, score)
    }

    /// Bei Fortsetzungs-Cue die beste frühere Box gleichen/kompatiblen Typs.
    private static func preferredContinuationTarget(chunk: String,
                                                    boxes: [CaptureSuggestion]) -> UUID? {
        let provisional = CaptureClassifier.provisionalType(for: chunk)
        let lower = chunk.lowercased()
        // „… zum Termin“ → bevorzugt Event-Box.
        if lower.contains("termin") || lower.contains("erinnerung") {
            if let event = boxes.last(where: { $0.type == .event }) {
                return event.id
            }
        }
        if let match = boxes.last(where: { $0.type == provisional }) {
            return match.id
        }
        // Nur eine Box offen → daran anhängen.
        if boxes.count == 1 { return boxes[0].id }
        return boxes.last?.id
    }

    private static func topicSubstringHits(_ chunkTokens: Set<String>,
                                           in boxTokens: Set<String>) -> Int {
        var hits = 0
        for topic in topicLexemes {
            let inChunk = chunkTokens.contains(topic)
                || chunkTokens.contains(where: { $0.contains(topic) })
            let inBox = boxTokens.contains(topic)
                || boxTokens.contains(where: { $0.contains(topic) })
            if inChunk && inBox { hits += 1 }
        }
        return hits
    }

    static func hasContinuationCue(_ text: String) -> Bool {
        let lower = text.lowercased()
        return continuationPhrases.contains { lower.contains($0) }
    }

    // MARK: Box-Liste aus Segmenten

    /// Segmente → Boxes: open/extend/retarget. IDs aus `existing` wiederverwenden.
    static func buildBoxes(from segments: [String],
                           existing: [CaptureSuggestion] = [],
                           now: Date = Date(),
                           calendar: Calendar = .current) -> [CaptureSuggestion] {
        var boxes: [CaptureSuggestion] = []
        var unusedExisting = existing

        for rawSegment in segments {
            let segment = stripFiller(rawSegment)
            guard !segment.isEmpty else { continue }
            // Klarer Smalltalk → keine Box (AI darf später noch verfeinern).
            guard !isClearlyIrrelevant(segment) else { continue }

            let decision = route(chunk: segment, boxes: boxes)
            switch decision {
            case .extend(let id):
                if let idx = boxes.firstIndex(where: { $0.id == id }) {
                    boxes[idx] = append(segment, to: boxes[idx], now: now, calendar: calendar)
                } else {
                    boxes.append(openBox(segment, reusing: &unusedExisting, now: now, calendar: calendar))
                }
            case .openNew, .unsureOpenNew:
                boxes.append(openBox(segment, reusing: &unusedExisting, now: now, calendar: calendar))
            }
        }
        return boxes
    }

    // MARK: Private

    private static let stopwords: Set<String> = [
        "ich", "du", "er", "sie", "es", "wir", "ihr", "und", "oder", "aber",
        "dann", "noch", "auch", "der", "die", "das", "dem", "den", "des",
        "ein", "eine", "einer", "einem", "einen", "im", "in", "am", "an",
        "auf", "zu", "zum", "zur", "mit", "von", "für", "so", "mal", "ja",
        "nein", "ist", "bin", "war", "habe", "hat", "wird", "werden",
        "um", "uhr", "heute", "morgen", "übermorgen", "uebermorgen",
    ]

    /// Funktionswort aus der bestehenden Stopwortmenge. Keine neue Liste.
    static func isFunctionWord(_ word: String) -> Bool {
        stopwords.contains(word.lowercased())
    }

    private static let topicLexemes: Set<String> = [
        "termin", "arzt", "ärztin", "zahnarzt", "treffen", "meeting",
        "park", "dienst", "schule", "training", "erinnerung", "notiz",
        "aufgabe", "zimmer", "rosen", "saskia", "aufstehen",
    ]

    private static func significantTokens(_ text: String) -> Set<String> {
        let tokens = text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count >= 3 && !stopwords.contains($0) && !fillerTokens.contains($0) }
        return Set(tokens)
    }

    private static func peopleHints(in text: String) -> Set<String> {
        let words = text.split(separator: " ").map(String.init)
        var people: Set<String> = []
        for (i, word) in words.enumerated() {
            let lower = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if lower == "mit", i + 1 < words.count {
                let next = words[i + 1].lowercased()
                    .trimmingCharacters(in: .punctuationCharacters)
                if next.count >= 3, !stopwords.contains(next) {
                    people.insert(next)
                }
            }
            // Grobe Eigenname-Heuristik: Großbuchstabe mitten im Satz.
            if i > 0, let first = word.first, first.isUppercase, word.count >= 3 {
                people.insert(lower)
            }
        }
        return people
    }

    private static func openBox(_ segment: String,
                                reusing existing: inout [CaptureSuggestion],
                                now: Date,
                                calendar: Calendar) -> CaptureSuggestion {
        let draft = CaptureClassifier.classifySegment(segment, now: now, calendar: calendar)
            ?? CaptureSuggestion(type: .note, title: segment, rawSpoken: segment)

        // Sticky ID: vorhandene Box mit gleichem/wachsendem Rohtext wiederverwenden.
        if let idx = existing.firstIndex(where: {
            sameGrowing($0.rawSpoken, segment) || relatedness(chunk: segment, box: $0) >= 0.7
        }) {
            let old = existing.remove(at: idx)
            return CaptureSuggestion(id: old.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: segment)
        }
        return draft
    }

    private static func append(_ segment: String,
                               to box: CaptureSuggestion,
                               now: Date,
                               calendar: Calendar) -> CaptureSuggestion {
        let combined = (box.rawSpoken + " " + segment)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = CaptureClassifier.classifySegment(combined, now: now, calendar: calendar)
            ?? box
        // Typ nur wechseln, wenn neuer Chunk klarer ist — Flicker vermeiden.
        let type = mergeType(existing: box.type, incoming: draft.type, chunk: segment)
        return CaptureSuggestion(id: box.id,
                                 type: type,
                                 title: draft.title,
                                 date: draft.date ?? box.date,
                                 durationHours: draft.durationHours,
                                 whenLabel: draft.whenLabel,
                                 rawSpoken: combined)
    }

    private static func mergeType(existing: CaptureType,
                                  incoming: CaptureType,
                                  chunk: String) -> CaptureType {
        if existing == incoming { return existing }
        // Explizite Notiz-Ankündigung im Chunk hält Notiz.
        let lower = chunk.lowercased()
        if lower.contains("notiz") || lower.hasPrefix("idee") || lower.contains("gedanke") {
            return .note
        }
        // Fortsetzung erbt den Box-Typ (Termin bleibt Termin).
        if hasContinuationCue(chunk) { return existing }
        return incoming
    }

    private static func sameGrowing(_ previous: String, _ next: String) -> Bool {
        let a = normalize(previous)
        let b = normalize(next)
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        return b.hasPrefix(a) || a.hasPrefix(b)
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    private static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }
}
