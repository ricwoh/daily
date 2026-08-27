import Foundation

// MARK: - Automatische Einordnung der Schnellerfassung
//
// Entscheidet aus dem gesprochenen oder getippten Text, ob daraus ein Termin,
// eine Aufgabe oder eine Notiz werden soll — und liest bei Terminen gleich
// Tag und Uhrzeit mit heraus.
//
//   "Morgen um 10 Uhr Arzt"      → Termin, morgen 10:00
//   "Kauf Milch"                 → Aufgabe
//   "Interessante Idee: ..."     → Notiz
//
// Bewusst ohne KI: feste Regeln, laufen sofort und ohne Internet. Falls das
// später ein Sprachmodell übernehmen soll, ist classify() die einzige Stelle,
// die getauscht werden muss.

struct CaptureSuggestion {
    var type: CaptureType
    /// Nur bei .event gesetzt.
    var date: Date?
    var durationHours: Int
    /// Passt zu den Auswahlmöglichkeiten in der Aufgaben-Ansicht.
    var whenLabel: String
}

enum CaptureClassifier {

    // MARK: Wortlisten

    /// Befehlsformen am Satzanfang: "Kauf Milch", "Ruf Mama an".
    private static let todoImperatives: Set<String> = [
        "kauf", "kaufe", "hol", "hole", "bring", "bringe", "ruf", "rufe",
        "schreib", "schreibe", "besorg", "besorge", "erledige", "bezahl",
        "bezahle", "buch", "buche", "frag", "frage", "denk", "denke",
        "räum", "räume", "putz", "putze", "wasch", "wasche", "gieß", "gieße",
        "meld", "melde", "schick", "schicke", "send", "sende", "druck",
        "drucke", "bestell", "bestelle", "storniere", "kündige", "prüf",
        "prüfe", "check", "checke", "mach", "mache", "leer", "leere",
    ]

    /// Grundformen, meist am Satzende: "Milch kaufen", "Mutter anrufen".
    private static let todoInfinitives: Set<String> = [
        "kaufen", "holen", "bringen", "anrufen", "schreiben", "besorgen",
        "erledigen", "bezahlen", "buchen", "fragen", "aufräumen", "putzen",
        "waschen", "gießen", "melden", "schicken", "senden", "drucken",
        "bestellen", "stornieren", "kündigen", "prüfen", "abholen",
        "absagen", "zurückrufen", "aufschreiben", "mitnehmen", "einpacken",
    ]

    /// Ganze Wendungen, die eine Aufgabe ankündigen.
    private static let todoPhrases = [
        "nicht vergessen", "ich muss", "muss ich", "ich sollte", "sollte ich",
        "denk dran", "denke daran", "erinnere mich", "to-do", "todo",
        "auf die liste", "steht noch aus",
    ]

    /// Wendungen, die ausdrücklich eine Notiz ankündigen.
    private static let notePhrases = [
        "notiz", "idee", "gedanke", "merken", "gemerkt", "eingefallen",
        "aufschreiben für später", "zum nachlesen",
    ]

    /// Wochentag → Wert, wie Calendar ihn zählt (Sonntag = 1).
    private static let weekdays: [String: Int] = [
        "sonntag": 1, "montag": 2, "dienstag": 3, "mittwoch": 4,
        "donnerstag": 5, "freitag": 6, "samstag": 7, "sonnabend": 7,
    ]

    /// Ungefähre Tageszeiten. Entscheiden nie über den Typ, liefern aber die
    /// Uhrzeit, wenn ohnehin ein Termin daraus wird.
    private static let dayParts: [String: Int] = [
        "früh": 8, "morgens": 8, "vormittag": 10, "vormittags": 10,
        "mittag": 12, "mittags": 12, "nachmittag": 15, "nachmittags": 15,
        "abend": 19, "abends": 19, "nacht": 21, "nachts": 21,
    ]

