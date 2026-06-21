import SwiftUI

// =====================================================================
// Daily – iPad-Prototyp für Swift Playgrounds
// Single-File, in-memory. Zum Reinkopieren in ein "App"-Playground.
// iPad-Layout: Seitenleiste + Detail · Heute zweispaltig · Notizen als Raster
// UI-Referenz: daily-mockup/index.html
// =====================================================================

// MARK: - Theme (Farben aus dem Mockup)

extension Color {
    static let bg         = Color(red: 0,     green: 0,     blue: 0)        // #000000
    static let bgElev     = Color(red: 0.110, green: 0.110, blue: 0.118)    // #1c1c1e
    static let bgElev2    = Color(red: 0.173, green: 0.173, blue: 0.180)    // #2c2c2e
    static let accent     = Color(red: 1.0,   green: 0.624, blue: 0.039)    // #ff9f0a
    static let accentSoft = Color(red: 1.0,   green: 0.624, blue: 0.039).opacity(0.16)
    static let redA       = Color(red: 1.0,   green: 0.271, blue: 0.227)    // #ff453a
    static let text2      = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.60)
    static let text3      = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.30)

    static let dotFocus  = Color(red: 1.0,   green: 0.624, blue: 0.039)
    static let dotSport  = Color(red: 0.188, green: 0.820, blue: 0.345)
    static let dotChill  = Color(red: 0.392, green: 0.824, blue: 1.0)
    static let dotSchool = Color(red: 0.749, green: 0.353, blue: 0.949)
    static let dotTodo   = Color(red: 1.0,   green: 0.271, blue: 0.227)
    static let dotMeal   = Color(red: 1.0,   green: 0.839, blue: 0.039)
}

enum Category: String, CaseIterable, Identifiable {
    case focus, sport, chill, school, todo, meal
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .focus:  return .dotFocus
        case .sport:  return .dotSport
        case .chill:  return .dotChill
        case .school: return .dotSchool
        case .todo:   return .dotTodo
        case .meal:   return .dotMeal
        }
    }
    var label: String {
        switch self {
        case .focus:  return "Fokus"
        case .sport:  return "Sport"
        case .chill:  return "Chill"
        case .school: return "Schule"
        case .todo:   return "To-Do"
        case .meal:   return "Essen"
        }
    }
}

// MARK: - Models

struct PlanEvent: Identifiable {
    let id = UUID()
    var time: String
    var end: String
    var title: String
    var meta: String
    var cat: Category
    var now: Bool = false
}

struct TaskItem: Identifiable {
    let id = UUID()
    var title: String
    var meta: String
    var done: Bool = false
    var important: Bool = false
}

struct Note: Identifiable {
    let id = UUID()
    var title: String
    var body: String
    var date: String
    var useCount: Int = 1
    var archived: Bool = false
}

struct WeatherDay: Identifiable {
    let id = UUID()
    var label: String
    var temp: Int
    var desc: String
    var symbol: String
    var outfit: String
    var rainy: Bool = false
}

// MARK: - Store (in-memory)

final class Store: ObservableObject {
    @Published var events: [PlanEvent] = [
        PlanEvent(time: "09:00", end: "11:00", title: "Fokuszeit · Daily-App", meta: "jetzt · bis 11:00", cat: .focus, now: true),
        PlanEvent(time: "11:00", end: "11:45", title: "Sport · Kraft",          meta: "45 min · Gym",     cat: .sport),
        PlanEvent(time: "12:00", end: "12:30", title: "Mittagessen",            meta: "30 min",           cat: .meal),
        PlanEvent(time: "12:30", end: "13:00", title: "Chillen · Buch",         meta: "30 min · geplant", cat: .chill),
        PlanEvent(time: "13:00", end: "13:45", title: "T-Shirts kaufen",        meta: "Voice-To-Do",      cat: .todo),
        PlanEvent(time: "14:00", end: "16:00", title: "Schul-Block: Mathe + DE", meta: "2 h · Routine",   cat: .school),
    ]

    @Published var flexTodos: [TaskItem] = [
        TaskItem(title: "Steuer-Mail beantworten", meta: "erledigt · 8:42", done: true),
        TaskItem(title: "Mutter anrufen",          meta: "flexibel · heute"),
    ]

    @Published var tasks: [TaskItem] = [
        TaskItem(title: "Geschenk Oma überlegen",       meta: "Birthday Mai", important: true),
        TaskItem(title: "Steuererklärung anfangen",     meta: "Sa · 3 h geplant", important: true),
        TaskItem(title: "T-Shirts kaufen",              meta: "Voice · gestern 18:24"),
        TaskItem(title: "Brille reinigen",              meta: "flexibel"),
        TaskItem(title: "Pflanzen gießen",              meta: "2× pro Woche"),
        TaskItem(title: "Apple-Developer recherchieren", meta: "flexibel · 30 min"),
    ]

