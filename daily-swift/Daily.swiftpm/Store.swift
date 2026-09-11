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
    @Published var routine: [RoutineRow]    = Store.demoRoutine
    @Published var doneEventIDs: Set<UUID>  = []
    @Published var briefingOpen = true
    @Published var showOutfit = true

    /// Minuten seit Mitternacht — für den „Jetzt“-Block.
    @Published var nowMinutes: Int = {
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute], from: Date())
        return (comps.hour ?? 10) * 60 + (comps.minute ?? 12)
    }()

    // Platzhalter bis zur Wetter-API — wird nicht gespeichert.
    @Published var weather: [WeatherDay] = Store.demoWeather

    let briefingText = "Schule fällt heute aus — ich habe den Vormittag als Fokusblock gesetzt und Kraft auf 11:15 gezogen. Zwei Lücken (13:00, 18:00) sind offen, dein Pool hat 4 passende Aufgaben."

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
        let item = DispatchWorkItem { DailyStorage.save(data) }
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

    // MARK: - Beispieldaten (nur beim allerersten Start)

    private static let demoEvents: [PlanEvent] = [
        PlanEvent(time: "09:00", end: "11:00", title: "Fokuszeit · Daily-App", meta: "jetzt · bis 11:00", cat: .focus, now: true),
        PlanEvent(time: "11:15", end: "12:00", title: "Sport · Kraft",          meta: "45 min · Gym",     cat: .sport),
        PlanEvent(time: "12:00", end: "12:30", title: "Mittagessen",            meta: "30 min",           cat: .meal),
        PlanEvent(time: "14:00", end: "16:00", title: "Schul-Block: Mathe + DE", meta: "2 h · Routine",   cat: .school),
        PlanEvent(time: "17:00", end: "18:00", title: "Walk",                   meta: "60 min",           cat: .sport),
        PlanEvent(time: "19:00", end: "20:00", title: "Chillen · Buch",         meta: "60 min",           cat: .chill),
    ]

    private static let demoFlexTodos: [TaskItem] = [
        TaskItem(title: "Steuer-Mail beantworten", meta: "erledigt · 8:42", done: true),
        TaskItem(title: "Mutter anrufen",          meta: "flexibel · heute"),
    ]

    private static let demoTasks: [TaskItem] = [
        TaskItem(title: "Geschenk Oma überlegen",       meta: "diese-woche · Geburtstag Mai", important: true),
        TaskItem(title: "Steuererklärung anfangen",     meta: "diese-woche · Sa · 3 h geplant", important: true),
        TaskItem(title: "T-Shirts kaufen",              meta: "flexibel · Voice · gestern 18:24"),
        TaskItem(title: "Brille reinigen",              meta: "flexibel"),
        TaskItem(title: "Pflanzen gießen",              meta: "heute · 2× pro Woche"),
        TaskItem(title: "Apple-Developer recherchieren", meta: "flexibel · 30 min"),
    ]

    private static let demoNotes: [Note] = [
        Note(title: "Ideen Daily-App", body: "Swipe-Navigation, Voice-Button unten mittig, KI plant Abweichungen. #app #ideen", date: "heute · 09:12", useCount: 12, tags: ["app", "ideen"]),
        Note(title: "Buch: Deep Work", body: "Konzentrierte Blöcke, keine Ablenkung, feste Zeiten. #deepwork", date: "gestern", useCount: 9, tags: ["deepwork"]),
        Note(title: "Routine-Profil", body: "Schule Mo–Fr 8–12, Sport Di+Do 17h, Schlaf 23h. #routine", date: "Mo", useCount: 4, tags: ["routine"]),
        Note(title: "Sprüche fürs Briefing", body: "Motivierend, kurz, kein Bla. #briefing", date: "letzte Woche", useCount: 2, archived: true, tags: ["briefing"]),
    ]

    private static let demoWeather: [WeatherDay] = [
        WeatherDay(label: "Heute", temp: 14, desc: "Wolkig", symbol: "cloud.sun.fill", outfit: "Jacke + Pullover, keine Mütze nötig"),
        WeatherDay(label: "Do", temp: 11, desc: "Regen nachmittags", symbol: "cloud.rain.fill", outfit: "Regenjacke + feste Schuhe", rainy: true),
        WeatherDay(label: "Fr", temp: 17, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt reicht"),
        WeatherDay(label: "Sa", temp: 16, desc: "Heiter", symbol: "cloud.sun.fill", outfit: "Leichte Jacke"),
        WeatherDay(label: "So", temp: 13, desc: "Bewölkt", symbol: "cloud.fill", outfit: "Pullover"),
        WeatherDay(label: "Mo", temp: 12, desc: "Schauer", symbol: "cloud.rain.fill", outfit: "Regenjacke", rainy: true),
        WeatherDay(label: "Di", temp: 18, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt + Sonnenbrille"),
    ]

    /// Demo-Woche wie im Design: Tag 2 (Mi) ist der ausgearbeitete Tagesband-Tag.
    private static let demoCalendarEvents: [CalEvent] = [
        CalEvent(day: 2, startMinutes: 7*60,      durationMinutes: 45,   title: "Morgenroutine",          cat: .chill),
        CalEvent(day: 2, startMinutes: 9*60,      durationMinutes: 120,  title: "Fokuszeit · Daily-App",  cat: .focus),
        CalEvent(day: 2, startMinutes: 11*60+15,  durationMinutes: 45,   title: "Sport · Kraft",          cat: .sport),
        CalEvent(day: 2, startMinutes: 12*60,     durationMinutes: 30,   title: "Mittagessen",            cat: .meal),
        CalEvent(day: 2, startMinutes: 14*60,     durationMinutes: 120,  title: "Schul-Block: Mathe + DE", cat: .school),
        CalEvent(day: 2, startMinutes: 17*60,     durationMinutes: 60,   title: "Walk",                   cat: .sport),
        CalEvent(day: 2, startMinutes: 19*60,     durationMinutes: 60,   title: "Chillen · Buch",         cat: .chill),
        CalEvent(day: 0, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 0, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 0, startMinutes: 17*60, durationMinutes: 60,   title: "Sport",    cat: .sport),
        CalEvent(day: 1, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 1, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 1, startMinutes: 17*60, durationMinutes: 60,   title: "Kraft",    cat: .sport),
        CalEvent(day: 3, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 3, startMinutes: 13*60, durationMinutes: 2*60, title: "Lernen",   cat: .focus),
        CalEvent(day: 3, startMinutes: 17*60, durationMinutes: 60,   title: "Kraft",    cat: .sport),
        CalEvent(day: 4, startMinutes: 8*60,  durationMinutes: 4*60, title: "Schule",   cat: .school),
        CalEvent(day: 4, startMinutes: 13*60, durationMinutes: 3*60, title: "Frei",     cat: .chill),
        CalEvent(day: 4, startMinutes: 16*60+30, durationMinutes: 60, title: "Einkauf", cat: .todo),
        CalEvent(day: 5, startMinutes: 10*60, durationMinutes: 2*60, title: "Brunch",   cat: .chill),
        CalEvent(day: 5, startMinutes: 13*60, durationMinutes: 3*60, title: "Steuer",   cat: .focus),
        CalEvent(day: 5, startMinutes: 18*60, durationMinutes: 2*60, title: "Freunde",  cat: .chill),
        CalEvent(day: 6, startMinutes: 11*60, durationMinutes: 2*60, title: "Chillen",  cat: .chill),
        CalEvent(day: 6, startMinutes: 14*60, durationMinutes: 2*60, title: "Woche planen", cat: .focus),
    ]

    private static let demoRoutine: [RoutineRow] = [
        RoutineRow(title: "Schule",     meta: "Mo–Fr · 08:00–12:00", cat: .school, on: true),
        RoutineRow(title: "Sport",      meta: "Di + Do · 17:00",     cat: .sport,  on: true),
        RoutineRow(title: "Fokusblock", meta: "Mo, Mi · 09:00 · 2 h", cat: .focus,  on: true),
        RoutineRow(title: "Schlaf",     meta: "täglich · 23:00",      cat: .chill,  on: true),
        RoutineRow(title: "Lernen abends", meta: "Mo–Do · 20:00 · 30 min", cat: .focus, on: false),
    ]

    private var lastDeletedTask: (task: TaskItem, index: Int)? = nil

    // MARK: - Tagesband

    /// 0 = Montag … 6 = Sonntag
    var todayWeekday: Int {
        let weekday = Calendar.current.component(.weekday, from: Date())
        return (weekday + 5) % 7
    }

    func eventsOn(_ day: Int) -> [CalEvent] {
        calendarEvents.filter { $0.day == day }.sorted { $0.startMinutes < $1.startMinutes }
    }

    func currentEvent(on day: Int) -> CalEvent? {
        eventsOn(day).first { nowMinutes >= $0.startMinutes && nowMinutes < $0.endMinutes }
    }

    func isEventDone(_ ev: CalEvent) -> Bool { doneEventIDs.contains(ev.id) }

    func toggleEventDone(_ ev: CalEvent) {
        if doneEventIDs.contains(ev.id) {
            doneEventIDs.remove(ev.id)
        } else {
            doneEventIDs.insert(ev.id)
        }
    }

    /// Baut Event- und Lücken-Zeilen wie im Design (`planItemsFor`).
    func planBand(for day: Int) -> [PlanBandItem] {
        let evs = eventsOn(day)
        var items: [PlanBandItem] = []
        var cursor: Int? = nil

        for ev in evs {
            if let c = cursor, ev.startMinutes - c >= 30 {
                let gap = PlanGap(day: day, startMinutes: c, lengthMinutes: ev.startMinutes - c)
                items.append(PlanBandItem(
                    kind: .gap(gap),
                    timeLabel: String(format: "%02d:%02d", gap.startMinutes / 60, gap.startMinutes % 60),
                    isNow: false,
                    dot: Color.white.opacity(0.2)
                ))
            }
            let isNow = day == todayWeekday
                && nowMinutes >= ev.startMinutes
                && nowMinutes < ev.endMinutes
            items.append(PlanBandItem(
                kind: .event(ev),
                timeLabel: ev.startLabel,
                isNow: isNow,
                dot: ev.cat.color
            ))
            cursor = max(cursor ?? 0, ev.endMinutes)
        }

        if let c = cursor, c < 22 * 60 {
            let gap = PlanGap(day: day, startMinutes: c, lengthMinutes: 22 * 60 - c)
            items.append(PlanBandItem(
                kind: .gap(gap),
                timeLabel: String(format: "%02d:%02d", gap.startMinutes / 60, gap.startMinutes % 60),
                isNow: false,
                dot: Color.white.opacity(0.2)
            ))
        }
        return items
    }

    /// Offene Aufgaben als Pool für Lücken / „einplanen“.
    var poolTasks: [TaskItem] {
        tasks.filter { !$0.done }.sorted { a, b in
            if a.important != b.important { return a.important }
            return false
        }
    }

    /// Setzt eine Aufgabe als Block in eine Lücke (oder die nächste freie).
    @discardableResult
    func planTask(_ task: TaskItem, into gap: PlanGap? = nil) -> Bool {
        let day = gap?.day ?? todayWeekday
        let start: Int
        let duration: Int
        if let gap {
            start = gap.startMinutes
            duration = min(60, max(30, gap.lengthMinutes))
        } else if let next = nextGap(on: day) {
            start = next.startMinutes
            duration = min(60, max(30, next.lengthMinutes))
        } else {
            return false
        }

        addCalendarEvent(CalEvent(
            day: day,
            startMinutes: start,
            durationMinutes: duration,
            title: task.title,
            cat: .todo
        ))
        // Aus dem Pool nehmen, sobald eingeplant.
        deleteTask(task)
        return true
    }

    func nextGap(on day: Int) -> PlanGap? {
        planBand(for: day).compactMap { item -> PlanGap? in
            if case .gap(let g) = item.kind { return g }
            return nil
        }.first
    }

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

    func filteredTasks(filter: TaskFilter) -> [TaskItem] {
        let base: [TaskItem]
        switch filter {
        case .alle:     base = tasks
        case .wichtig:  base = tasks.filter(\.important)
        case .heute:    base = tasks.filter { $0.meta.lowercased().contains("heute") }
        case .flexibel: base = tasks.filter { $0.meta.lowercased().contains("flexibel") }
        }
        return base.sorted { a, b in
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

enum TaskFilter: String, CaseIterable, Identifiable {
    case alle, wichtig, heute, flexibel
    var id: String { rawValue }
    var label: String {
        switch self {
        case .alle: return "Alle"
        case .wichtig: return "Wichtig"
        case .heute: return "Heute"
        case .flexibel: return "Flexibel"
        }
    }
}
