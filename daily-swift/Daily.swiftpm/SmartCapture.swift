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
        let stamp = DateFormatter.promptStamp.string(from: now)
        return """
        Du ordnest eine diktierte Notiz für einen Tagesplaner ein.
        Jetzt ist \(stamp).

        Zerlege den Text in einzelne Absichten. Für jede Absicht:
        - kind: "aufgabe" wenn etwas zu erledigen ist,
                "termin" wenn es eine Verabredung mit Zeitbezug ist,
                "notiz" wenn es nur festgehalten werden soll.
        - title: kurzer Titel, ohne Füllwörter und ohne Einleitungen.
        - when: nur bei einem Termin, als 2026-09-04 13:00. Sonst leer.

        Der Text stammt aus Spracherkennung und kann Fehler enthalten.
        Erfinde nichts dazu. Enthält er nur eine Absicht, gib genau einen
        Eintrag zurück.

        Text: \(text)
        """
    }

    // MARK: Umwandlung

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func convert(_ item: CapturedItem, now: Date) -> CaptureSuggestion? {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let date = parseDate(item.when)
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
                                 durationHours: 1,
                                 whenLabel: whenLabel(for: date, now: now))
    }
    #endif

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

    /// Was das Modell realistischerweise zurückgibt.
    static let promptDateFormats: [DateFormatter] = 
        ["yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f
        }
}
