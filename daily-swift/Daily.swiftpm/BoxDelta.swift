import Foundation

// MARK: - BoxDelta
//
// Vertrag fürs On-Device-Modell: offene Boxen (stabile id, Typ, Kurztitel)
// plus nur das neueste Wortfenster. Genau eine Operation. Nie den Monolog
// umschreiben.
//
// Fenster: 8 Wörter (innerhalb des Budgets 8–12). Eine Operation kann zwei
// Absichten nicht ausdrücken — 12 Wörter würden im Goldsatz „Saskia … Tobi“
// die zweite Person schon ins erste Fenster ziehen.

enum BoxDeltaOp: String, Equatable {
    case open
    case extend
    case retarget
    case discard

    static func parse(_ raw: String) -> BoxDeltaOp? {
        let k = normalized(raw)
        switch k {
        case "open", "neu", "neue", "split":
            return .open
        case "extend", "erweitern", "erweitere":
            return .extend
        case "retarget":
            return .retarget
        case "discard", "verwerfen", "ignore", "ignorieren":
            return .discard
        default:
            if k.hasPrefix("open") || k.hasPrefix("neu") { return .open }
            if k.hasPrefix("extend") || k.hasPrefix("erweit") { return .extend }
            if k.hasPrefix("retarget") { return .retarget }
            if k.hasPrefix("discard") || k.hasPrefix("verwerf") || k.hasPrefix("ignor") {
                return .discard
            }
            return nil
        }
    }

    private static func normalized(_ raw: String) -> String {
        raw.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
    }
}

enum BoxDeltaKind: String, Equatable {
    case todo
    case event
    case note
    case none

    var captureType: CaptureType? {
        switch self {
        case .todo: return .todo
        case .event: return .event
        case .note: return .note
        case .none: return nil
        }
    }

    static func parse(_ raw: String) -> BoxDeltaKind? {
        let k = raw.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
        if k.isEmpty || k == "none" { return BoxDeltaKind.none }
        if k.hasPrefix("todo") || k.hasPrefix("aufgabe") || k.hasPrefix("task") { return .todo }
        if k.hasPrefix("event") || k.hasPrefix("termin") { return .event }
        if k.hasPrefix("note") || k.hasPrefix("notiz") { return .note }
        if k.hasPrefix("none") || k.hasPrefix("verwerf") || k.hasPrefix("discard") { return BoxDeltaKind.none }
        return nil
    }
}

struct BoxDelta: Equatable {
    var op: BoxDeltaOp
    /// Pflicht bei `extend` und `retarget`. Leer bei `open` und `discard`.
    var targetId: UUID?
    var kind: BoxDeltaKind
    /// Kurztitel nur für diese eine Box. Leer bei `discard`.
    var title: String
    /// Das Wortfenster, auf das sich die Operation bezieht. Nicht das Transkript.
    var window: String

    /// Modell-Felder → Delta. `nil`, wenn `op` keine der vier Operationen ist.
    static func fromModel(op: String,
                          targetId: String,
                          kind: String,
                          title: String,
                          window: String) -> BoxDelta? {
        guard let parsedOp = BoxDeltaOp.parse(op) else { return nil }
        let parsedKind = BoxDeltaKind.parse(kind) ?? BoxDeltaKind.none
        let trimmedID = targetId.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = UUID(uuidString: trimmedID)
        return BoxDelta(op: parsedOp,
                        targetId: id,
                        kind: parsedKind,
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        window: window)
    }

    /// Bloßes Kind-Wort. Kein Titel — sonst wird die Karte zu „Termin“ / „To-Do“ / „Notiz“.
    static func isBareKindTitle(_ raw: String) -> Bool {
        let k = raw.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
        switch k {
        case "termin", "termine", "to-do", "todo", "to do",
             "notiz", "notizen", "aufgabe", "aufgaben",
             "event", "note", "notes", "task", "none", "verwerfen":
            return true
        default:
            return false
        }
    }

    /// Modell-Titel, wenn er etwas anderes ist als das Kind-Label. Sonst nil.
    static func usableTitle(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBareKindTitle(trimmed) else { return nil }
        return trimmed
    }

    /// Ein 8-Wort-Fenster wird nicht zur eigenen Karte, nur weil der Titel
    /// ein Bruchstück daraus zitiert („für morgen“, „nach“, „Versammlung“,
    /// „19:00 Uhr“). Ein Titel, der das Fenster anführt oder eine Sache
    /// benennt („mit Tobi“, „Käse kaufen“, „12:30 Uhr“ am Anfang), bleibt.
    static func isWindowFragmentTitle(_ title: String, window: String) -> Bool {
        let titleWords = plainWords(title)
        let windowWords = plainWords(window)
        guard !titleWords.isEmpty, titleWords.count <= 2, windowWords.count > titleWords.count else {
            return false
        }
        guard containsContiguous(titleWords, in: windowWords) else { return false }
        if Array(windowWords.prefix(titleWords.count)) == titleWords { return false }
        if titleWords.count == 2, titleWords.contains(where: isContentToken) { return false }
        return true
    }

    private static func isContentToken(_ word: String) -> Bool {
        guard word.count >= 3, word.contains(where: { $0.isLetter }) else { return false }
        if word.contains(where: { $0.isNumber }) { return false }
        if BoxRouter.isFunctionWord(word) { return false }
        return true
    }

    private static func plainWords(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).compactMap { raw in
            var word = String(raw).lowercased()
            while let first = word.first, first.isPunctuation, first != ":" {
                word.removeFirst()
            }
            while let last = word.last, last.isPunctuation {
                word.removeLast()
            }
            return word.isEmpty ? nil : word
        }
    }

    private static func containsContiguous(_ needle: [String], in haystack: [String]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        let last = haystack.count - needle.count
        for index in 0...last {
            if Array(haystack[index..<(index + needle.count)]) == needle { return true }
        }
        return false
    }
}

enum BoxDeltaWindow {
    static let closedWordCount = 8
    static let maximumWords = 12

    static func words(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    /// Nächstes abgeschlossenes Fenster: genau 8 neue Wörter, nie mehr als 12.
    /// Weniger als 8 bleibt provisorisch (kein Silence-Commit).
    static func nextClosed(in text: String,
                           consumed: Int) -> (text: String, wordCount: Int, consumedAfter: Int)? {
        let all = words(in: text)
        let start = min(max(consumed, 0), all.count)
        let pending = all.count - start
        guard pending >= closedWordCount else { return nil }
        let take = min(closedWordCount, maximumWords)
        let slice = all[start..<(start + take)]
        return (slice.joined(separator: " "), take, start + take)
    }

    /// Rest unter 8 Wörtern. Kein Silence-Cut: der Hot-Path zeigt ihn sofort,
    /// ein async Delta darf ihn danach an eine bestehende Box hängen
    /// („bis 17:00“), sobald er nicht mehr wächst.
    static func pendingTail(in text: String,
                            consumed: Int) -> (text: String, wordCount: Int, consumedAfter: Int)? {
        let all = words(in: text)
        let start = min(max(consumed, 0), all.count)
        let pending = all.count - start
        guard pending > 0, pending < closedWordCount else { return nil }
        return (all[start...].joined(separator: " "), pending, all.count)
    }
}
