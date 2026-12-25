import Foundation

// MARK: - Tagesbriefing
//
// Bündelt, was heute noch ansteht, zu ein paar Sätzen oben auf "Heute".
//
// Arbeitsteilung wie bei der Schnellerfassung:
//   - Regeln rechnen: welche Termine noch kommen, was gerade läuft, wo das
//     längste freie Fenster liegt, welche Aufgaben zählen. (BriefingFacts)
//   - Daraus entsteht immer zuerst ein Briefing aus festen Sätzen.
//     (BriefingComposer) Das läuft sofort, überall, ohne Modell.
//   - Kann das Gerät Apple Intelligence, formuliert das Modell dieselben
//     Fakten freundlicher um. (SmartBriefing) Es rechnet nichts selbst:
//     nennt es eine Uhrzeit, die in den Fakten nicht vorkommt, wird seine
//     Antwort verworfen und die Regel-Fassung bleibt stehen.
//
// Notizen sind laut docs/agents/PROJECT.md kein Futter für die Planung. Deshalb fließen
// nur Notizen ein, die Rico ausdrücklich markiert:
//   #heute    -> erscheint im Briefing unter "Gemerkt"
//   #briefing -> Wünsche zum Ton, liest nur das Modell

// MARK: Fakten

struct BriefingFacts: Equatable {

    struct Block: Equatable {
        var title: String
        var start: Int   // Minuten seit Mitternacht
        var end: Int
    }

    struct Window: Equatable {
        var start: Int
        var end: Int
        var minutes: Int { end - start }
    }

    struct NoteHint: Equatable {
        var title: String
        var body: String
        /// #briefing: Anweisung zum Ton, kein Inhalt fürs Briefing.
        var isStyle: Bool
    }

    /// "Freitag, 18. Dezember"
    var dayLabel: String
    var nowMinutes: Int
    /// Alle Termine des Tages, nach Beginn sortiert.
    var blocks: [Block]
    /// Läuft gerade.
    var current: Block?
    /// Beginnt noch heute (nach jetzt).
    var upcoming: [Block]
    /// Wichtige offene Aufgaben zuerst, dann die für heute. Höchstens drei.
    var priorities: [String]
    /// Offene flexible To-Dos vom Dashboard.
    var flexOpen: [String]
    /// Alle offenen Aufgaben, für "und X weitere".
    var openTaskCount: Int
    var freeWindow: Window?
    var notes: [NoteHint]

    /// Annahme: Der planbare Tag geht von 7 bis 22 Uhr. Freie Zeit davor
    /// oder danach ist kein "Fenster" für Aufgaben.
    static let dayStart = 7 * 60
    static let dayEnd   = 22 * 60
    /// Kürzere Lücken lohnen sich nicht zu erwähnen.
    static let minWindow = 30

    static func collect(events: [CalEvent],
                        tasks: [TaskItem],
                        flexTodos: [TaskItem],
                        notes: [Note],
                        now: Date = Date(),
                        calendar: Calendar = .current) -> BriefingFacts {
        let nowMinutes = calendar.component(.hour, from: now) * 60
                       + calendar.component(.minute, from: now)
        // Gleiche Zählung wie TodayView und QuickCapture: 0 = Montag.
        let today = (calendar.component(.weekday, from: now) + 5) % 7

        let blocks = events
            .filter { $0.day == today }
            .sorted { $0.startMinutes < $1.startMinutes }
            .map { Block(title: $0.title, start: $0.startMinutes, end: $0.endMinutes) }

        let current  = blocks.last { $0.start <= nowMinutes && $0.end > nowMinutes }
        let upcoming = blocks.filter { $0.start > nowMinutes }

        let open = tasks.filter { !$0.done }
        let important = open.filter { $0.important }
        let forToday  = open.filter { !$0.important && isForToday($0.meta) }
        let priorities = Array((important + forToday).prefix(3)).map(\.title)

        let flexOpen = flexTodos.filter { !$0.done }.map(\.title)

        let hints = notes
            .filter { !$0.archived && ($0.tags.contains("briefing") || $0.tags.contains("heute")) }
            .prefix(3)
            .map { NoteHint(title: $0.title, body: String($0.body.prefix(200)),
                            isStyle: !$0.tags.contains("heute")) }

        return BriefingFacts(
            dayLabel: DateFormatter.briefingDay.string(from: now),
            nowMinutes: nowMinutes,
            blocks: blocks,
            current: current,
            upcoming: upcoming,
            priorities: priorities,
            flexOpen: flexOpen,
            openTaskCount: open.count,
            freeWindow: longestFreeWindow(blocks: blocks, from: nowMinutes),
            notes: Array(hints)
        )
    }

    /// Aufgaben tragen ihr "Wann" als Text, z. B. "heute" oder "flexibel · heute".
    private static func isForToday(_ meta: String) -> Bool {
        meta.lowercased().contains("heute")
    }

