# SPEC: Daily App – Multi-File + Button-Funktionalität

## Ziel
`daily-swift/DailyApp.swift` (656 Zeilen, Single-File) in ein sauberes
Swift-Playgrounds-App-Package (`Daily.swiftpm`) aufteilen und alle Buttons
mit Grundfunktionalität ausstatten. Keine neuen Features, nur Aufräumen
und funktionierende Interaktionen.

## Akzeptanzkriterien
1. Dateien kompilieren in Swift Playgrounds ohne Fehler (iOS 18+)
2. Jede View-Schicht liegt in einer eigenen `.swift`-Datei
3. Mic-Button öffnet QuickCaptureSheet (kein Alert)
4. QuickCaptureSheet speichert als To-Do / Notiz / Termin
5. Notiz-Karte ist per Tap editierbar (NoteEditorSheet)
6. Aufgaben-Zeile ist per Tap editierbar (TaskEditorSheet)
7. Aufgaben-Checkbox ist tappbar (erledigt-Toggle)
8. Kalender-Leerstelle ist per Tap anbietbar (AddEventSheet)
9. Design, Farben, alle bestehenden Daten bleiben identisch

## Package-Struktur

```
daily-swift/Daily.swiftpm/
  Package.swift
  Sources/
    DailyApp.swift
    Theme.swift
    Models.swift
    Store.swift
    RootView.swift
    TodayView.swift
    TasksView.swift
    NotesView.swift
    CalendarView.swift
    QuickCapture.swift
```

### Package.swift
```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Daily",
    platforms: [.iOS(.v18)],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "Sources"
        )
    ]
)
```

---

## Inhalte je Datei

### DailyApp.swift
Nur der `@main`-Entry:
```swift
import SwiftUI

@main
struct DailyApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}
```

---

### Theme.swift
Exakt aus dem Original übernehmen:
- `extension Color { static let bg, bgElev, bgElev2, accent, accentSoft, ... }`
- `enum Category: String, CaseIterable, Identifiable { ... }` (mit `color` + `label`)

---

### Models.swift
Exakt aus dem Original übernehmen:
- `struct PlanEvent: Identifiable { id, time, end, title, meta, cat, now }`
- `struct TaskItem: Identifiable { id, title, meta, done, important }`
- `struct Note: Identifiable { id, title, body, date, useCount, archived }`
- `struct WeatherDay: Identifiable { id, label, temp, desc, symbol, outfit, rainy }`

Neu hinzufügen:
```swift
struct CalEvent: Identifiable {
    let id = UUID()
    var day: Int        // 0=Mo … 6=So
    var startHour: Int  // 8–20
    var duration: Int   // Stunden (1–4)
    var title: String
    var cat: Category
}
```

---

### Store.swift
Alle `@Published`-Properties + Methoden aus dem Original.

Neu hinzufügen:

```swift
@Published var calendarEvents: [CalEvent] = [
    // Beispieldaten aus der bisherigen blocks()-Funktion:
    CalEvent(day: 0, startHour: 8,  duration: 4, title: "Schule",    cat: .school),
    CalEvent(day: 0, startHour: 13, duration: 2, title: "Lernen",    cat: .focus),
    CalEvent(day: 0, startHour: 17, duration: 1, title: "Sport",     cat: .sport),
    CalEvent(day: 1, startHour: 8,  duration: 4, title: "Schule",    cat: .school),
    CalEvent(day: 1, startHour: 13, duration: 2, title: "Lernen",    cat: .focus),
    CalEvent(day: 1, startHour: 17, duration: 1, title: "Kraft",     cat: .sport),
    CalEvent(day: 2, startHour: 9,  duration: 2, title: "Coding",    cat: .focus),
    CalEvent(day: 2, startHour: 12, duration: 1, title: "Mittag",    cat: .meal),
    CalEvent(day: 2, startHour: 14, duration: 2, title: "Mathe+DE",  cat: .school),
    CalEvent(day: 2, startHour: 17, duration: 1, title: "Walk",      cat: .sport),
    CalEvent(day: 3, startHour: 8,  duration: 4, title: "Schule",    cat: .school),
    CalEvent(day: 3, startHour: 13, duration: 2, title: "Lernen",    cat: .focus),
    CalEvent(day: 3, startHour: 17, duration: 1, title: "Kraft",     cat: .sport),
    CalEvent(day: 4, startHour: 8,  duration: 4, title: "Schule",    cat: .school),
    CalEvent(day: 4, startHour: 13, duration: 3, title: "Frei",      cat: .chill),
    CalEvent(day: 4, startHour: 16, duration: 1, title: "Einkauf",   cat: .todo),
    CalEvent(day: 5, startHour: 10, duration: 2, title: "Brunch",    cat: .chill),
    CalEvent(day: 5, startHour: 13, duration: 3, title: "Steuer",    cat: .focus),
    CalEvent(day: 5, startHour: 18, duration: 2, title: "Freunde",   cat: .chill),
    CalEvent(day: 6, startHour: 11, duration: 2, title: "Chillen",   cat: .chill),
    CalEvent(day: 6, startHour: 14, duration: 2, title: "Planen",    cat: .focus),
]

// Neue Methoden:
func toggleTask(_ t: TaskItem) {
    if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i].done.toggle() }
}
func updateTask(_ updated: TaskItem) {
    if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
}
func updateNote(_ updated: Note) {
    if let i = notes.firstIndex(where: { $0.id == updated.id }) { notes[i] = updated }
}
func incrementUseCount(_ n: Note) {
    if let i = notes.firstIndex(where: { $0.id == n.id }) { notes[i].useCount += 1 }
}
func addCalendarEvent(_ event: CalEvent) {
    calendarEvents.append(event)
}
```