    @Published var notes: [Note] = [
        Note(title: "Ideen Daily-App", body: "Swipe-Navigation, Voice-Button unten mittig, KI plant Abweichungen.", date: "heute · 09:12", useCount: 12),
        Note(title: "Buch-Notizen: Deep Work", body: "Konzentrierte Blöcke, keine Ablenkung, feste Zeiten.", date: "gestern", useCount: 9),
        Note(title: "Routine-Profil", body: "Schule Mo-Fr 8-12, Sport Di+Do 17h, Schlaf 23h.", date: "Mo", useCount: 4),
        Note(title: "Sprüche fürs Briefing", body: "Motivierend, kurz, kein Bla.", date: "letzte Woche", useCount: 2),
    ]

    @Published var weather: [WeatherDay] = [
        WeatherDay(label: "Heute", temp: 14, desc: "Wolkig · leichter Wind", symbol: "cloud.sun.fill", outfit: "Jacke + Pullover, keine Mütze nötig"),
        WeatherDay(label: "Morgen", temp: 11, desc: "Regen am Nachmittag", symbol: "cloud.rain.fill", outfit: "Regenjacke + feste Schuhe", rainy: true),
        WeatherDay(label: "Fr", temp: 17, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt reicht"),
        WeatherDay(label: "Sa", temp: 16, desc: "Heiter", symbol: "cloud.sun.fill", outfit: "Leichte Jacke"),
        WeatherDay(label: "So", temp: 13, desc: "Bewölkt", symbol: "cloud.fill", outfit: "Pullover"),
        WeatherDay(label: "Mo", temp: 12, desc: "Schauer", symbol: "cloud.rain.fill", outfit: "Regenjacke", rainy: true),
        WeatherDay(label: "Di", temp: 18, desc: "Sonnig", symbol: "sun.max.fill", outfit: "T-Shirt + Sonnenbrille"),
    ]

    func toggleFlex(_ t: TaskItem) {
        if let i = flexTodos.firstIndex(where: { $0.id == t.id }) { flexTodos[i].done.toggle() }
    }
    func toggleImportant(_ t: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i].important.toggle() }
    }
    func deleteTask(_ t: TaskItem) { tasks.removeAll { $0.id == t.id } }
    func addTask(_ title: String, important: Bool, when: String) {
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        tasks.insert(TaskItem(title: title, meta: when, important: important), at: 0)
    }
    func addNote(_ title: String, body: String) {
        notes.insert(Note(title: title.isEmpty ? "Neue Notiz" : title, body: body, date: "heute · jetzt", useCount: 1), at: 0)
    }
    func deleteNote(_ n: Note) { notes.removeAll { $0.id == n.id } }

    var sortedTasks: [TaskItem] {
        tasks.sorted { a, b in
            if a.important != b.important { return a.important }
            if a.done != b.done { return !a.done }
            return false
        }
    }
}

// MARK: - Navigation (Seitenleiste)

enum Section_: String, CaseIterable, Identifiable {
    case heute, kalender, aufgaben, notizen
    var id: String { rawValue }
    var title: String {
        switch self {
        case .heute:    return "Heute"
        case .kalender: return "Kalender"
        case .aufgaben: return "Aufgaben"
        case .notizen:  return "Notizen"
        }
    }
    var icon: String {
        switch self {
        case .heute:    return "sun.max.fill"
        case .kalender: return "calendar"
        case .aufgaben: return "checklist"
        case .notizen:  return "note.text"
        }
    }
}

// MARK: - Root (iPad: Sidebar + Detail)

struct RootView: View {
    @StateObject private var store = Store()
    @State private var selection: Section_? = .heute

    var body: some View {
        NavigationSplitView {
            List(Section_.allCases, selection: $selection) { s in
                Label(s.title, systemImage: s.icon).tag(s)
            }
            .navigationTitle("Daily")
            .scrollContentBackground(.hidden)
            .background(Color.bg)
        } detail: {
            switch selection ?? .heute {
            case .heute:    TodayView()
            case .kalender: CalendarView()
            case .aufgaben: TasksView()
            case .notizen:  NotesView()
            }
        }
        .environmentObject(store)
        .tint(.accent)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Heute / Dashboard (iPad: zweispaltig)

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var weatherIndex = 0
    @State private var showMic = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Heute").font(.system(size: 34, weight: .bold))
                        Text("Mittwoch · 6. Juni").font(.system(size: 14, weight: .medium)).foregroundColor(.text2)
                    }