    /// Größte Lücke zwischen jetzt (frühestens 7 Uhr) und 22 Uhr.
    static func longestFreeWindow(blocks: [Block], from nowMinutes: Int) -> Window? {
        var cursor = max(nowMinutes, dayStart)
        var best: Window?
        func consider(_ end: Int) {
            let w = Window(start: cursor, end: min(end, dayEnd))
            if w.minutes >= minWindow && w.minutes > (best?.minutes ?? 0) { best = w }
        }
        for block in blocks where block.end > cursor {
            if block.start > cursor { consider(block.start) }
            cursor = max(cursor, block.end)
            if cursor >= dayEnd { break }
        }
        if cursor < dayEnd { consider(dayEnd) }
        return best
    }

    /// Ändert sich nur, wenn sich am Inhalt etwas ändert — nicht jede Minute.
    /// Dient als Schlüssel für den Zwischenspeicher.
    var fingerprint: String {
        var parts = [dayLabel]
        parts.append("c:" + (current.map { "\($0.title)@\($0.start)" } ?? "-"))
        parts.append("u:" + upcoming.map { "\($0.title)@\($0.start)-\($0.end)" }.joined(separator: ","))
        parts.append("p:" + priorities.joined(separator: ","))
        parts.append("f:" + flexOpen.joined(separator: ","))
        parts.append("n:\(openTaskCount)")
        parts.append("w:" + (freeWindow.map { "\($0.start)-\($0.end)" } ?? "-"))
        parts.append("h:" + notes.map(\.title).joined(separator: ","))
        return parts.joined(separator: "|")
    }

    /// Jede Uhrzeit, die ein Briefing nennen darf.
    var allowedTimes: Set<String> {
        var times = Set<String>()
        for b in blocks { times.insert(Self.clock(b.start)); times.insert(Self.clock(b.end)) }
        if let w = freeWindow { times.insert(Self.clock(w.start)); times.insert(Self.clock(w.end)) }
        return times
    }

    static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) h"
        default:     return "\(h) h \(m) min"
        }
    }
}

// MARK: Ergebnis

struct Briefing: Codable, Equatable {
    enum Source: String, Codable { case rules, model }

    var headline: String
    var lines: [String]
    var source: Source
    var fingerprint: String
}

// MARK: Feste Sätze

enum BriefingComposer {

    static func rules(_ f: BriefingFacts) -> Briefing {
        let weekday = f.dayLabel.components(separatedBy: ",").first ?? f.dayLabel
        let remaining = f.upcoming.count + (f.current == nil ? 0 : 1)

        let headline: String
        switch (remaining, f.priorities.count) {
        case (0, 0): headline = "\(weekday): nichts Festes mehr heute"
        case (0, _): headline = "\(weekday): keine Termine mehr, Zeit für Aufgaben"
        case (1, _): headline = "\(weekday): noch ein Termin"
        default:     headline = "\(weekday): noch \(remaining) Termine"
        }

        var lines: [String] = []

        if let c = f.current {
            lines.append("Jetzt: \(c.title) bis \(BriefingFacts.clock(c.end)).")
        }
        if let next = f.upcoming.first {
            lines.append("Als Nächstes: \(next.title) um \(BriefingFacts.clock(next.start)).")
            let later = f.upcoming.dropFirst().prefix(3)
                .map { "\($0.title) \(BriefingFacts.clock($0.start))" }
            if !later.isEmpty {
                lines.append("Danach: \(later.joined(separator: ", ")).")
            }
        } else if f.current == nil {
            lines.append(f.blocks.isEmpty ? "Heute stehen keine Termine im Kalender."
                                          : "Alle Termine für heute sind durch.")
        }

        if let w = f.freeWindow {
            var line = "Freies Fenster: \(BriefingFacts.clock(w.start))–\(BriefingFacts.clock(w.end)) (\(BriefingFacts.duration(w.minutes)))"
            if let top = f.priorities.first { line += ", passt für „\(top)“" }
            lines.append(line + ".")
        }

        if !f.priorities.isEmpty {
            var line = "Wichtig: \(f.priorities.joined(separator: ", "))"
            let rest = f.openTaskCount - f.priorities.count
            if rest > 0 { line += " – und \(rest) weitere offen" }
            lines.append(line + ".")
        }

        if !f.flexOpen.isEmpty {
            lines.append("Flexibel offen: \(f.flexOpen.prefix(3).joined(separator: ", ")).")
        }

        let remembered = f.notes.filter { !$0.isStyle }.map(\.title)
        if !remembered.isEmpty {
            lines.append("Gemerkt: \(remembered.joined(separator: ", ")).")
        }

        return Briefing(headline: headline, lines: lines, source: .rules, fingerprint: f.fingerprint)
    }
}

// MARK: - Apple Intelligence (optional, wie SmartCapture)

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct BriefingText {
    @Guide(description: "Überschrift, höchstens sechs Wörter, ohne Satzzeichen am Ende")
    var headline: String

    @Guide(description: "Zwei bis vier kurze Sätze auf Deutsch, per du, nur mit Angaben aus den Fakten")
    var sentences: [String]
}
#endif

