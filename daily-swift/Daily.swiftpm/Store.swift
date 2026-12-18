import SwiftUI

// MARK: - Store (lädt beim Start, speichert nach jeder Änderung)

final class Store: ObservableObject {

    // Jede Änderung an diesen Listen stößt das Speichern an. Beim Zuweisen
    // in init() greift didSet absichtlich nicht — sonst würde das frisch
    // Geladene sofort wieder zurückgeschrieben.
    @Published var events: [PlanEvent]      = [] { didSet { scheduleSave() } }
    @Published var flexTodos: [TaskItem]    = [] { didSet { scheduleSave() } }
    @Published var tasks: [TaskItem]        = [] { didSet { scheduleSave() } }
    @Published var notes: [Note]            = [] { didSet { scheduleSave() } }
    @Published var calendarEvents: [CalEvent] = [] { didSet { scheduleSave() } }

    // Platzhalter bis zur Wetter-API — wird nicht gespeichert.
    @Published var weather: [WeatherDay] = Store.demoWeather

    init() {
        if let saved = DailyStorage.load() {
            events         = saved.events
            flexTodos      = saved.flexTodos
            tasks          = saved.tasks
            notes          = saved.notes
            calendarEvents = saved.calendarEvents
        } else {
            // Erster Start: Beispieldaten, damit die App nicht leer wirkt.
            events         = Store.demoEvents
            flexTodos      = Store.demoFlexTodos
            tasks          = Store.demoTasks
            notes          = Store.demoNotes
            calendarEvents = Store.demoCalendarEvents
        }
        rescheduleNotifications()
    }

    // MARK: - Speichern

    private var saveWorkItem: DispatchWorkItem?

    private var snapshot: DailyData {
        DailyData(events: events, flexTodos: flexTodos, tasks: tasks,
                  notes: notes, calendarEvents: calendarEvents)
    }

    /// Sammelt Änderungen kurz auf, bevor geschrieben wird. Beim Ziehen eines
    /// Kalenderblocks feuert didSet sonst dutzendfach pro Sekunde.
    private func scheduleSave() {
        saveWorkItem?.cancel()
        let data = snapshot
        let item = DispatchWorkItem {
            DailyStorage.save(data)
            // Benachrichtigungen enthalten Termine und Aufgaben — mitziehen.
            DailyNotifications.reschedule(calendarEvents: data.calendarEvents,
                                          tasks: data.tasks, flexTodos: data.flexTodos)
        }
        saveWorkItem = item
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    /// Sofort schreiben — beim Verlassen der App, wo die halbe Sekunde
    /// Wartezeit die letzte Änderung kosten könnte.
    func saveNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        DailyStorage.save(snapshot)
    }

    /// Plant Morgenbriefing und Termin-Erinnerungen aus dem aktuellen Stand neu.
    func rescheduleNotifications() {
        DailyNotifications.reschedule(calendarEvents: calendarEvents,
                                      tasks: tasks, flexTodos: flexTodos)
    }

    // MARK: - Beispieldaten (nur beim allerersten Start)

    private static let demoEvents: [PlanEvent] = [
        PlanEvent(time: "09:00", end: "11:00", title: "Fokuszeit · Daily-App", meta: "jetzt · bis 11:00", cat: .focus, now: true),
        PlanEvent(time: "11:00", end: "11:45", title: "Sport · Kraft",          meta: "45 min · Gym",     cat: .sport),
        PlanEvent(time: "12:00", end: "12:30", title: "Mittagessen",            meta: "30 min",           cat: .meal),
        PlanEvent(time: "12:30", end: "13:00", title: "Chillen · Buch",         meta: "30 min · geplant", cat: .chill),
        PlanEvent(time: "13:00", end: "13:45", title: "T-Shirts kaufen",        meta: "Voice-To-Do",      cat: .todo),
        PlanEvent(time: "14:00", end: "16:00", title: "Schul-Block: Mathe + DE", meta: "2 h · Routine",   cat: .school),
    ]

