import Foundation
import EventKit

// MARK: - Systemkalender (EventKit, nur Lesen)
//
// Liefert Termine für das Morgenbriefing. Läuft asynchron und speichert ein
// kurzes Cache — der Capture-Hot-Path fragt hier nie nach.

enum CalendarAccessState: Equatable {
    case unknown
    case authorized
    case denied
    case restricted
}

struct SystemCalendarEvent: Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var calendarTitle: String

    var timeLabel: String {
        Self.time.string(from: start)
    }

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "HH:mm"
        return f
    }()
}

enum EventKitBridge {
    private static let store = EKEventStore()
    private static let cacheLock = NSLock()
    private static var cached: [SystemCalendarEvent] = []
    private static var accessState: CalendarAccessState = .unknown

    /// Sofort verfügbares Cache — darf leer sein, blockiert nie.
    static var todayEvents: [SystemCalendarEvent] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cached
    }

    static var currentAccess: CalendarAccessState {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return accessState
    }

    /// Fragt Berechtigung und lädt heutige Termine. Immer async aufrufen.
    @discardableResult
    static func refreshToday(now: Date = Date()) async -> [SystemCalendarEvent] {
        let granted = await requestAccessIfNeeded()
        guard granted else {
            setAccess(.denied)
            setCache([])
            return []
        }
        setAccess(.authorized)

        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else {
            setCache([])
            return []
        }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }
            .map { ek in
                SystemCalendarEvent(
                    id: ek.calendarItemIdentifier,
                    title: ek.title ?? "(ohne Titel)",
                    start: ek.startDate,
                    end: ek.endDate,
                    calendarTitle: ek.calendar.title
                )
            }

        setCache(events)
        return events
    }

    // MARK: - Intern

    private static func requestAccessIfNeeded() async -> Bool {
        let status = EKEventStore.authorizationStatus(for: .event)

        if #available(iOS 17.0, *) {
            switch status {
            case .fullAccess:
                return true
            case .denied:
                setAccess(.denied)
                return false
            case .restricted:
                setAccess(.restricted)
                return false
            case .writeOnly, .notDetermined:
                break
            @unknown default:
                break
            }
            return await withCheckedContinuation { cont in
                store.requestFullAccessToEvents { granted, _ in
                    cont.resume(returning: granted)
                }
            }
        } else {
            switch status {
            case .authorized:
                return true
            case .denied:
                setAccess(.denied)
                return false
            case .restricted:
                setAccess(.restricted)
                return false
            case .notDetermined:
                break
            @unknown default:
                break
            }
            return await withCheckedContinuation { cont in
                store.requestAccess(to: .event) { granted, _ in
                    cont.resume(returning: granted)
                }
            }
        }
    }

    private static func setCache(_ events: [SystemCalendarEvent]) {
        cacheLock.lock()
        cached = events
        cacheLock.unlock()
    }

    private static func setAccess(_ state: CalendarAccessState) {
        cacheLock.lock()
        accessState = state
        cacheLock.unlock()
    }
}