enum SmartBriefing {

    /// `nil` heißt: Modell nicht da, abgelehnt oder unzuverlässig —
    /// dann bleibt die Regel-Fassung stehen.
    static func compose(_ facts: BriefingFacts) async -> Briefing? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), SmartCapture.isAvailable else { return nil }
        do {
            let session = LanguageModelSession()
            let result = try await session.respond(to: prompt(for: facts),
                                                   generating: BriefingText.self)
            return validated(headline: result.content.headline,
                             sentences: result.content.sentences,
                             facts: facts)
        } catch {
            print("Daily: Apple-Intelligence-Briefing fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Verwirft Antworten, die leer sind oder Uhrzeiten erfinden.
    static func validated(headline: String, sentences: [String],
                          facts: BriefingFacts) -> Briefing? {
        let head = headline.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = sentences
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !head.isEmpty, !lines.isEmpty, lines.count <= 5 else { return nil }

        let allowed = facts.allowedTimes
        let mentioned = (lines + [head]).flatMap(clockTimes(in:))
        guard mentioned.allSatisfy(allowed.contains) else { return nil }

        return Briefing(headline: head, lines: lines, source: .model,
                        fingerprint: facts.fingerprint)
    }

    /// Findet "9:00", "09:00", "17.45" und gibt sie als "HH:MM" zurück.
    static func clockTimes(in text: String) -> [String] {
        let pattern = #"\b([01]?\d|2[0-3])[:.]([0-5]\d)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let h = Int(ns.substring(with: m.range(at: 1))),
                  let mm = Int(ns.substring(with: m.range(at: 2))) else { return nil }
            return BriefingFacts.clock(h * 60 + mm)
        }
    }

    static func prompt(for f: BriefingFacts) -> String {
        func list(_ items: [String]) -> String {
            items.isEmpty ? "keine" : items.map { "- \($0)" }.joined(separator: "\n")
        }
        let current = f.current.map { "\($0.title), \(BriefingFacts.clock($0.start))–\(BriefingFacts.clock($0.end))" } ?? "nichts"
        let upcoming = f.upcoming.map { "\($0.title), \(BriefingFacts.clock($0.start))–\(BriefingFacts.clock($0.end))" }
        let window = f.freeWindow.map {
            "\(BriefingFacts.clock($0.start))–\(BriefingFacts.clock($0.end)) (\(BriefingFacts.duration($0.minutes)))"
        } ?? "keins"
        func text(_ n: BriefingFacts.NoteHint) -> String {
            n.body.isEmpty ? n.title : "\(n.title): \(n.body)"
        }
        let notes = f.notes.filter { !$0.isStyle }.map(text)
        let style = f.notes.filter(\.isStyle).map(text)

        return """
        Du schreibst das Tagesbriefing in einem persönlichen Tagesplaner.
        Heute ist \(f.dayLabel), es ist \(BriefingFacts.clock(f.nowMinutes)).

        Fakten (vollständig und richtig, rechne nichts nach):
        Läuft gerade: \(current)
        Kommt heute noch:
        \(list(upcoming))
        Längstes freies Fenster: \(window)
        Wichtige Aufgaben:
        \(list(f.priorities))
        Offene Aufgaben insgesamt: \(f.openTaskCount)
        Flexible To-Dos:
        \(list(f.flexOpen))
        Vom Nutzer für heute gemerkt:
        \(list(notes))

        Wünsche des Nutzers zum Ton:
        \(list(style))

        Schreib eine kurze Überschrift und zwei bis vier Sätze.
        - Sprich den Nutzer mit du an. Ruhig, direkt, kein Bla.
        - Nenne zuerst, was als Nächstes kommt, dann was wichtig ist.
        - Wenn es ein freies Fenster gibt, schlag dafür die erste wichtige
          Aufgabe vor.
        - Verwende nur Uhrzeiten, die oben stehen. Erfinde keine Termine,
          Aufgaben oder Zahlen.
        - Halte dich an die Wünsche zum Ton.
        """
    }
}

// MARK: - Zwischenspeicher
//
// Ein Eintrag reicht: das letzte Briefing samt Fingerabdruck. Stimmt der
// beim nächsten Öffnen noch, wird das Modell nicht erneut gefragt.

enum BriefingCache {
    private static let key = "daily.briefing.last"

    static func load(matching fingerprint: String,
                     defaults: UserDefaults = .standard) -> Briefing? {
        guard let data = defaults.data(forKey: key),
              let briefing = try? JSONDecoder().decode(Briefing.self, from: data),
              briefing.fingerprint == fingerprint else { return nil }
        return briefing
    }

    static func save(_ briefing: Briefing, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(briefing) else { return }
        defaults.set(data, forKey: key)
    }
}

private extension DateFormatter {
    static let briefingDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE, d. MMMM"
        return f
    }()
}