    private static let demoFlexTodos: [TaskItem] = [
        TaskItem(title: "Steuer-Mail beantworten", meta: "erledigt · 8:42", done: true),
        TaskItem(title: "Mutter anrufen",          meta: "flexibel · heute"),
    ]

    private static let demoTasks: [TaskItem] = [
        TaskItem(title: "Geschenk Oma überlegen",       meta: "Birthday Mai", important: true),
        TaskItem(title: "Steuererklärung anfangen",     meta: "Sa · 3 h geplant", important: true),
        TaskItem(title: "T-Shirts kaufen",              meta: "Voice · gestern 18:24"),
        TaskItem(title: "Brille reinigen",              meta: "flexibel"),
        TaskItem(title: "Pflanzen gießen",              meta: "2× pro Woche"),
        TaskItem(title: "Apple-Developer recherchieren", meta: "flexibel · 30 min"),
    ]

    private static let demoNotes: [Note] = [
        Note(title: "Ideen Daily-App", body: "Swipe-Navigation, Voice-Button unten mittig, KI plant Abweichungen.", date: "heute · 09:12", useCount: 12, tags: ["app", "ideen"]),
        Note(title: "Buch-Notizen: Deep Work", body: "Konzentrierte Blöcke, keine Ablenkung, feste Zeiten.", date: "gestern", useCount: 9, tags: ["deepwork"]),
        Note(title: "Routine-Profil", body: "Schule Mo-Fr 8-12, Sport Di+Do 17h, Schlaf 23h.", date: "Mo", useCount: 4, tags: ["routine"]),
        Note(title: "Sprüche fürs Briefing", body: "Motivierend, kurz, kein Bla.", date: "letzte Woche", useCount: 2, tags: ["briefing"]),
    ]