                    // Zwei Spalten: links Wetter/Outfit/Flex, rechts Tagesplan
                    HStack(alignment: .top, spacing: 18) {
                        VStack(alignment: .leading, spacing: 18) {
                            TabView(selection: $weatherIndex) {
                                ForEach(Array(store.weather.enumerated()), id: \.element.id) { idx, w in
                                    WeatherCard(day: w).tag(idx)
                                }
                            }
                            .frame(height: 150)
                            .tabViewStyle(.page(indexDisplayMode: .always))

                            OutfitCard(text: store.weather[min(weatherIndex, store.weather.count - 1)].outfit)

                            SectionHeader("Flexibel heute")
                            VStack(spacing: 0) {
                                ForEach(store.flexTodos) { t in
                                    FlexRow(task: t).onTapGesture { store.toggleFlex(t) }
                                }
                            }
                            .background(Color.bgElev).cornerRadius(14)
                        }
                        .frame(maxWidth: .infinity, alignment: .top)

                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader("Tagesplan")
                            VStack(spacing: 0) {
                                ForEach(store.events) { ev in TimelineRow(ev: ev) }
                            }
                            .background(Color.bgElev).cornerRadius(12)
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    Color.clear.frame(height: 90)
                }
                .padding(24)
            }

            Button { showMic = true } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.bg)
                    .frame(width: 60, height: 60)
                    .background(Color.accent).clipShape(Circle())
                    .shadow(color: .accent.opacity(0.4), radius: 12, y: 4)
            }
            .padding(.bottom, 20)
        }
        .navigationTitle("Heute")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Schnellerfassung", isPresented: $showMic) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Hier würde Voice-Eingabe starten → Transkription → Kategorie (To-Do/Termin/Notiz).")
        }
    }
}

struct SectionHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12.5, weight: .medium))
            .foregroundColor(.text2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WeatherCard: View {
    let day: WeatherDay
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.label.uppercased())
                    .font(.system(size: 11.5, weight: .semibold)).foregroundColor(.white.opacity(0.6))
                Text("\(day.temp)°").font(.system(size: 46, weight: .semibold))
                Text(day.desc).font(.system(size: 13)).foregroundColor(.white.opacity(0.75))
            }
            Spacer()
            Image(systemName: day.symbol)
                .font(.system(size: 48)).foregroundColor(.white.opacity(0.95))
                .symbolRenderingMode(.multicolor)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: day.rainy
                    ? [Color(red: 0.12, green: 0.16, blue: 0.27), Color(red: 0.10, green: 0.12, blue: 0.19)]
                    : [Color(red: 0.141, green: 0.188, blue: 0.275), Color(red: 0.102, green: 0.125, blue: 0.188)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .cornerRadius(18)
    }
}

struct OutfitCard: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tshirt.fill")
                .font(.system(size: 17)).foregroundColor(.accent)
                .frame(width: 34, height: 34).background(Color.accentSoft).cornerRadius(8)
            Text(text).font(.system(size: 14.5))
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color.bgElev).cornerRadius(14)
    }
}

