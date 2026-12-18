import SwiftUI
import EventKit

// =====================================================================
// Lesezugriff auf Apple-Kalender und Apple-Erinnerungen (EventKit).
//
// Bewusst getrennt vom Store: diese Daten gehören den Apple-Apps, werden
// bei jedem Öffnen frisch gelesen und nie in Dailys JSON gespeichert.
// Daily schreibt nichts zurück — nur lesen.
// =====================================================================

/// Ein Termin aus dem Apple-Kalender, auf das reduziert, was Daily anzeigt.
struct SystemEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let calendarTitle: String
    let color: Color
    let location: String?
}

/// Eine Erinnerung aus Apple-Erinnerungen, die heute fällig (oder überfällig) ist.
struct SystemReminder: Identifiable {
    let id: String
    let title: String
    let due: Date?
    let hasTime: Bool
    let isOverdue: Bool
    let listTitle: String
    let color: Color
}

/// Zustand einer Berechtigung, so wie Daily ihn braucht.
enum AccessState {
    case notAsked      // Noch nie gefragt — Knopf zum Verbinden zeigen
    case granted       // Voller Lesezugriff
    case denied        // Abgelehnt, eingeschränkt oder nur Schreibzugriff

    init(_ status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .fullAccess:    self = .granted
        default:             self = .denied   // .denied, .restricted, .writeOnly
        }
    }
}

@MainActor
final class SystemCalendar: ObservableObject {

    @Published private(set) var eventAccess    = AccessState(EKEventStore.authorizationStatus(for: .event))
    @Published private(set) var reminderAccess = AccessState(EKEventStore.authorizationStatus(for: .reminder))
    @Published private(set) var todayEvents: [SystemEvent] = []
    @Published private(set) var todayReminders: [SystemReminder] = []
    /// Fehlermeldung, falls iOS die Abfrage gar nicht erst zeigt.
    @Published private(set) var requestError: String?

    private let store = EKEventStore()
    private var changeObserver: NSObjectProtocol?

    init() {
        // Änderungen in Kalender/Erinnerungen (auch aus anderen Apps) sofort übernehmen.
        changeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.reload() }
        }
    }

    deinit {
        if let changeObserver { NotificationCenter.default.removeObserver(changeObserver) }
    }

    /// Mindestens eine der beiden Berechtigungen wurde noch nie abgefragt.
    var needsPermission: Bool { eventAccess == .notAsked || reminderAccess == .notAsked }

    /// Mindestens eine der beiden Berechtigungen wurde verweigert.
    var anyDenied: Bool { eventAccess == .denied || reminderAccess == .denied }

    // MARK: - Berechtigung

    /// Zeigt die Systemabfragen für Kalender und Erinnerungen (nur die, die noch offen sind).
    func requestAccess() async {
        requestError = nil
        do {
            if eventAccess == .notAsked {
                _ = try await store.requestFullAccessToEvents()
            }
            if reminderAccess == .notAsked {
                _ = try await store.requestFullAccessToReminders()
            }
        } catch {
            // Typischer Fall: der Berechtigungstext fehlt in den App-Einstellungen.
            requestError = error.localizedDescription
        }
        await reload()
    }

    private func refreshStatus() {
        eventAccess    = AccessState(EKEventStore.authorizationStatus(for: .event))
        reminderAccess = AccessState(EKEventStore.authorizationStatus(for: .reminder))
    }

    // MARK: - Laden

    /// Liest die heutigen Termine und Erinnerungen neu ein. Ruft man beim
    /// Start, beim Zurückkehren in die App und bei Änderungen im System auf.
    func reload() async {
        refreshStatus()
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: Date())
        guard let endOfDay = cal.date(byAdding: .day, value: 1, to: startOfDay) else { return }

        todayEvents = eventAccess == .granted
            ? loadEvents(from: startOfDay, to: endOfDay)
            : []
        todayReminders = reminderAccess == .granted
            ? await loadReminders(startOfDay: startOfDay, endOfDay: endOfDay)
            : []
    }

    private func loadEvents(from start: Date, to end: Date) -> [SystemEvent] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate)
            .map { ev in
                SystemEvent(
                    id: ev.eventIdentifier ?? UUID().uuidString,
                    title: ev.title?.isEmpty == false ? ev.title! : "Ohne Titel",
                    start: ev.startDate,
                    end: ev.endDate,
                    isAllDay: ev.isAllDay,
                    calendarTitle: ev.calendar?.title ?? "",
                    color: ev.calendar.map { Color(cgColor: $0.cgColor) } ?? .accent,
                    location: ev.location?.isEmpty == false ? ev.location : nil
                )
            }
            .sorted { a, b in
                if a.isAllDay != b.isAllDay { return a.isAllDay }   // Ganztägiges zuerst
                return a.start < b.start
            }
    }

    /// Offene Erinnerungen, die bis heute Abend fällig sind — also auch
    /// überfällige von gestern. Erinnerungen ohne Datum bleiben draußen.
    private func loadReminders(startOfDay: Date, endOfDay: Date) async -> [SystemReminder] {
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: endOfDay, calendars: nil)
        let cal = Calendar.current

        // fetchReminders liefert auf einem Hintergrund-Thread. Darum wird dort
        // schon in einfache Structs übersetzt, statt EKReminder herumzureichen.
        let items: [SystemReminder] = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let mapped = (reminders ?? []).map { r -> SystemReminder in
                    let comps = r.dueDateComponents
                    let due = comps.flatMap { cal.date(from: $0) }
                    let hasTime = comps?.hour != nil
                    return SystemReminder(
                        id: r.calendarItemIdentifier,
                        title: r.title?.isEmpty == false ? r.title! : "Ohne Titel",
                        due: due,
                        hasTime: hasTime,
                        isOverdue: due.map { $0 < startOfDay } ?? false,
                        listTitle: r.calendar?.title ?? "",
                        color: r.calendar.map { Color(cgColor: $0.cgColor) } ?? .accent
                    )
                }
                continuation.resume(returning: mapped)
            }
        }

        return items.filter { $0.due != nil }.sorted { a, b in
            if a.isOverdue != b.isOverdue { return a.isOverdue }    // Überfälliges zuerst
            if a.hasTime != b.hasTime { return a.hasTime }          // dann mit Uhrzeit
            return (a.due ?? .distantFuture) < (b.due ?? .distantFuture)
        }
    }
}
