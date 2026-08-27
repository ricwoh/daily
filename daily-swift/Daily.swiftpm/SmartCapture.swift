import Foundation

// MARK: - Apple Intelligence als Aufwertung (optional)
//
// Läuft komplett auf dem Gerät: nichts geht ins Netz, kostet nichts, braucht
// keinen Schlüssel. Verlangt aber iOS 26 und ein Apple-Intelligence-fähiges
// Gerät (iPad Air M2 z. B. kann es, ein älteres iPad nicht).
//
// Deshalb ist das hier eine ZUGABE, keine Voraussetzung:
//   - Ältere SDKs kennen das Framework nicht  -> #if canImport
//   - Ältere Systeme haben es nicht           -> @available(iOS 26)
//   - Fähiges Gerät, aber abgeschaltet        -> availability-Prüfung
// In allen drei Fällen liefert SmartCapture nil und die Regeln aus
// CaptureClassifier übernehmen wie bisher.

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct CapturedItem {
    @Guide(description: "Genau eines dieser Wörter: aufgabe, termin, notiz")
    var kind: String

    @Guide(description: "Kurzer Titel in der Sprache der Eingabe, ohne Einleitungen wie 'Notiz an mich'")
    var title: String

    @Guide(description: "Bei einem Termin Datum und Uhrzeit als 2026-09-04 13:00, sonst leerer Text")
    var when: String

    @Guide(description: "Dauer eines Termins in Minuten, 60 wenn nichts gesagt wurde, sonst 0")
    var durationMinutes: Int
}

@available(iOS 26.0, *)
@Generable
struct CapturedItems {
    @Guide(description: "Ein Eintrag je eigenständiger Absicht in der Eingabe")
    var items: [CapturedItem]
}
#endif

enum SmartCapture {

    /// `true`, wenn das Gerät das Modell wirklich benutzen kann.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        return false
        #else
        return false
        #endif
    }

    /// Zerlegt und ordnet die Aufnahme ein. `nil` heißt: hier gibt es nichts
    /// zu holen — dann gelten die Regeln.
    static func suggestions(for text: String, now: Date = Date()) async -> [CaptureSuggestion]? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        do {
            let session = LanguageModelSession()
            let result = try await session.respond(to: prompt(for: trimmed, now: now),
                                                   generating: CapturedItems.self)
            let items = result.content.items.compactMap { convert($0, now: now) }
            return items.isEmpty ? nil : items
        } catch {
            // Modell überlastet, abgeschaltet, Anfrage abgelehnt — egal,
            // die Regeln fangen es auf.
            print("Daily: Apple-Intelligence-Auswertung fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    // MARK: Prompt

    private static func prompt(for text: String, now: Date) -> String {
        """
        Du ordnest eine diktierte Notiz für einen Tagesplaner ein.
        Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

        \(calendarTable(now: now))

        Zerlege den Text in einzelne Absichten. Für jede Absicht:
        - kind: "aufgabe" wenn etwas zu erledigen ist,
                "termin" wenn eine Uhrzeit, ein Tag oder eine Dauer genannt wird,
                "notiz" wenn es nur festgehalten werden soll.
        - title: worum es geht, mit allen wichtigen Angaben aus dem Text.
                 Namen, Sorten und Orte gehören in den Titel.
                 Weglassen: Einleitungen wie "Notiz an mich", "ich muss noch".
        - when: nur bei einem Termin, als Datum aus der Liste oben plus Uhrzeit,
                zum Beispiel 2026-09-04 13:00. Sonst leerer Text.
        - durationMinutes: bei einem Termin die genannte Dauer in Minuten,
                60 wenn keine genannt wurde. Sonst 0.

        Wichtig:
        - Nimm Datumsangaben ausschließlich aus der Liste oben.
          Rechne selbst kein Datum aus und nimm nie eines aus der Vergangenheit.
        - Der Text stammt aus Spracherkennung und kann Fehler enthalten.
          Erfinde nichts dazu, lass Unverständliches lieber weg.
        - Enthält der Text nur eine Absicht, gib genau einen Eintrag zurück.

        Beispiel:
        Eingabe: "Am Freitag bin ich mit Jacek um 17:45 bouldern ich muss noch
        Eiscreme kaufen Vanille morgen schaue ich Fußball der geht ne Stunde"
        Ergebnis: drei Einträge —
        termin "Bouldern mit Jacek" am Freitag um 17:45, 60 Minuten;
        aufgabe "Eiscreme kaufen, Vanille";
        termin "Fußball schauen" morgen, 60 Minuten.

        Text: \(text)
        """
    }

    /// Kalender zum Nachschlagen. Ohne den rechnen kleine Modelle Wochentage
    /// falsch aus — im Test wurde aus "am Freitag" ein Dienstag in der
    /// Vergangenheit.
    private static func calendarTable(now: Date) -> String {
        let cal = Calendar.current
        var lines = ["Diese Daten gelten:"]
        for offset in 0...7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: now) else { continue }
            let weekday = DateFormatter.promptWeekday.string(from: day)
            let iso = DateFormatter.promptDay.string(from: day)
            let label: String
            switch offset {
            case 0: label = "heute (\(weekday))"
            case 1: label = "morgen (\(weekday))"
            case 2: label = "übermorgen (\(weekday))"
            default: label = weekday
            }
            lines.append("- \(label) = \(iso)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Umwandlung

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func convert(_ item: CapturedItem, now: Date) -> CaptureSuggestion? {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let date = validDate(parseDate(item.when), now: now)
        let type: CaptureType
        switch item.kind.lowercased() {
        case let k where k.hasPrefix("aufgabe"): type = .todo
        case let k where k.hasPrefix("termin"):  type = .event
        default:                                 type = .note
        }

        // Termin ohne brauchbares Datum ist kein Termin.
        if type == .event, date == nil {
            return CaptureSuggestion(type: .todo, title: title, date: nil,
                                     durationHours: 1, whenLabel: "flexibel")
        }

        return CaptureSuggestion(type: type, title: title, date: date,
                                 durationHours: hours(from: item.durationMinutes),
                                 whenLabel: whenLabel(for: date, now: now))
    }
    #endif

    /// Das Modell verrechnet sich bei Wochentagen. Ein Termin, der vor heute
    /// liegt, war nie gemeint — dann lieber gar kein Datum, als eines, das
    /// den Eintrag im Kalender in der Vergangenheit vergräbt.
    private static func validDate(_ date: Date?, now: Date) -> Date? {
        guard let date else { return nil }
        let cal = Calendar.current
        return date < cal.startOfDay(for: now) ? nil : date
    }

    /// Die Dauer-Auswahl im Sheet geht in ganzen Stunden.
    private static func hours(from minutes: Int) -> Int {
        guard minutes > 0 else { return 1 }
        return min(4, max(1, Int((Double(minutes) / 60).rounded())))
    }

    private static func parseDate(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        for formatter in DateFormatter.promptDateFormats {
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    private static func whenLabel(for date: Date?, now: Date) -> String {
        guard let date else { return "flexibel" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day],
                                      from: cal.startOfDay(for: now),
                                      to: cal.startOfDay(for: date)).day ?? 0
        switch days {
        case ..<1:   return "heute"
        case 1...6:  return "diese-woche"
        default:     return "nächste-woche"
        }
    }
}

private extension DateFormatter {
    static let promptStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE, d. MMMM yyyy, HH:mm"
        return f
    }()

    static let promptWeekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE"
        return f
    }()

    static let promptDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Was das Modell realistischerweise zurückgibt.
    static let promptDateFormats: [DateFormatter] = 
        ["yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f
        }
}