struct TimelineRow: View {
    let ev: PlanEvent
    var body: some View {
        HStack(spacing: 9) {
            Text(ev.time)
                .font(.system(size: 12)).foregroundColor(.text2)
                .frame(width: 46, alignment: .trailing)
            Circle().fill(ev.cat.color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(ev.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ev.now ? .accent : .white)
                Text(ev.meta).font(.system(size: 11.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 9).padding(.horizontal, 14)
        .background(ev.now ? Color.accentSoft : Color.clear)
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

struct FlexRow: View {
    let task: TaskItem
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(task.done ? Color.accent : Color.text3, lineWidth: 1.5)
                    .frame(width: 22, height: 22)
                if task.done {
                    Circle().fill(Color.accent).frame(width: 22, height: 22)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundColor(.bg)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(task.done ? .text2 : .white)
                    .strikethrough(task.done)
                Text(task.meta).font(.system(size: 12.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 11).padding(.horizontal, 14)
        .contentShape(Rectangle())
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

// MARK: - Aufgaben

struct TasksView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            List {
                ForEach(store.sortedTasks) { t in
                    TaskRow(task: t)
                        .listRowBackground(Color.bgElev)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { store.deleteTask(t) } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button { store.toggleImportant(t) } label: {
                                Label("Wichtig", systemImage: "exclamationmark")
                            }.tint(.accent)
                        }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Aufgaben")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) { AddTaskSheet() }
    }
}

struct TaskRow: View {
    let task: TaskItem
    var body: some View {
        HStack(spacing: 12) {
            if task.important {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 13, weight: .bold)).foregroundColor(.accent).frame(width: 10)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title).font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(task.done ? .text2 : .white).strikethrough(task.done)
                Text(task.meta).font(.system(size: 12.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

struct AddTaskSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var when = "heute"
    @State private var important = false
    let whens = ["heute", "diese-woche", "nächste-woche", "flexibel"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Aufgabe") {
                    TextField("Titel", text: $title)
                }
                Section("Wann") {
                    Picker("Wann", selection: $when) {
                        ForEach(whens, id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
                Section {
                    Toggle("Wichtig", isOn: $important)
                }
            }
            .navigationTitle("Neue Aufgabe")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.addTask(title, important: important, when: when); dismiss() }
                        .disabled(title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Notizen (iPad: Karten-Raster)

struct NotesView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false

    private let cols = [GridItem(.adaptive(minimum: 220), spacing: 16)]

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            ScrollView {
                LazyVGrid(columns: cols, spacing: 16) {
                    ForEach(store.notes.sorted { $0.useCount > $1.useCount }) { n in
                        NoteCard(note: n)
                            .contextMenu {
                                Button(role: .destructive) { store.deleteNote(n) } label: {
                                    Label("Löschen", systemImage: "trash")
                                }
                            }
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("Notizen")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "square.and.pencil") }
            }
        }
        .sheet(isPresented: $showAdd) { AddNoteSheet() }
    }
}

struct NoteCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(note.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Spacer()
                if note.useCount > 8 {
                    Text("häufig").font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.accent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.accentSoft).cornerRadius(6)
                }
            }
            Text(note.body).font(.system(size: 13)).foregroundColor(.text2).lineLimit(4)
            Spacer(minLength: 0)
            Text(note.date).font(.system(size: 11.5)).foregroundColor(.text3)
        }
        .padding(14)
        .frame(height: 140, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .background(Color.bgElev).cornerRadius(14)
    }
}

struct AddNoteSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var body_ = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Titel", text: $title)
                ZStack(alignment: .topLeading) {
                    if body_.isEmpty {
                        Text("Notiz…").foregroundColor(.text3).padding(.top, 8)
                    }
                    TextEditor(text: $body_).frame(minHeight: 160)
                }
            }
            .navigationTitle("Neue Notiz")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.addNote(title, body: body_); dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Kalender (Wochensicht über volle Breite)

struct CalendarView: View {
    @EnvironmentObject var store: Store
    private let days = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private let hours = Array(8...20)
    private let hourH: CGFloat = 46

    private func blocks(for day: Int) -> [(Int, Int, Category, String)] {
        switch day {
        case 0: return [(8, 4, .school, "Schule"), (13, 2, .focus, "Lernen"), (17, 1, .sport, "Sport")]
        case 1: return [(8, 4, .school, "Schule"), (13, 2, .focus, "Lernen"), (17, 1, .sport, "Kraft")]
        case 2: return [(9, 2, .focus, "Coding"), (12, 1, .meal, "Mittag"), (14, 2, .school, "Mathe+DE"), (17, 1, .sport, "Walk")]
        case 3: return [(8, 4, .school, "Schule"), (13, 2, .focus, "Lernen"), (17, 1, .sport, "Kraft")]
        case 4: return [(8, 4, .school, "Schule"), (13, 3, .chill, "Frei"), (16, 1, .todo, "Einkauf")]
        case 5: return [(10, 2, .chill, "Brunch"), (13, 3, .focus, "Steuer"), (18, 2, .chill, "Freunde")]
        default: return [(11, 2, .chill, "Chillen"), (14, 2, .focus, "Woche planen")]
        }
    }

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    // Stunden-Spalte
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 28)
                        ForEach(hours, id: \.self) { h in
                            Text("\(h)")
                                .font(.system(size: 11)).foregroundColor(.text3)
                                .frame(width: 30, height: hourH, alignment: .top)
                        }
                    }
                    // Tages-Spalten (gleichmäßig über volle Breite)
                    ForEach(0..<7, id: \.self) { d in
                        VStack(spacing: 0) {
                            Text(days[d])
                                .font(.system(size: 13, weight: d == 2 ? .bold : .medium))
                                .foregroundColor(d == 2 ? .accent : .text2)
                                .frame(height: 28)
                            ZStack(alignment: .top) {
                                VStack(spacing: 0) {
                                    ForEach(hours, id: \.self) { _ in
                                        Color.clear.frame(height: hourH)
                                            .overlay(Divider().background(Color.text3.opacity(0.22)), alignment: .top)
                                    }
                                }
                                ForEach(Array(blocks(for: d).enumerated()), id: \.offset) { _, b in
                                    let (start, dur, cat, title) = b
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(title).font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(.white).lineLimit(1)
                                        Text(cat.label).font(.system(size: 9)).foregroundColor(.white.opacity(0.8))
                                        Spacer(minLength: 0)
                                    }
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                                    .frame(height: CGFloat(dur) * hourH - 4)
                                    .background(cat.color.opacity(0.85))
                                    .cornerRadius(7)
                                    .padding(.horizontal, 3)
                                    .offset(y: CGFloat(start - 8) * hourH + 2)
                                }
                            }
                            .frame(height: CGFloat(hours.count) * hourH)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .navigationTitle("Kalender")
    }
}

// MARK: - App-Einstieg

@main
struct DailyApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}
