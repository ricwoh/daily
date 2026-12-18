import SwiftUI
import UserNotifications
import UIKit

// MARK: - Lokale Benachrichtigungen (Morgenbriefing + Termin-Erinnerungen)
//
// Alles läuft auf dem Gerät über UNUserNotificationCenter. Kein Server, kein
// Apple-Push-Dienst — deshalb funktioniert das auch mit der kostenlosen
// Apple ID und in Swift Playgrounds.
//
// Die Kalendertermine haben (noch) kein echtes Datum, sondern nur einen
// Wochentag (`day`: 0 = Mo … 6 = So). Die App zeigt sie deshalb jede Woche
// wieder an — und die Erinnerungen wiederholen sich genauso wöchentlich.
//
// Geplant wird bei jeder Änderung neu (gebündelt mit dem Speichern im Store),
// beim Öffnen der App und wenn sich eine Einstellung ändert.

enum NotificationSettings {
    static let briefingEnabledKey  = "notif.briefing.enabled"
    static let briefingMinutesKey  = "notif.briefing.minutes"
    static let remindersEnabledKey = "notif.reminders.enabled"
    static let leadMinutesKey      = "notif.reminders.lead"

    static let defaultBriefingMinutes = 7 * 60
    static let defaultLeadMinutes = 10
    static let leadOptions = [0, 5, 10, 15, 30, 60]

    private static var defaults: UserDefaults { .standard }

    static var briefingEnabled: Bool { defaults.bool(forKey: briefingEnabledKey) }
    static var remindersEnabled: Bool { defaults.bool(forKey: remindersEnabledKey) }
    static var briefingMinutes: Int {
        defaults.object(forKey: briefingMinutesKey) as? Int ?? defaultBriefingMinutes
    }
    static var leadMinutes: Int {
        defaults.object(forKey: leadMinutesKey) as? Int ?? defaultLeadMinutes
    }
}

enum DailyNotifications {

    /// iOS behält höchstens 64 geplante Benachrichtigungen pro App.
    private static let systemLimit = 64
    private static let idPrefix = "daily."

    private static var center: UNUserNotificationCenter { .current() }

    // MARK: Berechtigung

    /// Fragt beim ersten Mal nach, danach liefert iOS die gespeicherte Antwort.
    static func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    // MARK: Planen

    /// Verwirft alle geplanten Benachrichtigungen und legt sie aus dem
    /// aktuellen Stand neu an. Darf von jedem Thread aus laufen.
    static func reschedule(calendarEvents: [CalEvent], tasks: [TaskItem], flexTodos: [TaskItem]) {
        let briefingOn  = NotificationSettings.briefingEnabled
        let remindersOn = NotificationSettings.remindersEnabled
        let briefingMinutes = NotificationSettings.briefingMinutes
        let lead = NotificationSettings.leadMinutes

        // Daily plant nur eigene Benachrichtigungen, also darf alles weg.
        Self.center.removeAllPendingNotificationRequests()
        guard briefingOn || remindersOn else { return }

        Self.center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized
               || settings.authorizationStatus == .provisional else { return }

            var requests: [UNNotificationRequest] = []
            if briefingOn {
                requests += Self.briefingRequests(at: briefingMinutes, events: calendarEvents,
                                                  tasks: tasks, flexTodos: flexTodos)
            }
            if remindersOn {
                let room = Self.systemLimit - requests.count
                requests += Self.reminderRequests(events: calendarEvents, lead: lead, limit: room)
            }
            for r in requests { Self.center.add(r) }
        }
    }

    // MARK: Morgenbriefing

    /// Ein Briefing pro Wochentag, jedes wöchentlich wiederholt. So steht in
    /// der Benachrichtigung am Montag der Montagsplan, ohne dass die App
    /// morgens laufen muss.
    private static func briefingRequests(at minutes: Int, events: [CalEvent],
                                         tasks: [TaskItem], flexTodos: [TaskItem]) -> [UNNotificationRequest] {
        let important = tasks.filter { $0.important && !$0.done }
        let flexOpen  = flexTodos.filter { !$0.done }

        return (0..<7).map { day in
            let content = UNMutableNotificationContent()
            content.title = "Guten Morgen"
            content.body = briefingText(dayEvents: events.filter { $0.day == day },
                                        important: important, flexOpen: flexOpen)
            content.sound = .default

            var when = DateComponents()
            when.weekday = appleWeekday(day)
            when.hour = minutes / 60
            when.minute = minutes % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            return UNNotificationRequest(identifier: "\(idPrefix)briefing.\(day)",
                                         content: content, trigger: trigger)
        }
    }

    static func briefingText(dayEvents: [CalEvent], important: [TaskItem], flexOpen: [TaskItem]) -> String {
        var lines: [String] = []

        let sorted = dayEvents.sorted { $0.startMinutes < $1.startMinutes }
        if sorted.isEmpty {
            lines.append("Heute keine Termine.")
        } else {
            let shown = sorted.prefix(4).map { "\($0.startLabel) \($0.title)" }
            let more = sorted.count > 4 ? " und \(sorted.count - 4) weitere" : ""
            let word = sorted.count == 1 ? "Termin" : "Termine"
            lines.append("\(sorted.count) \(word): " + shown.joined(separator: ", ") + more + ".")
        }

        if !important.isEmpty {
            let names = important.prefix(2).map(\.title).joined(separator: ", ")
            let more = important.count > 2 ? " (+\(important.count - 2))" : ""
            lines.append("Wichtig: \(names)\(more).")
        }
        if !flexOpen.isEmpty {
            lines.append("Flexibel: \(flexOpen.count) offen.")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Termin-Erinnerungen

    private static func reminderRequests(events: [CalEvent], lead: Int, limit: Int) -> [UNNotificationRequest] {
        guard limit > 0 else { return [] }
        let minutesPerWeek = 7 * 24 * 60

        // Zeitpunkt der Erinnerung innerhalb der Woche (Mo 00:00 = 0). Fällt er
        // vor Mitternacht, rutscht er auf den Vortag, bei Mo auf So.
        func fireMinute(_ e: CalEvent) -> Int {
            let raw = e.day * 24 * 60 + e.startMinutes - lead
            return (raw % minutesPerWeek + minutesPerWeek) % minutesPerWeek
        }

        // Passen nicht alle unter das Limit, bekommen die nächsten den Vorzug.
        let now = currentWeekMinute()
        let ordered = events.sorted {
            distance(from: now, to: fireMinute($0), week: minutesPerWeek)
                < distance(from: now, to: fireMinute($1), week: minutesPerWeek)
        }

        return ordered.prefix(limit).map { e in
            let fire = fireMinute(e)
            let content = UNMutableNotificationContent()
            content.title = e.title
            content.body = lead == 0
                ? "Jetzt · \(e.startLabel)–\(e.endLabel)"
                : "In \(leadLabel(lead)) · \(e.startLabel)–\(e.endLabel)"
            content.sound = .default

            var when = DateComponents()
            when.weekday = appleWeekday(fire / (24 * 60))
            when.hour = (fire % (24 * 60)) / 60
            when.minute = fire % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            return UNNotificationRequest(identifier: "\(idPrefix)event.\(e.id.uuidString)",
                                         content: content, trigger: trigger)
        }
    }

    static func leadLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0:  return "zum Beginn"
        case 60: return "1 Std."
        default: return "\(minutes) Min."
        }
    }

    // MARK: Hilfen

    /// Daily zählt Mo = 0 … So = 6, Apple So = 1 … Sa = 7.
    private static func appleWeekday(_ day: Int) -> Int { (day + 1) % 7 + 1 }

    private static func currentWeekMinute() -> Int {
        let cal = Calendar.current
        let now = Date()
        let day = (cal.component(.weekday, from: now) + 5) % 7
        return day * 24 * 60 + cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
    }

    private static func distance(from a: Int, to b: Int, week: Int) -> Int {
        ((b - a) % week + week) % week
    }
}

