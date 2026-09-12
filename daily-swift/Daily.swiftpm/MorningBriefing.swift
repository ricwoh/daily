import Foundation
import SwiftUI

#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Morgenbriefing v0 (Skript-First)
//
// Baut Fakten lokal aus Store + EventKit-Cache + Wetter-Platzhalter und
// formatiert daraus deutschen Template-Text. Kein API-Key, kein Cloud.
//
// Optional v1: Foundation Models formuliert die Bullet-Liste um — nur async,
// mit Template als Fallback. Nie im Capture-Hot-Path.

struct BriefingFacts {
    var greeting: String
    var weekdayLabel: String
    var storeEvents: [(time: String, title: String)]
    var systemEvents: [(time: String, title: String, calendar: String)]
    var openTasks: [String]
    var importantTasks: [String]
    var flexOpen: [String]
    var weatherLine: String?
    var nextGap: String?
    var calendarAccess: CalendarAccessState
}

enum MorningBriefing {

    /// Sammelt Fakten synchron aus bereits geladenen Daten. Kein Netz, kein Await.
    static func collectFacts(store: Store,
                             systemEvents: [SystemCalendarEvent] = EventKitBridge.todayEvents,
                             now: Date = Date()) -> BriefingFacts {
        let cal = Calendar.current
        let todayWeekday = (cal.component(.weekday, from: now) + 5) % 7 // 0=Mo
        let hour = cal.component(.hour, from: now)

        let greeting: String
        switch hour {
        case ..<11:  greeting = "Guten Morgen"
        case 11..<17: greeting = "Hallo"
        default:     greeting = "Guten Abend"
        }

        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = Locale(identifier: "de_DE")
        weekdayFormatter.dateFormat = "EEEE, d. MMMM"
        let weekdayLabel = weekdayFormatter.string(from: now)

        let dayEvents = store.calendarEvents
            .filter { $0.day == todayWeekday }
            .sorted { $0.startMinutes < $1.startMinutes }

        let storeEvents = dayEvents.map { ($0.startLabel, $0.title) }

        let system = systemEvents
            .sorted { $0.start < $1.start }
            .map { ($0.timeLabel, $0.title, $0.calendarTitle) }

        let open = store.tasks.filter { !$0.done }
        let important = open.filter(\.important).map(\.title)
        let openTitles = open.map(\.title)
        let flex = store.flexTodos.filter { !$0.done }.map(\.title)

        let weatherLine: String?
        if let today = store.weather.first {
            weatherLine = "\(today.temp)° · \(today.desc) · \(today.outfit)"
        } else {
            weatherLine = nil
        }

        let nextGap = findNextGap(in: dayEvents, now: now, calendar: cal)

        return BriefingFacts(
            greeting: greeting,
            weekdayLabel: weekdayLabel,
            storeEvents: storeEvents,
            systemEvents: system,
            openTasks: openTitles,
            importantTasks: important,
            flexOpen: flex,
            weatherLine: weatherLine,
            nextGap: nextGap,
            calendarAccess: EventKitBridge.currentAccess
        )
    }

