import Foundation

// MARK: - Automatische Einordnung der Schnellerfassung
//
// Liefert **provisorische** Typen für Context-Boxes (Hot-Path-Fallback).
// Primärer Router: Apple Intelligence (`SmartCapture.routeSession`) —
// open / extend / split. Regeln hier nur Last Resort wenn AI fehlt.
// Keine harten Gesetze wie „Uhrzeit ⇒ immer Termin“.
//
// Hot-Path ohne KI-Wartezeit. AI reassigned Boxes async (sticky, kein Wipe).

struct CaptureSuggestion: Identifiable {
    /// Stabil über Regel- und KI-Nachzug hinweg — Segmente nicht neu erzeugen.
    let id: UUID
    var type: CaptureType
    /// Der Text, der als Titel gespeichert wird — ohne Einleitung
    /// wie "Notiz an mich".
    var title: String
    /// Nur bei .event gesetzt.
    var date: Date?
    var durationHours: Int
    /// Passt zu den Auswahlmöglichkeiten in der Aufgaben-Ansicht.
    var whenLabel: String
    /// Roher Segment-Text (Spracherkennung), für async KI nur dieses Segment.
    var rawSpoken: String

    init(id: UUID = UUID(),
         type: CaptureType,
         title: String,
         date: Date? = nil,
         durationHours: Int = 1,
         whenLabel: String = "flexibel",
         rawSpoken: String = "") {
        self.id = id
        self.type = type
        self.title = title
        self.date = date
        self.durationHours = durationHours
        self.whenLabel = whenLabel
        self.rawSpoken = rawSpoken.isEmpty ? title : rawSpoken
    }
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
        "prüfe", "mach", "mache", "leer", "leere",
        // "check" allein ist zu mehrdeutig (engl. Verb, Bank, Slang) —
        // nur klare Checkbox-/Abhak-Formen zählen als Aufgabe.
        "abchecken", "abhaken", "abhak",
    ]

    /// Grundformen, meist am Satzende: "Milch kaufen", "Mutter anrufen".
    private static let todoInfinitives: Set<String> = [
        "kaufen", "holen", "bringen", "anrufen", "schreiben", "besorgen",
        "erledigen", "bezahlen", "buchen", "fragen", "aufräumen", "putzen",
        "waschen", "gießen", "melden", "schicken", "senden", "drucken",
        "bestellen", "stornieren", "kündigen", "prüfen", "abholen",
        "absagen", "zurückrufen", "aufschreiben", "mitnehmen", "einpacken",
        "abchecken", "abhaken",
    ]

    /// Ganze Wendungen, die eine Aufgabe ankündigen.
    private static let todoPhrases = [
        "nicht vergessen", "ich muss", "muss ich", "ich sollte", "sollte ich",
        "denk dran", "denke daran", "erinnere mich", "to-do", "todo",
        "auf die liste", "steht noch aus",
        "auf die checkliste", "als aufgabe", "als todo", "checkbox",
        "häkchen setzen",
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

    /// Soziale Hinweise: helfen gegen To-Do, wenn klar ein Treffen gemeint ist.
    /// Keine Default-Uhrzeit für „morgen“ hier — das bleibt dem bestehenden Tag-Pfad.
    private static let meetingCues: [String] = [
        "verabredet", "treffen", "treffe", "meeting", "besprechung",
    ]
    private static let placePrepositions: Set<String> = [
        "im", "in", "am", "beim", "bei", "aufs", "auf", "zum", "zur",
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
        let title = cleanedTitle(raw)
        let spoken = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !words.isEmpty else {
            return CaptureSuggestion(type: .note, title: raw, date: nil, durationHours: 1,
                                     whenLabel: "flexibel", rawSpoken: spoken)
        }

        let day = dayOffset(words: words, now: now, calendar: calendar)
        let duration = durationHours(words: words)
        let meeting = looksLikeMeeting(text: text, words: words)
        let appointment = looksLikeAppointment(words: words)

        let time = timeOfDay(words: words)
        let strongTodo = looksLikeStrongTodo(text: text, words: words)
        let todoish = looksLikeTodo(text: text, words: words, original: raw)
        let eventish = appointment || meeting
            || words.contains(where: { eventAnchorWords.contains($0) })

        // 1) Explizite Notiz-Ankündigung schlägt Uhrzeit/Tag
        //    („Notiz: Samstag 12 Uhr …“ bleibt Notiz).
        if let noteHit = firstIndexOfPhrase(notePhrases, in: text, words: words), noteHit <= 2 {
            return CaptureSuggestion(type: .note, title: title, date: nil, durationHours: duration,
                                     whenLabel: whenLabel(for: day), rawSpoken: spoken)
        }

        // 2) Vergangenheits-Erzählung → Notiz (Infinitive in der Story zählen nicht).
        if looksLikePastNarrative(words: words), !strongTodo {
            return CaptureSuggestion(type: .note, title: title, date: nil, durationHours: duration,
                                     whenLabel: "flexibel", rawSpoken: spoken)
        }

        // 3) Klarer Termin-Kontext (Person+Tag, Treffen, „Termin…“) — schwaches
        //    aber brauchbares Signal; Uhrzeit allein reicht hier nicht.
        if eventish, !strongTodo || appointment || meeting {
            let hour = time?.hour ?? dayPartHour(words: words) ?? 9
            let minute = time?.minute ?? 0
            let date: Date?
            if day != nil || time != nil {
                date = resolveDate(raw: raw, dayOffset: day, hour: hour, minute: minute,
                                   now: now, calendar: calendar)
            } else {
                date = nil
            }
            // Ohne Tag/Zeit und ohne Anker-Wort → nicht erzwingen.
            if date != nil || words.contains(where: { eventAnchorWords.contains($0) }) {
                return CaptureSuggestion(type: .event, title: title, date: date, durationHours: duration,
                                         whenLabel: whenLabel(for: day ?? (time != nil ? 0 : nil)),
                                         rawSpoken: spoken)
            }
        }

        // 4) To-Do schlägt bloße Zeit/Datum-Erwähnung
        //    („morgen Bananen kaufen“, „in einer Woche Hose besorgen“).
        if todoish {
            return CaptureSuggestion(type: .todo, title: title, date: nil, durationHours: duration,
                                     whenLabel: whenLabel(for: day), rawSpoken: spoken)
        }

        // 5) Uhrzeit ohne Notiz/To-Do/Termin-Cue — schwaches Event-Signal
        //    (provisorisch; AI darf umstufen). Nicht hart „Zeit ⇒ Termin“.
        if let time, !todoish {
            let date = resolveDate(raw: raw, dayOffset: day, hour: time.hour,
                                   minute: time.minute, now: now, calendar: calendar)
            return CaptureSuggestion(type: .event, title: title, date: date, durationHours: duration,
                                     whenLabel: whenLabel(for: day ?? 0), rawSpoken: spoken)
        }

        // 6) Nur Tag, kein Verb: "Montag Zahnarzt" → Termin.
        if let day, !todoish {
            let hour = dayPartHour(words: words) ?? 9
            let date = resolveDate(raw: raw, dayOffset: day, hour: hour, minute: 0,
                                   now: now, calendar: calendar)
            return CaptureSuggestion(type: .event, title: title, date: date, durationHours: duration,
                                     whenLabel: whenLabel(for: day), rawSpoken: spoken)
        }

        return CaptureSuggestion(type: .note, title: title, date: nil, durationHours: duration,
                                 whenLabel: "flexibel", rawSpoken: spoken)
    }

    /// Nur der provisorische Typ — für BoxRouter-Relatedness (Hot-Path).
    static func provisionalType(for raw: String,
                                now: Date = Date(),
                                calendar: Calendar = .current) -> CaptureType {
        classify(raw, now: now, calendar: calendar).type
    }

    /// "mit Anna im Park", "Treffen mit…" — Termin-Kontext (ohne Silence/Timer).
    private static func looksLikeMeeting(text: String, words: [String]) -> Bool {
        if meetingCues.contains(where: { text.contains($0) }) { return true }
        guard let mitIdx = words.firstIndex(of: "mit"), mitIdx + 1 < words.count else {
            return false
        }
        let after = words[(mitIdx + 1)...]
        return after.contains(where: { placePrepositions.contains($0) })
    }

    /// Possessiv/Artikel nach „mit“ → eher Erzählung („mit meiner Mam“), kein Termin.
    private static let mitNonPerson: Set<String> = [
        "meiner", "meinem", "meine", "mein",
        "deiner", "deinem", "deine", "dein",
        "seiner", "seinem", "seine", "sein",
        "ihrer", "ihrem", "ihre", "ihr",
        "unserer", "unserem", "unsere", "unser",
        "eurer", "eurem", "eure", "euer",
        "dem", "der", "den", "des", "einem", "einer", "einen",
        "ihm", "uns", "euch",
    ]

    /// Relative Tageswörter für Termin-Erkennung (ohne Silence).
    private static let relativeDays: Set<String> = [
        "heute", "morgen", "übermorgen", "uebermorgen",
    ]

    /// „mit Saskia … am Freitag / morgen / Nachmittag / 1330“ — Termin ohne „verabredet“.
    private static func looksLikeAppointment(words: [String]) -> Bool {
        appointmentStartIndex(in: words) != nil
    }

    /// Kompakte Spracherkennungs-Uhrzeit: „1330“ → 13:30.
    private static func isCompactClock(_ word: String) -> Bool {
        guard word.count == 4, Int(word) != nil else { return false }
        let h = Int(word.prefix(2))!, m = Int(word.suffix(2))!
        return (0...23).contains(h) && (0...59).contains(m)
    }

    /// Index von „mit“ + Person + Tages-/Zeit-Hinweis im Fenster danach.
    private static func appointmentStartIndex(in words: [String]) -> Int? {
        guard words.count >= 3 else { return nil }
        for i in 0..<(words.count - 1) where words[i] == "mit" {
            let person = words[i + 1]
            if mitNonPerson.contains(person) { continue }
            if placePrepositions.contains(person) { continue }
            if todoInfinitives.contains(person) || todoImperatives.contains(person) { continue }
            let end = min(i + 12, words.count)
            let window = words[(i + 1)..<end]
            if window.contains(where: {
                weekdays[$0] != nil
                    || relativeDays.contains($0)
                    || dayParts[$0] != nil
                    || isCompactClock($0)
                    || $0.contains(":")
            }) {
                return i
            }
        }
        return nil
    }

    /// Erzählung in der Vergangenheit — Notiz, keine Aufgabe.
    private static func looksLikePastNarrative(words: [String]) -> Bool {
        pastNarrativeStartIndex(in: words) != nil
    }

    private static let pastStarters: Set<String> = [
        "gestern", "vorgestern",
    ]
    private static let pastNarrativeCues: [[String]] = [
        ["war", "ich"], ["habe", "ich"], ["bin", "ich"],
        ["hatte", "ich"], ["wurde", "ich"],
    ]

    private static func pastNarrativeStartIndex(in words: [String]) -> Int? {
        for (i, word) in words.enumerated() where pastStarters.contains(word) {
            return i
        }
        for cue in pastNarrativeCues {
            if let i = firstIndex(of: cue, in: words) { return i }
        }
        // „… passiert“ / „du glaubst gar nicht“ oft am Ende einer Story —
        // nur zählen, wenn ein Hilfsverb der Vergangenheit früher vorkommt.
        if words.contains("passiert") || words.contains(where: { $0.hasPrefix("krass") }) {
            if let war = words.firstIndex(of: "war") { return war }
            if let habe = words.firstIndex(of: "habe") { return habe }
        }
        return nil
    }

    private static func firstIndex(of cue: [String], in words: [String]) -> Int? {
        guard cue.count <= words.count else { return nil }
        for i in 0...(words.count - cue.count) {
            if Array(words[i..<(i + cue.count)]) == cue { return i }
        }
        return nil
    }

    /// Starke To-Do-Signale (Imperativ/Phrase) — nicht nur irgendein Infinitiv.
    private static func looksLikeStrongTodo(text: String, words: [String]) -> Bool {
        if todoPhrases.contains(where: { text.contains($0) }) { return true }
        if let first = words.first, todoImperatives.contains(first) { return true }
        return false
    }

    /// Löst eine Zeitangabe wie "morgen 13:30" oder "Freitag 17:45" auf.
    /// Das Sprachmodell liefert die Angabe wörtlich, gerechnet wird hier —
    /// kleine Modelle verrechnen sich bei Wochentagen zuverlässig.
    static func date(from phrase: String,
                     now: Date = Date(),
                     calendar: Calendar = .current) -> Date? {
        let words = tokenize(phrase.lowercased())
        guard !words.isEmpty else { return nil }

        var day = dayOffset(words: words, now: now, calendar: calendar)
        let time = timeOfDay(words: words)
        guard day != nil || time != nil else { return nil }

        // "Freitag 17:45" kurz nach Mitternacht an einem Freitag meint heute,
        // nicht in einer Woche. dayOffset schiebt einen genannten Wochentag
        // sonst immer auf das nächste Vorkommen.
        if day == 7, let time, namesTodaysWeekday(words, now: now, calendar: calendar) {
            let todayAt = buildDate(dayOffset: 0, hour: time.hour, minute: time.minute,
                                    now: now, calendar: calendar)
            if todayAt > now { day = 0 }
        }

        return resolveDate(raw: phrase,
                           dayOffset: day,
                           hour: time?.hour ?? dayPartHour(words: words) ?? 9,
                           minute: time?.minute ?? 0,
                           now: now, calendar: calendar)
    }

    private static func namesTodaysWeekday(_ words: [String], now: Date,
                                           calendar: Calendar) -> Bool {
        let today = calendar.component(.weekday, from: now)
        return words.contains { weekdays[$0] == today }
    }

    // MARK: Bausteine

    /// Zerlegt in Wörter. Ziffern und Doppelpunkt bleiben zusammen, damit
    /// "14:30" ein Wort bleibt.
    private static func tokenize(_ text: String) -> [String] {
        text.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == ":") })
            .map(String.init)
    }

    private static func looksLikeTodo(text: String, words: [String], original: String) -> Bool {
        if todoPhrases.contains(where: { text.contains($0) }) { return true }
        if let first = words.first, todoImperatives.contains(first) { return true }
        if words.contains(where: { todoInfinitives.contains($0) }) { return true }

        // Was auf keiner Liste steht, erkennt Apples Wortart-Erkennung:
        // ein Verb in Grundform und kein gebeugtes Hilfsverb im Satz — das
        // ist das Muster von "Milch besorgen", nicht von "Das Buch war gut".
        if !LanguageTools.hasFiniteVerb(in: original),
           !LanguageTools.actionVerbs(in: original).isEmpty {
            return true
        }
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
    /// Öffentlich, damit SmartCapture gestrippte Zeiten nachziehen kann.
    static func clockTime(in raw: String) -> (hour: Int, minute: Int)? {
        timeOfDay(words: tokenize(raw.lowercased()))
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

        // "1330" — genau so liefert die Spracherkennung "dreizehn Uhr dreißig".
        for word in words where word.count == 4 && Int(word) != nil {
            let h = Int(word.prefix(2))!, m = Int(word.suffix(2))!
            if (0...23).contains(h), (0...59).contains(m) { return (adjust(h), m) }
        }

        for (idx, word) in words.enumerated() {
            // "halb 3" = 2:30
            if word == "halb", idx + 1 < words.count, let h = Int(words[idx + 1]), (1...23).contains(h) {
                return (adjust(h == 0 ? 23 : h - 1), 30)
            }
            // "viertel vor/nach 3"
            if word == "viertel", idx + 2 < words.count {
                let mid = words[idx + 1]
                if let h = Int(words[idx + 2]), (1...23).contains(h) {
                    if mid == "nach" { return (adjust(h), 15) }
                    if mid == "vor" {
                        let hour = h == 0 ? 23 : h - 1
                        return (adjust(hour), 45)
                    }
                }
            }
            // "10 uhr", "10 uhr 30", "um 10 uhr"
            if word == "uhr" {
                if idx > 0, let h = Int(words[idx - 1]), (0...23).contains(h) {
                    var minute = 0
                    if idx + 1 < words.count, let m = Int(words[idx + 1]), (0...59).contains(m) {
                        minute = m
                    }
                    return (adjust(h), minute)
                }
            }
            // "um 8" / "um 8:30"
            if word == "um", idx + 1 < words.count {
                let next = words[idx + 1]
                if next.contains(":") {
                    let parts = next.split(separator: ":")
                    if parts.count == 2,
                       let h = Int(parts[0]), let m = Int(parts[1]),
                       (0...23).contains(h), (0...59).contains(m) {
                        return (adjust(h), m)
                    }
                }
                if let h = Int(next), (0...23).contains(h) {
                    var minute = 0
                    if idx + 2 < words.count {
                        if words[idx + 2] == "uhr",
                           idx + 3 < words.count,
                           let m = Int(words[idx + 3]), (0...59).contains(m) {
                            minute = m
                        } else if let m = Int(words[idx + 2]), (0...59).contains(m) {
                            minute = m
                        }
                    }
                    return (adjust(h), minute)
                }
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

    /// Der Apple-Detektor versteht "am Freitag" oder "nächsten Dienstag"
    /// besser als jede Wortliste. Die Uhrzeit setzen wir selbst, weil unsere
    /// Regeln auf "halb 3" und "um 8 abends" geprüft sind — die trifft der
    /// Detektor nicht zuverlässig.
    private static func resolveDate(raw: String, dayOffset: Int?, hour: Int, minute: Int,
                                    now: Date, calendar: Calendar) -> Date {
        if let detected = LanguageTools.firstDate(in: raw) {
            var parts = calendar.dateComponents([.year, .month, .day], from: detected)
            parts.hour = hour
            parts.minute = minute
            if let combined = calendar.date(from: parts) { return combined }
        }
        return buildDate(dayOffset: dayOffset, hour: hour, minute: minute,
                         now: now, calendar: calendar)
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

    // MARK: - Mehrere Absichten in einer Aufnahme

    /// Wörter, die typischerweise eine neue Absicht einleiten. Beim Diktieren
    /// fehlt jede Satzzeichen-Hilfe, also sind das die einzigen Anhaltspunkte.
    /// Bewusst nur eindeutige Wendungen — "noch" allein käme viel zu oft mitten
    /// im Satz vor und würde alles zerhacken.
    private static let segmentCues: [[String]] = [
        ["notiz"], ["notizen"],
        ["erinnere"], ["erinner"],
        ["außerdem"], ["ausserdem"], ["danach"], ["übrigens"], ["uebrigens"],
        ["und", "dann"], ["dann", "noch"], ["und", "noch"],
        // Pflicht-Einstieg auch ohne direktes „noch“: „Ich muss mein Zimmer…“
        ["ich", "muss"], ["ich", "soll"], ["ich", "will"],
        ["ich", "muss", "noch"], ["ich", "soll", "noch"], ["ich", "will", "noch"],
        ["muss", "ich"], ["soll", "ich"],
        ["ich", "bin", "verabredet"], ["ich", "treffe"], ["ich", "habe", "termin"],
        ["termin", "mit"], ["aufgabe"],
    ]

    /// Einleitungen, die im Titel nichts verloren haben.
    private static let leadIns: [[String]] = [
        ["notiz", "an", "mich"], ["kurze", "notiz"], ["notiz"],
        ["erinnere", "mich", "daran"], ["erinnere", "mich"], ["erinner", "mich"],
        ["außerdem"], ["ausserdem"], ["danach"], ["übrigens"],
        ["und", "dann"], ["dann", "noch"], ["und", "noch"], ["aufgabe"],
        ["hallo"], ["hey"], ["hi"], ["servus"], ["moin"],
    ]

    /// Zerlegt eine Aufnahme in einzelne Absichten.
    /// "Zehn Eier morgen kaufen ich bin verabredet mit Saskia am Freitag
    ///  Notiz an mich Kalender aufräumen" → drei Teile.
    static func splitIntoSegments(_ raw: String) -> [String] {
        // Falls die Spracherkennung Satzzeichen geliefert hat, sind die das
        // verlässlichste Signal — daran zuerst trennen.
        let sentences = raw.split(whereSeparator: { ".!?;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var result: [String] = []
        for sentence in (sentences.isEmpty ? [raw] : sentences) {
            for part in splitAtCues(sentence) {           // 1. Signalwörter
                result.append(contentsOf: splitAtTypeChanges(part))   // 2. Typwechsel
            }
        }
        result = mergeLeadInOnly(result)
        return result.isEmpty ? [raw] : result
    }

    private static func splitAtCues(_ sentence: String) -> [String] {
        let words = sentence.split(separator: " ").map(String.init)
        guard words.count > 3 else { return [sentence] }
        let lower = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }

        var cuts: [Int] = []
        var index = 1                       // nie vor dem ersten Wort trennen
        while index < words.count {
            if matchesCue(lower, at: index) {
                // Zu kurze Schnipsel entstehen lassen wir nicht: der vorige
                // Teil braucht mindestens zwei Wörter.
                if index - (cuts.last ?? 0) >= 2 {
                    cuts.append(index)
                    index += 1
                    continue
                }
            }
            index += 1
        }

        guard !cuts.isEmpty else { return [sentence] }

        var segments: [String] = []
        var start = 0
        for cut in cuts + [words.count] {
            let part = words[start..<cut].joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            if !part.isEmpty { segments.append(part) }
            start = cut
        }
        return segments
    }


    // MARK: Trennen am Typwechsel
    //
    // Zweites Verfahren neben den Signalwörtern, nach Ricos Vorschlag: wo die
    // Art des Eintrags wechselt (Aufgabe → Termin → Notiz), fängt etwas Neues
    // an. Getrennt wird aber nur an einem erkennbaren Satzanfang — sonst
    // entstehen Fetzen wie "Uhr Kalender".

    private static let eventAnchorWords: Set<String> = [
        "verabredet", "termin", "termine", "treffe", "treffen",
        "meeting", "besprechung", "date",
    ]
    private static let timeAnchorWords: Set<String> = ["uhr", "halb"]

    /// Wörter, an denen ein neuer Gedanke beginnen kann.
    private static let starterWords: Set<String> = [
        "ich", "wir", "und", "dann", "außerdem", "ausserdem", "danach",
        "übrigens", "noch", "auch", "notiz", "notizen", "termin",
        "erinnere", "erinner", "aufgabe",
        "gestern", "vorgestern", "heute", "morgen",
        "hallo", "hey",
    ]

    /// Weichere Einstiege für Aufgabe→Termin (ohne „und dann“ im Transkript).
    /// Links-nach-rechts das früheste Trefferwort — „morgen mit Saskia um 13 Uhr…“.
    private static let softEventStarters: Set<String> = [
        "mit", "um", "am", "beim", "bei",
        "heute", "morgen", "übermorgen", "uebermorgen",
        "montag", "dienstag", "mittwoch", "donnerstag",
        "freitag", "samstag", "sonnabend", "sonntag",
    ]

    /// Teile, die nach Abzug der Einleitung nichts mehr enthalten — die
    /// gehören zum folgenden Teil ("Notiz an mich" + "noch Kalender aufräumen").
    /// Wichtig: auch „und dann“ / „und noch“, sonst wird die Cue allein committed.
    private static let leadInOnly: [[String]] = [
        ["notiz", "an", "mich"], ["kurze", "notiz"], ["notiz"],
        ["erinnere", "mich", "daran"], ["erinnere", "mich"], ["erinner", "mich"],
        ["aufgabe"], ["termin"], ["außerdem"], ["ausserdem"], ["danach"],
        ["übrigens"], ["uebrigens"],
        ["und", "dann"], ["dann", "noch"], ["und", "noch"],
        ["hallo"], ["hey"], ["hi"], ["servus"], ["moin"],
    ]

    private enum AnchorKind { case todo, event, note }

    private static func anchorKind(_ word: String, isFirst: Bool,
                                   verbs: Set<String>,
                                   pastContext: Bool) -> AnchorKind? {
        if notePhrases.contains(where: { word.hasPrefix($0) }) { return .note }
        if pastStarters.contains(word) { return .note }
        if eventAnchorWords.contains(word) || timeAnchorWords.contains(word) { return .event }
        if word.contains(":"), word.split(separator: ":").count == 2,
           Int(word.split(separator: ":")[0]) != nil { return .event }
        // „1330“ aus der Spracherkennung zählt als Termin-Anker (nicht nur in classify).
        if isCompactClock(word) { return .event }
        // In einer Erzählung zählen Infinitive nicht als neue Aufgabe
        // („gestern … einkaufen …“ bleibt Notiz).
        if pastContext { return nil }
        // verbs kommt von Apples Wortart-Erkennung — damit zählen auch Verben,
        // die auf keiner unserer Listen stehen.
        if todoInfinitives.contains(word) || verbs.contains(word)
            || (isFirst && todoImperatives.contains(word)) { return .todo }
        return nil
    }

    /// Satzanfang vor dem neuen Anker. Bei Aufgabe→Termin zusätzlich weiche
    /// Treffen-/Zeit-Einstiege („mit“, „um“, „morgen“…), sonst bleibt
    /// „Bananen kaufen morgen mit Saskia um 13 Uhr…“ fälschlich ein Segment.
    private static func boundary(before anchor: Int, after floor: Int, in lower: [String],
                                 from previousKind: AnchorKind, to nextKind: AnchorKind) -> Int? {
        if starterWords.contains(lower[anchor]) { return anchor }
        var index = anchor
        while index > floor + 1 {
            index -= 1
            if starterWords.contains(lower[index]) { return index }
        }

        if previousKind == .todo && nextKind == .event {
            // Frühesten weichen Einstieg links vom Event-Anker wählen.
            var candidate: Int?
            index = floor + 1
            while index < anchor {
                let word = lower[index]
                // Links mindestens zwei Wörter behalten („Bananen kaufen | morgen…“).
                if softEventStarters.contains(word), index >= 2 {
                    if candidate == nil { candidate = index }
                    // Tag / „mit“ schlägt bloßes „um“ (Termin-Kern früher).
                    if ["mit", "heute", "morgen", "übermorgen", "uebermorgen"]
                        .contains(word)
                        || weekdays[word] != nil {
                        return index
                    }
                }
                index += 1
            }
            if let candidate { return candidate }
            // „mit Saskia … Freitag“ / „Termin…“ selbst, wenn links genug Text bleibt.
            if softEventStarters.contains(lower[anchor]) || eventAnchorWords.contains(lower[anchor]),
               anchor >= 2 {
                return anchor
            }
        }

        // Termin → Aufgabe: Chores nicht an den Termin-Titel kleben.
        if previousKind == .event && nextKind == .todo {
            index = floor + 1
            while index < anchor {
                let word = lower[index]
                if ["ich", "und", "außerdem", "ausserdem", "danach", "übrigens", "uebrigens"]
                    .contains(word), index >= 2 {
                    return index
                }
                index += 1
            }
            // Infinitiv/Imperativ nach Kalender-Segment, ohne Pflicht-Cue davor.
            if (todoInfinitives.contains(lower[anchor]) || todoImperatives.contains(lower[anchor])),
               anchor >= 3 {
                return anchor
            }
        }

        // Aufgabe/Termin → Notiz: Vergangenheits-Einstieg.
        if nextKind == .note, previousKind != .note {
            if pastStarters.contains(lower[anchor]) { return anchor }
            if anchor >= 1,
               Array(lower[(anchor - 1)...anchor]).count >= 2 {
                for cue in pastNarrativeCues where cue.count == 2 {
                    if lower[anchor] == cue[0],
                       anchor + 1 < lower.count,
                       lower[anchor + 1] == cue[1],
                       anchor >= 2 {
                        return anchor
                    }
                }
            }
        }
        return nil
    }

    private static func splitAtTypeChanges(_ sentence: String) -> [String] {
        let words = sentence.split(separator: " ").map(String.init)
        guard words.count >= 6 else { return [sentence] }
        let lower = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }

        let verbs = LanguageTools.actionVerbs(in: sentence)
        var found: [(index: Int, kind: AnchorKind)] = []

        // Inhaltliche Typ-Anker (Aufgabe / Termin / Notiz), inkl. Person+Tag
        // und Vergangenheits-Erzählung — ohne „und dann“ zwischen Absichten.
        var pastContext = false
        for (i, word) in lower.enumerated() {
            if let kind = anchorKind(word, isFirst: i == 0, verbs: verbs,
                                     pastContext: pastContext) {
                found.append((i, kind))
                if kind == .note { pastContext = true }
            }
        }
        if let appt = appointmentStartIndex(in: lower) {
            found.append((appt, .event))
        }
        if let past = pastNarrativeStartIndex(in: lower) {
            found.append((past, .note))
        }

        // Nach Index sortieren, doppelte Positionen: erster Kind-Eintrag gewinnt,
        // außer Event/Note an derselben Stelle (explizite Muster bevorzugen).
        found.sort { a, b in
            if a.index != b.index { return a.index < b.index }
            return kindPriority(a.kind) > kindPriority(b.kind)
        }
        var deduped: [(index: Int, kind: AnchorKind)] = []
        for item in found {
            if let last = deduped.last, last.index == item.index { continue }
            // Nach Notiz-Start keine neuen To-Do-Anker mehr (Story bleibt eins).
            if let last = deduped.last, last.kind == .note, item.kind == .todo {
                continue
            }
            deduped.append(item)
        }
        found = deduped

        guard found.count >= 2 else { return [sentence] }

        var cuts: [Int] = []
        var previous = found[0]
        for anchor in found.dropFirst() {
            if anchor.kind != previous.kind,
               let cut = boundary(before: anchor.index, after: previous.index, in: lower,
                                  from: previous.kind, to: anchor.kind),
               cut > (cuts.last ?? 0) + 1, cut < words.count {
                cuts.append(cut)
            } else if anchor.kind == .todo, previous.kind == .todo,
                      let und = undTodoCut(between: previous.index, and: anchor.index, in: lower),
                      und > (cuts.last ?? 0) + 1, und < words.count {
                // Mehrere To-Dos: „… aufräumen | Und neue Rosen noch kaufen“
                cuts.append(und)
            }
            previous = anchor
        }
        guard !cuts.isEmpty else { return [sentence] }

        var segments: [String] = []
        var start = 0
        for cut in cuts + [words.count] {
            let part = words[start..<cut].joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            if !part.isEmpty { segments.append(part) }
            start = cut
        }
        return segments
    }

    private static func kindPriority(_ kind: AnchorKind) -> Int {
        switch kind {
        case .note: return 3
        case .event: return 2
        case .todo: return 1
        }
    }

    private static func mergeLeadInOnly(_ segments: [String]) -> [String] {
        var result: [String] = []
        var pending = ""
        for segment in segments {
            let lower = segment.split(separator: " ")
                .map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
            if leadInOnly.contains(lower) {
                pending = pending.isEmpty ? segment : pending + " " + segment
                continue
            }
            result.append(pending.isEmpty ? segment : pending + " " + segment)
            pending = ""
        }
        if !pending.isEmpty { result.append(pending) }
        return result.isEmpty ? segments : result
    }

    private static func matchesCue(_ lower: [String], at index: Int) -> Bool {
        // „Noch was zum Termin…“ ist Fortsetzung, kein neuer Termin-Cue.
        if isContinuationTerminCue(lower, at: index) { return false }

        for cue in segmentCues where index + cue.count <= lower.count {
            if Array(lower[index..<(index + cue.count)]) == cue { return true }
        }
        // „Und … noch … INFINITIV“ / „Und … kaufen“ — neue Pflicht, kein Listen-„und“.
        if looksLikeUndObligation(in: lower, at: index) { return true }
        return false
    }

    /// „noch was zum Termin mit …“ — nicht an „termin mit“ schneiden.
    private static func isContinuationTerminCue(_ lower: [String], at index: Int) -> Bool {
        guard index < lower.count, lower[index] == "termin" else { return false }
        // Fenster davor: noch was zum/zur/zu
        let start = max(0, index - 4)
        let before = Array(lower[start..<index])
        let joined = before.joined(separator: " ")
        return joined.contains("noch was zum")
            || joined.contains("noch was zur")
            || joined.contains("noch was zu")
            || joined.hasSuffix("zum")
            || joined.hasSuffix("zur")
            || before.suffix(2) == ["noch", "zum"]
            || before.suffix(2) == ["noch", "zur"]
    }

    /// „Und neue Rosen noch kaufen“ — Abstand erlaubt; „Bananen und Milch“ nicht.
    private static func looksLikeUndObligation(in lower: [String], at index: Int) -> Bool {
        guard index >= 2, index < lower.count, lower[index] == "und" else { return false }
        // „und dann“ / „und noch“ sind eigene Cues — hier nicht doppelt.
        if index + 1 < lower.count {
            let next = lower[index + 1]
            if next == "dann" || next == "noch" { return false }
        }
        let end = min(index + 7, lower.count)
        let window = Array(lower[(index + 1)..<end])
        guard window.contains(where: { todoInfinitives.contains($0) }) else { return false }
        // Mit „noch“ klar; ohne „noch“ nur wenn Infinitiv nahe am Ende der Phrase.
        if window.contains("noch") { return true }
        if let lastInf = window.lastIndex(where: { todoInfinitives.contains($0) }),
           lastInf <= 4 {
            return true
        }
        return false
    }

    /// Schnitt bei „und“ zwischen zwei To-Do-Ankern.
    private static func undTodoCut(between floor: Int, and anchor: Int, in lower: [String]) -> Int? {
        guard floor + 1 < anchor else { return nil }
        for i in (floor + 1)..<anchor where lower[i] == "und" && i >= 2 {
            // Zwischen zwei Infinitiv-Ankern ist „und“ eine neue Pflicht
            // („aufräumen | Und Rosen kaufen“), kein Einkaufs-Listen-„und“.
            return i
        }
        return nil
    }

    /// Streicht eine einleitende Wendung, damit im Titel nicht
    /// "Notiz an mich Kalender aufräumen" steht.
    private static func cleanedTitle(_ raw: String) -> String {
        let words = raw.trimmingCharacters(in: .whitespaces).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return raw }
        let lower = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }

        for lead in leadIns where lead.count < words.count {
            if Array(lower[0..<lead.count]) == lead {
                var rest = Array(words[lead.count...])
                // Ein übriggebliebenes Füllwort am Anfang mitnehmen.
                if let first = rest.first?.lowercased(), ["noch", "dass", "das"].contains(first) {
                    rest.removeFirst()
                }
                guard !rest.isEmpty else { return raw }
                return capitalizeFirst(rest.joined(separator: " "))
            }
        }
        return capitalizeFirst(words.joined(separator: " "))
    }

    private static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    /// Der übliche Weg von außen: Aufnahme → Context-Boxes (open/extend/retarget).
    /// Für Live-Segmente lieber `classifySegment` — eine Box = ein Eintrag.
    static func classifyAll(_ raw: String,
                            now: Date = Date(),
                            calendar: Calendar = .current) -> [CaptureSuggestion] {
        let cleaned = BoxRouter.stripFiller(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !cleaned.isEmpty else { return [] }
        if BoxRouter.isClearlyIrrelevant(cleaned) { return [] }
        let segments = splitIntoSegments(cleaned)
            .filter { !BoxRouter.isClearlyIrrelevant($0) }
        let boxes = BoxRouter.buildBoxes(from: segments, now: now, calendar: calendar)
        return exclusivePerSegment(boxes)
    }

    /// Ein gesprochenes Segment → genau ein Draft (kein Split, kein Listen-Wipe).
    /// `nil` = irrelevant (Smalltalk) oder leer — keine Box.
    static func classifySegment(_ raw: String,
                                now: Date = Date(),
                                calendar: Calendar = .current) -> CaptureSuggestion? {
        let trimmed = BoxRouter.stripFiller(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return nil }
        guard !BoxRouter.isClearlyIrrelevant(trimmed) else { return nil }
        var item = classify(trimmed, now: now, calendar: calendar)
        item.rawSpoken = trimmed
        // Einzelnes Segment: To-Do schlägt Notiz (nie beide).
        return exclusivePerSegment([item]).first
    }

    /// Wachsendes Transkript → abgeschlossene Prefixe + Live-Ende.
    /// Abschluss nur inhaltlich (Satzzeichen / Cues / Typwechsel), nie Silence.
    /// Filler wird vorher gestrichen; Box-Routing passiert im Commit-Store.
    /// Irrelevante Segmente fliegen raus (keine Live-Box für „Hallo hallo“).
    static func partitionGrowing(_ raw: String) -> (complete: [String], live: String?) {
        let cleaned = BoxRouter.stripFiller(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !cleaned.isEmpty else { return ([], nil) }
        if BoxRouter.isClearlyIrrelevant(cleaned) { return ([], nil) }
        let segments = splitIntoSegments(cleaned)
            .filter { !BoxRouter.isClearlyIrrelevant($0) }
        guard let last = segments.last else { return ([], nil) }
        if segments.count == 1 { return ([], last) }
        return (Array(segments.dropLast()), last)
    }

    /// Pro Absicht genau ein Typ: wenn Text schon To-Do ist, keine Notiz dazu.
    /// Termin bleibt unberührt (eigene Absicht mit Uhrzeit/Tag).
    static func exclusivePerSegment(_ items: [CaptureSuggestion]) -> [CaptureSuggestion] {
        guard items.count > 1 else { return items }
        var result: [CaptureSuggestion] = []
        for item in items {
            if item.type == .note {
                let noteKey = normalizeTitle(item.title)
                let duplicateTodo = result.contains {
                    $0.type == .todo && titlesOverlap(normalizeTitle($0.title), noteKey)
                } || items.contains {
                    $0.type == .todo && titlesOverlap(normalizeTitle($0.title), noteKey)
                }
                if duplicateTodo { continue }
            }
            if item.type == .todo {
                // Bereits angelegte Notiz mit gleichem Inhalt entfernen.
                result.removeAll {
                    $0.type == .note && titlesOverlap(normalizeTitle($0.title), normalizeTitle(item.title))
                }
            }
            result.append(item)
        }
        return result
    }

    private static func normalizeTitle(_ title: String) -> String {
        title.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    private static func titlesOverlap(_ a: String, _ b: String) -> Bool {
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        if a.contains(b) || b.contains(a) { return true }
        let aw = Set(a.split(separator: " ").map(String.init))
        let bw = Set(b.split(separator: " ").map(String.init))
        guard !aw.isEmpty, !bw.isEmpty else { return false }
        let shared = aw.intersection(bw)
        // Mindestens die Hälfte der kürzeren Titel-Wörter gemeinsam.
        return Double(shared.count) >= Double(min(aw.count, bw.count)) * 0.5
    }

}