    /// "morgens um 8" bleibt 8 Uhr.
    private static let morningWords: Set<String> = [
        "früh", "morgens", "vormittag", "vormittags",
    ]
    /// "um 3 nachts" bleibt 3 Uhr.
    private static let nightWords: Set<String> = ["nacht", "nachts"]
    /// "um 8 abends" meint 20 Uhr.
    private static let afternoonWords: Set<String> = [
        "mittag", "mittags", "nachmittag", "nachmittags", "abend", "abends",
    ]

    // MARK: Einstieg

    static func classify(_ raw: String,
                         now: Date = Date(),
                         calendar: Calendar = .current) -> CaptureSuggestion {

        let text = raw.lowercased()
        let words = tokenize(text)

        guard !words.isEmpty else {
            return CaptureSuggestion(type: .note, date: nil, durationHours: 1, whenLabel: "flexibel")
        }

        let day = dayOffset(words: words, now: now, calendar: calendar)
        let duration = durationHours(words: words)

        // Eine ausdrückliche Notiz-Ankündigung schlägt alles andere — auch eine
        // Uhrzeit, denn "Notiz: Zug fährt um 10" ist keine Verabredung.
        if let noteHit = firstIndexOfPhrase(notePhrases, in: text, words: words), noteHit <= 2 {
            return CaptureSuggestion(type: .note, date: nil, durationHours: duration,
                                     whenLabel: whenLabel(for: day))
        }

        // Eine echte Uhrzeit ist das stärkste Zeichen für einen Termin.
        if let time = timeOfDay(words: words) {
            let date = buildDate(dayOffset: day, hour: time.hour, minute: time.minute,
                                 now: now, calendar: calendar)
            return CaptureSuggestion(type: .event, date: date, durationHours: duration,
                                     whenLabel: whenLabel(for: day ?? 0))
        }

        // Ohne Uhrzeit gewinnt die Aufgabe: "Morgen früh Milch kaufen" ist
        // eine Aufgabe für morgen, keine Verabredung.
        if looksLikeTodo(text: text, words: words) {
            return CaptureSuggestion(type: .todo, date: nil, durationHours: duration,
                                     whenLabel: whenLabel(for: day))
        }

        // Nur ein Tag genannt, kein Verb: "Montag Zahnarzt" → Termin.
        if let day {
            let hour = dayPartHour(words: words) ?? 9
            let date = buildDate(dayOffset: day, hour: hour, minute: 0,
                                 now: now, calendar: calendar)
            return CaptureSuggestion(type: .event, date: date, durationHours: duration,
                                     whenLabel: whenLabel(for: day))
        }

        return CaptureSuggestion(type: .note, date: nil, durationHours: duration,
                                 whenLabel: "flexibel")
    }

    // MARK: Bausteine