    /// Deterministischer deutscher Fließtext aus den Fakten.
    static func renderTemplate(_ facts: BriefingFacts) -> String {
        var lines: [String] = []
        lines.append("\(facts.greeting).")
        lines.append("")
        lines.append(facts.weekdayLabel)

        let terminCount = facts.storeEvents.count + facts.systemEvents.count
        let taskCount = facts.openTasks.count
        let importantCount = facts.importantTasks.count

        var summary = "Heute: \(terminCount) Termin\(terminCount == 1 ? "" : "e"), \(taskCount) offene Aufgabe\(taskCount == 1 ? "" : "n")"
        if importantCount > 0 {
            summary += " (davon \(importantCount) wichtig)"
        }
        summary += "."
        lines.append(summary)

        if !facts.systemEvents.isEmpty {
            lines.append("")
            lines.append("Kalender (Gerät):")
            for e in facts.systemEvents.prefix(6) {
                lines.append("· \(e.time) \(e.title)")
            }
        } else if facts.calendarAccess == .denied || facts.calendarAccess == .restricted {
            lines.append("")
            lines.append("Systemkalender: kein Zugriff (in den Einstellungen erlauben).")
        }

        if !facts.storeEvents.isEmpty {
            lines.append("")
            lines.append("Tagesplan in Daily:")
            for e in facts.storeEvents.prefix(6) {
                lines.append("· \(e.time) \(e.title)")
            }
        } else if facts.systemEvents.isEmpty {
            lines.append("")
            lines.append("Keine Termine für heute hinterlegt.")
        }

        if !facts.importantTasks.isEmpty {
            lines.append("")
            lines.append("Wichtig:")
            for t in facts.importantTasks.prefix(5) {
                lines.append("· \(t)")
            }
        }

        let otherTasks = facts.openTasks.filter { !facts.importantTasks.contains($0) }
        if !otherTasks.isEmpty {
            lines.append("")
            lines.append("Offene Aufgaben:")
            for t in otherTasks.prefix(5) {
                lines.append("· \(t)")
            }
            if otherTasks.count > 5 {
                lines.append("· … und \(otherTasks.count - 5) weitere")
            }
        }

        if !facts.flexOpen.isEmpty {
            lines.append("")
            lines.append("Flexibel heute: \(facts.flexOpen.prefix(3).joined(separator: ", "))")
        }

        if let weather = facts.weatherLine {
            lines.append("")
            lines.append("Wetter: \(weather)")
        }

        if let gap = facts.nextGap {
            lines.append("")
            lines.append("Nächste freie Lücke: \(gap)")
        }

        lines.append("")
        lines.append("— Skript-Briefing · lokal, ohne Cloud")
        return lines.joined(separator: "\n")
    }

    /// Bullet-Liste für optionales Umformulieren (kleines Context-Fenster).
    static func bulletDigest(_ facts: BriefingFacts) -> String {
        var bullets: [String] = []
        bullets.append("Tag: \(facts.weekdayLabel)")
        for e in facts.systemEvents.prefix(5) {
            bullets.append("Termin \(e.time): \(e.title)")
        }
        for e in facts.storeEvents.prefix(5) {
            bullets.append("Daily \(e.time): \(e.title)")
        }
        for t in facts.importantTasks.prefix(4) {
            bullets.append("Wichtig: \(t)")
        }
        for t in facts.openTasks.filter({ !facts.importantTasks.contains($0) }).prefix(4) {
            bullets.append("Aufgabe: \(t)")
        }
        if let w = facts.weatherLine { bullets.append("Wetter: \(w)") }
        if let g = facts.nextGap { bullets.append("Lücke: \(g)") }
        return bullets.map { "• \($0)" }.joined(separator: "\n")
    }