    private static let demoWeather: [WeatherDay] = [
        WeatherDay(label: "Heute", temp: 14, desc: "Wolkig · leichter Wind", symbol: "cloud.sun.fill", outfit: "Jacke + Pullover, keine Mütze nötig"),
        WeatherDay(label: "Morgen", temp: 11, desc: "Regen am Nachmittag", symbol: "cloud.rain.fill", outfit: "Regenjacke + feste Schuhe", rainy: true),
        WeatherDay(label: "Fr", temp: 17, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt reicht"),
        WeatherDay(label: "Sa", temp: 16, desc: "Heiter", symbol: "cloud.sun.fill", outfit: "Leichte Jacke"),
        WeatherDay(label: "So", temp: 13, desc: "Bewölkt", symbol: "cloud.fill", outfit: "Pullover"),
        WeatherDay(label: "Mo", temp: 12, desc: "Schauer", symbol: "cloud.rain.fill", outfit: "Regenjacke", rainy: true),
        WeatherDay(label: "Di", temp: 18, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt + Sonnenbrille"),
    ]

    private static let demoCalendarEvents: [CalEvent] = [
        CalEvent(day: 0, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 0, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 0, startMinutes: 17*60, durationMinutes: 60,   title: "Sport",    cat: .sport),
        CalEvent(day: 1, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 1, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 1, startMinutes: 17*60, durationMinutes: 60,   title: "Kraft",    cat: .sport),
        CalEvent(day: 2, startMinutes: 9*60,  durationMinutes: 2*60, title: "Coding",   cat: .focus),
        CalEvent(day: 2, startMinutes: 12*60, durationMinutes: 60,   title: "Mittag",   cat: .meal),
        CalEvent(day: 2, startMinutes: 14*60, durationMinutes: 2*60, title: "Mathe+DE", cat: .school),
        CalEvent(day: 2, startMinutes: 17*60, durationMinutes: 60,   title: "Walk",     cat: .sport),
        CalEvent(day: 3, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 3, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 3, startMinutes: 17*60, durationMinutes: 60,   title: "Kraft",    cat: .sport),
        CalEvent(day: 4, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 4, startMinutes: 13*60, durationMinutes: 3*60, title: "Frei",     cat: .chill),
        CalEvent(day: 4, startMinutes: 16*60, durationMinutes: 60,   title: "Einkauf",  cat: .todo),
        CalEvent(day: 5, startMinutes: 10*60, durationMinutes: 2*60, title: "Brunch",   cat: .chill),
        CalEvent(day: 5, startMinutes: 13*60, durationMinutes: 3*60, title: "Steuer",   cat: .focus),
        CalEvent(day: 5, startMinutes: 18*60, durationMinutes: 2*60, title: "Freunde",  cat: .chill),
        CalEvent(day: 6, startMinutes: 11*60, durationMinutes: 2*60, title: "Chillen",  cat: .chill),
        CalEvent(day: 6, startMinutes: 14*60, durationMinutes: 2*60, title: "Planen",   cat: .focus),
    ]

    private var lastDeletedTask: (task: TaskItem, index: Int)? = nil

    // MARK: - Flex-To-Dos (Dashboard)

    func toggleFlex(_ t: TaskItem) {
        if let i = flexTodos.firstIndex(where: { $0.id == t.id }) { flexTodos[i].done.toggle() }
    }

    // MARK: - Aufgaben

    func toggleImportant(_ t: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i].important.toggle() }
    }
    func toggleTask(_ t: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i].done.toggle() }
    }
    func updateTask(_ updated: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
    }
    func deleteTask(_ t: TaskItem) { tasks.removeAll { $0.id == t.id } }
    func deleteTaskUndoable(_ t: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == t.id }) {
            lastDeletedTask = (tasks[i], i)
            tasks.remove(at: i)
        }
    }
    func undoDeleteTask() {
        guard let last = lastDeletedTask else { return }
        let idx = min(last.index, tasks.count)
        tasks.insert(last.task, at: idx)
        lastDeletedTask = nil
    }
    func clearUndo() { lastDeletedTask = nil }
    func addTask(_ title: String, important: Bool, when: String) {
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        tasks.insert(TaskItem(title: title, meta: when, important: important), at: 0)
    }

    // MARK: - Notizen

    func addNote(_ title: String, body: String) {
        let t = title.isEmpty ? "Neue Notiz" : title
        let tags = Note.extractTags(title: t, body: body)
        notes.insert(Note(title: t, body: body, date: "heute · jetzt", useCount: 1, lastViewed: Date(), tags: tags), at: 0)
    }
    func updateNote(_ updated: Note) {
        if let i = notes.firstIndex(where: { $0.id == updated.id }) {
            var n = updated
            n.tags = Note.extractTags(title: n.title, body: n.body)
            notes[i] = n
        }
    }
    func markViewed(_ n: Note) {
        if let i = notes.firstIndex(where: { $0.id == n.id }) {
            notes[i].lastViewed = Date()
            notes[i].useCount += 1
        }
    }
    func toggleArchive(_ n: Note) {
        if let i = notes.firstIndex(where: { $0.id == n.id }) { notes[i].archived.toggle() }
    }
    func deleteNote(_ n: Note) { notes.removeAll { $0.id == n.id } }

    // MARK: - Kalender

    func addCalendarEvent(_ event: CalEvent) {
        calendarEvents.append(event)
    }
    func updateCalendarEvent(_ updated: CalEvent) {
        if let i = calendarEvents.firstIndex(where: { $0.id == updated.id }) { calendarEvents[i] = updated }
    }
    func deleteCalendarEvent(_ e: CalEvent) { calendarEvents.removeAll { $0.id == e.id } }
    func moveEvent(_ e: CalEvent, toDay day: Int, startMinutes: Int) {
        guard let i = calendarEvents.firstIndex(where: { $0.id == e.id }) else { return }
        calendarEvents[i].day = max(0, min(6, day))
        calendarEvents[i].startMinutes = max(0, min(24*60 - calendarEvents[i].durationMinutes, startMinutes))
    }

    // MARK: - Abgeleitete Werte

    var sortedTasks: [TaskItem] {
        tasks.sorted { a, b in
            if a.important != b.important { return a.important }
            if a.done != b.done { return !a.done }
            return false
        }
    }

    var allTags: [String] {
        var seen: [String] = []
        for n in notes where !n.archived {
            for t in n.tags where !seen.contains(t) { seen.append(t) }
        }
        return seen.sorted()
    }
}