    /// Zerlegt in Wörter. Ziffern und Doppelpunkt bleiben zusammen, damit
    /// "14:30" ein Wort bleibt.
    private static func tokenize(_ text: String) -> [String] {
        text.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == ":") })
            .map(String.init)
    }

    private static func looksLikeTodo(text: String, words: [String]) -> Bool {
        if todoPhrases.contains(where: { text.contains($0) }) { return true }
        if let first = words.first, todoImperatives.contains(first) { return true }
        if words.contains(where: { todoInfinitives.contains($0) }) { return true }
        return false
    }

    /// Position der ersten passenden Wendung, gezählt in Wörtern.
    private static func firstIndexOfPhrase(_ phrases: [String],
                                           in text: String,
                                           words: [String]) -> Int? {
        for (idx, word) in words.enumerated() where phrases.contains(where: { word.hasPrefix($0) }) {
            return idx
        }
        // Mehrwortige Wendungen
        for phrase in phrases where phrase.contains(" ") && text.contains(phrase) {
            return 0
        }
        return nil
    }

    /// Sucht eine ausdrückliche Uhrzeit: "14:30", "10 uhr", "um 8", "halb 3".
    private static func timeOfDay(words: [String]) -> (hour: Int, minute: Int)? {
        // "um 8 abends" meint 20 Uhr. Ohne jeden Hinweis meint eine sehr
        // kleine Zahl den Nachmittag — "halb 3 Training" ist 14:30, nicht 2:30.
        let saysMorning = words.contains(where: morningWords.contains)
        let saysNight   = words.contains(where: nightWords.contains)
        let saysPM      = words.contains(where: afternoonWords.contains)

        func adjust(_ hour: Int) -> Int {
            if saysMorning || saysNight { return hour }
            if saysPM  { return hour <= 11 ? hour + 12 : hour }
            return (1...6).contains(hour) ? hour + 12 : hour
        }

        // "14:30"
        for word in words where word.contains(":") {
            let parts = word.split(separator: ":")
            if parts.count == 2,
               let h = Int(parts[0]), let m = Int(parts[1]),
               (0...23).contains(h), (0...59).contains(m) {
                return (h, m)
            }
        }

        for (idx, word) in words.enumerated() {
            // "halb 3" = 2:30
            if word == "halb", idx + 1 < words.count, let h = Int(words[idx + 1]), (1...23).contains(h) {
                return (adjust(h == 0 ? 23 : h - 1), 30)
            }
            // "10 uhr", "10 uhr 30"
            if word == "uhr" {
                if idx > 0, let h = Int(words[idx - 1]), (0...23).contains(h) {
                    var minute = 0
                    if idx + 1 < words.count, let m = Int(words[idx + 1]), (0...59).contains(m) {
                        minute = m
                    }
                    return (adjust(h), minute)
                }
            }
            // "um 8"
            if word == "um", idx + 1 < words.count, let h = Int(words[idx + 1]), (0...23).contains(h) {
                return (adjust(h), 0)
            }
        }
        return nil
    }

    private static func dayPartHour(words: [String]) -> Int? {
        for word in words { if let h = dayParts[word] { return h } }
        return nil
    }

    /// Wie viele Tage ab heute. `nil` heißt: kein Tag genannt.
    private static func dayOffset(words: [String], now: Date, calendar: Calendar) -> Int? {
        if words.contains("übermorgen") { return 2 }
        if words.contains("morgen") { return 1 }
        if words.contains("heute") { return 0 }

        let nextWeek = words.contains("nächste") || words.contains("nächster") || words.contains("kommende")

        for word in words {
            if let target = weekdays[word] {
                let today = calendar.component(.weekday, from: now)

                if nextWeek {
                    // "nächste Woche Dienstag" = der Dienstag der kommenden
                    // Woche, gezählt ab deren Montag — nicht einfach sieben
                    // Tage auf den nächsten Dienstag draufgeschlagen.
                    var toMonday = (2 - today + 7) % 7
                    if toMonday == 0 { toMonday = 7 }
                    return toMonday + (target - 2 + 7) % 7
                }

                var diff = (target - today + 7) % 7
                if diff == 0 { diff = 7 }          // "Montag" an einem Montag meint nächsten Montag
                return diff
            }
        }

        if nextWeek { return 7 }
        return nil
    }

    private static func durationHours(words: [String]) -> Int {
        for (idx, word) in words.enumerated()
        where word.hasPrefix("stunde") || word == "h" {
            if idx > 0, let n = Int(words[idx - 1]) { return min(4, max(1, n)) }
        }
        return 1
    }

    private static func buildDate(dayOffset: Int?, hour: Int, minute: Int,
                                  now: Date, calendar: Calendar) -> Date {
        let base = calendar.date(byAdding: .day, value: dayOffset ?? 0, to: now) ?? now
        var parts = calendar.dateComponents([.year, .month, .day], from: base)
        parts.hour = hour
        parts.minute = minute
        let built = calendar.date(from: parts) ?? now

        // Nur eine Uhrzeit genannt, die heute schon vorbei ist → morgen meinen.
        if dayOffset == nil && built < now {
            return calendar.date(byAdding: .day, value: 1, to: built) ?? built
        }
        return built
    }

    private static func whenLabel(for dayOffset: Int?) -> String {
        guard let dayOffset else { return "flexibel" }
        switch dayOffset {
        case 0:      return "heute"
        case 1...6:  return "diese-woche"
        default:     return "nächste-woche"
        }
    }
}