---

### RootView.swift
**TabView** (statt NavigationSplitView – funktioniert auf iPhone + iPad):

```swift
struct RootView: View {
    @StateObject private var store = Store()

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Heute",    systemImage: "sun.max.fill") }
            CalendarView()
                .tabItem { Label("Kalender", systemImage: "calendar") }
            TasksView()
                .tabItem { Label("Aufgaben", systemImage: "checklist") }
            NotesView()
                .tabItem { Label("Notizen",  systemImage: "note.text") }
        }
        .environmentObject(store)
        .tint(.accent)
        .preferredColorScheme(.dark)
    }
}
```

---

### TodayView.swift
Exakt aus dem Original übernehmen:
- `TodayView` (mit `showMic`-State)  
- `SectionHeader`  
- `WeatherCard`  
- `OutfitCard`  
- `TimelineRow`  
- `FlexRow`

**Änderung am Mic-Button:**
```swift
// statt .alert("Schnellerfassung", ...) →
.sheet(isPresented: $showMic) { QuickCaptureSheet() }
```

---

### QuickCapture.swift

```swift
import SwiftUI

enum CaptureType: String, CaseIterable {
    case todo   = "To-Do"
    case note   = "Notiz"
    case event  = "Termin"
}

struct QuickCaptureSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    @State private var text = ""
    @State private var type: CaptureType = .todo
    @State private var eventDate = Date()
    @State private var eventDuration = 1

    var body: some View {
        NavigationStack {
            Form {
                Section("Was hast du auf dem Herzen?") {
                    TextField("Eingabe…", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section("Kategorie") {
                    Picker("Typ", selection: $type) {
                        ForEach(CaptureType.allCases, id: \.self) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if type == .event {
                    Section("Wann") {
                        DatePicker("Datum & Uhrzeit", selection: $eventDate,
                                   displayedComponents: [.date, .hourAndMinute])
                        Stepper("Dauer: \(eventDuration) h",
                                value: $eventDuration, in: 1...4)
                    }
                }
            }
            .navigationTitle("Schnellerfassung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        save()
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch type {
        case .todo:
            store.addTask(trimmed, important: false, when: "heute")
        case .note:
            store.addNote(trimmed, body: "")
        case .event:
            let cal = Calendar.current
            let h = cal.component(.hour, from: eventDate)
            let weekday = (cal.component(.weekday, from: eventDate) + 5) % 7 // 0=Mo
            store.addCalendarEvent(
                CalEvent(day: weekday, startHour: h,
                         duration: eventDuration, title: trimmed, cat: .focus)
            )
        }
    }
}
```

---

### NotesView.swift
Exakt aus dem Original übernehmen:
- `NotesView`
- `NoteCard`
- `AddNoteSheet`

**Änderung in NotesView:**
```swift
@State private var selectedNote: Note? = nil

// NoteCard-Tap:
NoteCard(note: n)
    .onTapGesture {
        store.incrementUseCount(n)
        selectedNote = n
    }
    .contextMenu { ... } // bleibt gleich

// Sheet:
.sheet(item: $selectedNote) { note in NoteEditorSheet(note: note) }
```