// MARK: - Anzeige, während die App offen ist

/// Ohne Delegate zeigt iOS nichts an, solange die App im Vordergrund ist.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func install() { UNUserNotificationCenter.current().delegate = self }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

// MARK: - Einstellungen

struct NotificationSettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @AppStorage(NotificationSettings.briefingEnabledKey)  private var briefingEnabled = false
    @AppStorage(NotificationSettings.briefingMinutesKey)  private var briefingMinutes = NotificationSettings.defaultBriefingMinutes
    @AppStorage(NotificationSettings.remindersEnabledKey) private var remindersEnabled = false
    @AppStorage(NotificationSettings.leadMinutesKey)      private var leadMinutes = NotificationSettings.defaultLeadMinutes

    @State private var status: UNAuthorizationStatus = .notDetermined

    private var briefingTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: briefingMinutes / 60,
                                      minute: briefingMinutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                briefingMinutes = (c.hour ?? 7) * 60 + (c.minute ?? 0)
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if status == .denied {
                    Section {
                        Text("Benachrichtigungen sind in den iOS-Einstellungen ausgeschaltet. Ohne Erlaubnis kann Daily nichts anzeigen.")
                            .font(.system(size: 14))
                        Button("iOS-Einstellungen öffnen") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }

                Section {
                    Toggle("Morgenbriefing", isOn: $briefingEnabled)
                    if briefingEnabled {
                        DatePicker("Uhrzeit", selection: briefingTime, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text("Jeden Morgen eine Übersicht: Termine des Tages, wichtige Aufgaben, offene flexible To-Dos.")
                }

                Section {
                    Toggle("Vor Terminen erinnern", isOn: $remindersEnabled)
                    if remindersEnabled {
                        Picker("Vorlauf", selection: $leadMinutes) {
                            ForEach(NotificationSettings.leadOptions, id: \.self) { m in
                                Text(m == 0 ? "Zum Beginn" : DailyNotifications.leadLabel(m) + " vorher").tag(m)
                            }
                        }
                    }
                } footer: {
                    Text("Gilt für die Termine im Kalender. Sie wiederholen sich wöchentlich, die Erinnerungen auch.")
                }
            }
            .navigationTitle("Benachrichtigungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .task { status = await DailyNotifications.authorizationStatus() }
            .onChange(of: briefingEnabled)  { _, on in settingChanged(turnedOn: on) }
            .onChange(of: remindersEnabled) { _, on in settingChanged(turnedOn: on) }
            .onChange(of: briefingMinutes)  { _, _ in store.rescheduleNotifications() }
            .onChange(of: leadMinutes)      { _, _ in store.rescheduleNotifications() }
        }
        .preferredColorScheme(.dark)
    }

    /// Beim ersten Einschalten fragt iOS nach der Erlaubnis.
    private func settingChanged(turnedOn: Bool) {
        Task {
            if turnedOn { _ = await DailyNotifications.requestAuthorization() }
            status = await DailyNotifications.authorizationStatus()
            store.rescheduleNotifications()
        }
    }
}