    /// Optional: Foundation Models formuliert um. `nil` = Template behalten.
    static func rephrase(facts: BriefingFacts) async -> String? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), SmartCapture.isAvailable else { return nil }
        let digest = bulletDigest(facts)
        guard !digest.isEmpty else { return nil }

        do {
            let session = LanguageModelSession()
            let prompt = """
            Formuliere ein kurzes Morgenbriefing auf Deutsch (5–8 Sätze, freundlich, knapp).
            Nutze nur diese Fakten, erfinde nichts:

            \(digest)

            Keine Markdown-Überschriften, kein Einleitungssatz wie „Hier ist dein Briefing“.
            """
            let result = try await session.respond(to: prompt)
            let text = result.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        } catch {
            print("Daily: Briefing-Umformulierung fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    // MARK: - Lücken

    private static func findNextGap(in events: [CalEvent],
                                   now: Date,
                                   calendar: Calendar) -> String? {
        let dayStart = 8 * 60
        let dayEnd = 20 * 60
        let nowMinutes: Int = {
            if calendar.isDateInToday(now) {
                return calendar.component(.hour, from: now) * 60
                    + calendar.component(.minute, from: now)
            }
            return dayStart
        }()

        var cursor = max(dayStart, nowMinutes)
        let sorted = events.sorted { $0.startMinutes < $1.startMinutes }

        for ev in sorted {
            if ev.endMinutes <= cursor { continue }
            if ev.startMinutes > cursor + 45 {
                return "\(label(cursor))–\(label(ev.startMinutes))"
            }
            cursor = max(cursor, ev.endMinutes)
        }
        if cursor + 45 <= dayEnd {
            return "\(label(cursor))–\(label(dayEnd))"
        }
        return nil
    }

    private static func label(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

// MARK: - Controller (UI-State, nie Capture blockieren)

@MainActor
final class MorningBriefingController: ObservableObject {
    @Published private(set) var text: String = ""
    @Published private(set) var isLoadingCalendar = false
    @Published private(set) var isRefining = false
    @Published private(set) var usedAppleIntelligence = false
    @Published private(set) var calendarAccess: CalendarAccessState = .unknown

    private var refineTask: Task<Void, Never>?
    private var calendarTask: Task<Void, Never>?

    /// Sofort Template aus Store + Cache, dann async Kalender + optionale Prosa.
    func refresh(store: Store, now: Date = Date()) {
        applyTemplate(store: store, now: now)
        scheduleCalendarRefresh(store: store, now: now)
        scheduleRefine(store: store, now: now)
    }

    func cancel() {
        refineTask?.cancel()
        calendarTask?.cancel()
        refineTask = nil
        calendarTask = nil
    }

    private func applyTemplate(store: Store, now: Date) {
        let facts = MorningBriefing.collectFacts(store: store, now: now)
        text = MorningBriefing.renderTemplate(facts)
        calendarAccess = facts.calendarAccess
        usedAppleIntelligence = false
    }

    private func scheduleCalendarRefresh(store: Store, now: Date) {
        calendarTask?.cancel()
        isLoadingCalendar = true
        calendarTask = Task { [weak self] in
            _ = await EventKitBridge.refreshToday(now: now)
            guard let self, !Task.isCancelled else { return }
            self.isLoadingCalendar = false
            self.applyTemplate(store: store, now: now)
            self.scheduleRefine(store: store, now: now)
        }
    }

    private func scheduleRefine(store: Store, now: Date) {
        refineTask?.cancel()
        guard SmartCapture.isAvailable else { return }
        isRefining = true
        refineTask = Task { [weak self] in
            // Kurze Pause, damit Template sofort sichtbar bleibt.
            try? await Task.sleep(nanoseconds: 200_000_000)
            if Task.isCancelled { return }
            let facts = MorningBriefing.collectFacts(store: store, now: now)
            let polished = await MorningBriefing.rephrase(facts: facts)
            guard let self, !Task.isCancelled else { return }
            self.isRefining = false
            if let polished {
                self.text = polished + "\n\n— umformuliert on-device · Fakten aus lokalem Skript"
                self.usedAppleIntelligence = true
            }
        }
    }
}

// MARK: - UI-Karte (Heute-Screen)

struct MorningBriefingCard: View {
    @ObservedObject var briefing: MorningBriefingController
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("MORGENBRIEFING")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.text2)
                Spacer()
                if briefing.isLoadingCalendar || briefing.isRefining {
                    ProgressView()
                        .scaleEffect(0.7)
                }
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Briefing aktualisieren")
            }

            Text(briefing.text)
                .font(.system(size: 14.5))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

            HStack(spacing: 6) {
                Image(systemName: briefing.usedAppleIntelligence ? "sparkles" : "doc.text")
                    .font(.system(size: 11))
                Text(footerLabel)
                    .font(.system(size: 11.5))
            }
            .foregroundColor(.text2)
        }
        .padding(14)
        .background(Color.bgElev)
        .cornerRadius(12)
    }

    private var footerLabel: String {
        if briefing.usedAppleIntelligence {
            return "Apple Intelligence · Fallback war Template"
        }
        switch briefing.calendarAccess {
        case .authorized:
            return "Skript · Store + EventKit · Wetter-Platzhalter"
        case .denied, .restricted:
            return "Skript · nur Daily-Store (Kalender-Zugriff fehlt)"
        default:
            return "Skript · lokal, ohne Cloud"
        }
    }
}