**Neues View NoteEditorSheet:**
```swift
struct NoteEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: Note

    init(note: Note) { _draft = State(initialValue: note) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Titel", text: $draft.title)
                ZStack(alignment: .topLeading) {
                    if draft.body.isEmpty {
                        Text("Notiz…").foregroundColor(.text3).padding(.top, 8)
                    }
                    TextEditor(text: $draft.body).frame(minHeight: 200)
                }
            }
            .navigationTitle("Notiz bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.updateNote(draft); dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
```

---

### TasksView.swift
Exakt aus dem Original übernehmen:
- `TasksView`
- `TaskRow`
- `AddTaskSheet`

**Änderung in TasksView:**
```swift
@State private var selectedTask: TaskItem? = nil

// TaskRow-Tap:
TaskRow(task: t)
    .onTapGesture { selectedTask = t }
    // swipeActions bleiben

.sheet(item: $selectedTask) { task in TaskEditorSheet(task: task) }
```

**Änderung in TaskRow:**
Checkbox (Kreis) tappbar machen. Braucht @EnvironmentObject store:
```swift
struct TaskRow: View {
    let task: TaskItem
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox
            Button {
                store.toggleTask(task)
            } label: {
                ZStack {
                    Circle()
                        .stroke(task.done ? Color.accent : Color.text3, lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                    if task.done {
                        Circle().fill(Color.accent).frame(width: 22, height: 22)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.bg)
                    }
                }
            }
            .buttonStyle(.plain)

            if task.important {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.accent)
                    .frame(width: 10)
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
        .padding(.vertical, 2)
    }
}
```

**Neues View TaskEditorSheet:**
```swift
struct TaskEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: TaskItem
    let whens = ["heute", "diese-woche", "nächste-woche", "flexibel"]

    init(task: TaskItem) { _draft = State(initialValue: task) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Aufgabe") {
                    TextField("Titel", text: $draft.title)
                }
                Section("Wann") {
                    Picker("Wann", selection: $draft.meta) {
                        ForEach(whens, id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
                Section {
                    Toggle("Wichtig",   isOn: $draft.important)
                    Toggle("Erledigt",  isOn: $draft.done)
                }
            }
            .navigationTitle("Aufgabe bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.updateTask(draft); dismiss() }
                        .disabled(draft.title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
```

---

### CalendarView.swift
Aus dem Original übernehmen, aber **Daten aus Store** statt `blocks(for:)`-Funktion.

**Änderung:**
- `store.calendarEvents` filtern statt `blocks(for: d)` aufrufen
- Tap auf leeren Bereich öffnet `AddEventSheet(day: d, startHour: h)`

```swift
// ForEach für Events aus Store:
ForEach(store.calendarEvents.filter { $0.day == d }) { ev in
    // Block-Darstellung wie bisher (offset = ev.startHour - 8)
}

// Tap-Geste auf ZStack (Gitter):
.onTapGesture { location in
    let h = Int(location.y / hourH) + 8
    addDay = d
    addHour = max(8, min(20, h))
    showAddEvent = true
}
```

**AddEventSheet:**
```swift
struct AddEventSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let day: Int
    let startHour: Int

    @State private var title = ""
    @State private var duration = 1
    @State private var cat: Category = .focus

    private let dayNames = ["Mo","Di","Mi","Do","Fr","Sa","So"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Termin") {
                    TextField("Titel", text: $title)
                }
                Section("Zeit") {
                    LabeledContent("Tag", value: dayNames[day])
                    LabeledContent("Uhrzeit", value: "\(startHour):00")
                    Stepper("Dauer: \(duration) h", value: $duration, in: 1...4)
                }
                Section("Kategorie") {
                    Picker("Kategorie", selection: $cat) {
                        ForEach(Category.allCases) { c in
                            Label(c.label, systemImage: "circle.fill")
                                .foregroundColor(c.color).tag(c)
                        }
                    }
                }
            }
            .navigationTitle("Neuer Termin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        store.addCalendarEvent(
                            CalEvent(day: day, startHour: startHour,
                                     duration: duration, title: title, cat: cat)
                        )
                        dismiss()
                    }
                    .disabled(title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
```

## Was NICHT angefasst wird
- Farben, Schriftgrößen, Abstände bleiben identisch
- Keine echte Voice-Erkennung (Speech Framework)
- Kein Networking, keine APIs
- Keine neuen Screens oder Flows
- Die alte `DailyApp.swift` als Referenz behalten (nicht löschen)

## Verzeichnis-Ausgabe
Alle Dateien in `daily-swift/Daily.swiftpm/Sources/` erstellen.
`daily-swift/Daily.swiftpm/Package.swift` erstellen.
`daily-swift/DailyApp.swift` NICHT anfassen.
