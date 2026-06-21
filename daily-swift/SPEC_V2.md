# SPEC V2: Daily App – Feature-Ausbau (Mockup-Richtung)

Arbeitsverzeichnis: `daily-swift/Daily.swiftpm/`
UI/UX-Referenz: `daily-mockup/index.html` (Phone-first, einspaltig, Dark, Akzent #ff9f0a).
Ziel iOS 18+. Swift Playgrounds App. **Nicht lokal kompilierbar** (kein Apple SDK) → Syntax sehr sorgfältig.

Diese Spec ist in 3 Pakete (A/B/C) gegliedert. Jeder Codex-Dispatch bearbeitet genau EIN Paket.
Reihenfolge zwingend: A zuerst (Modell-Basis), dann B und C.

---

## GEMEINSAME MODELL-ÄNDERUNGEN (Teil von Paket A)

### Models.swift — `CalEvent` minutengenau machen
Ersetze das bisherige `CalEvent` durch:
```swift
struct CalEvent: Identifiable {
    let id = UUID()
    var day: Int            // 0=Mo … 6=So
    var startMinutes: Int   // Minuten seit Mitternacht, 15er-Raster (z.B. 9:15 = 555)
    var durationMinutes: Int // Dauer in Minuten, 15er-Schritte (min 15)
    var title: String
    var cat: Category

    var startHour: Int { startMinutes / 60 }
    var startMinute: Int { startMinutes % 60 }
    // "09:15" Format
    var startLabel: String { String(format: "%02d:%02d", startHour, startMinute) }
    var endMinutes: Int { startMinutes + durationMinutes }
    var endLabel: String { String(format: "%02d:%02d", endMinutes / 60, endMinutes % 60) }
}
```

### Models.swift — `Note` um Hashtags + lastViewed erweitern
```swift
struct Note: Identifiable {
    let id = UUID()
    var title: String
    var body: String
    var date: String
    var useCount: Int = 1
    var archived: Bool = false
    var lastViewed: Date = Date()
    var tags: [String] = []   // Hashtags ohne '#', kleingeschrieben

    // Extrahiert #hashtags aus title+body (ohne '#', lowercase, dedupliziert)
    static func extractTags(title: String, body: String) -> [String] {
        let text = title + " " + body
        let words = text.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "#") })
        var result: [String] = []
        for w in words where w.hasPrefix("#") && w.count > 1 {
            let tag = String(w.dropFirst()).lowercased()
            if !result.contains(tag) { result.append(tag) }
        }
        return result
    }
}
```

### Store.swift — calendarEvents auf neues CalEvent-Format umstellen
Bisherige Beispieldaten in `startMinutes`/`durationMinutes` umrechnen
(alt: startHour*60, duration*60). Beispiel:
```swift
@Published var calendarEvents: [CalEvent] = [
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
```
Beispiel-Notizen bekommen `tags`: n1 `["app","ideen"]`, n2 `["deepwork"]`, n3 `["routine"]`, n4 `["briefing"]` (frei wählbar, passend zum Inhalt).

### Store.swift — neue/geänderte Methoden
```swift
// Kalender
func updateCalendarEvent(_ updated: CalEvent) {
    if let i = calendarEvents.firstIndex(where: { $0.id == updated.id }) { calendarEvents[i] = updated }
}
func deleteCalendarEvent(_ e: CalEvent) { calendarEvents.removeAll { $0.id == e.id } }
func moveEvent(_ e: CalEvent, toDay day: Int, startMinutes: Int) {
    guard let i = calendarEvents.firstIndex(where: { $0.id == e.id }) else { return }
    calendarEvents[i].day = max(0, min(6, day))
    calendarEvents[i].startMinutes = max(0, min(24*60 - calendarEvents[i].durationMinutes, startMinutes))
}

// Aufgaben: Undo-fähiges Löschen
private var lastDeletedTask: (task: TaskItem, index: Int)? = nil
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

// Notizen
func addNote(_ title: String, body: String) {  // ERSETZT bisherige Version
    let t = title.isEmpty ? "Neue Notiz" : title
    let tags = Note.extractTags(title: t, body: body)
    notes.insert(Note(title: t, body: body, date: "heute · jetzt", useCount: 1, lastViewed: Date(), tags: tags), at: 0)
}
func updateNote(_ updated: Note) {  // ERSETZT bisherige Version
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
var allTags: [String] {
    var seen: [String] = []
    for n in notes where !n.archived {
        for t in n.tags where !seen.contains(t) { seen.append(t) }
    }
    return seen.sorted()
}
```
Die alte `incrementUseCount` durch `markViewed` ersetzen (Aufrufer in NotesView anpassen).

---

## PAKET A — Startseite + Aufgaben

### A1 · TodayView.swift: einspaltiges Phone-Layout
Das bisherige zweispaltige `HStack` (links Wetter/Outfit/Flex, rechts Tagesplan) wird zu
EINER vertikalen Spalte (VStack), Reihenfolge von oben:
1. **Wetter-Pager** (TabView .page) — DÜNNER: Höhe von 150 → **118**. WeatherCard-Padding von 20 → 14, Temp-Größe von 46 → 40.
2. **Outfit-Karte** — dünner/minimalistischer: vertikales Padding 12 → 9, Font 14.5 → 14.
3. **Tagesplan** (Timeline) — TimelineRow-Größe **unverändert lassen**.
4. **Flexibel heute / To-Dos** (zum Abhaken) — ganz unten.

Mic-Button + Sheet bleiben unverändert (kommt in Paket C). Sonst Farben/Stil identisch.
Die Spaltenbreite nicht mehr per `frame(maxWidth:.infinity)` zweispaltig, sondern volle Breite.

### A2 · TasksView.swift: Haptik + flüssigeres Swipe + Undo
- **Haptik** bei Swipe-Aktionen: beim Auslösen von „Wichtig" und „Löschen" je ein
  `UIImpactFeedbackGenerator(style: .medium).impactOccurred()` (bzw. `.rigid` für Löschen).
  Bei Checkbox-Toggle ein `.light`. Helfer:
  ```swift
  func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
      UIImpactFeedbackGenerator(style: style).impactOccurred()
  }
  ```
- **Löschen über Undo**: Swipe-Löschen ruft `store.deleteTaskUndoable(t)` statt `deleteTask`.
  Danach erscheint unten eine **Undo-Snackbar** für **3 Sekunden**:
  - Overlay am unteren Rand (über der Liste), `Color.bgElev2`, cornerRadius 12, Text
    „Aufgabe gelöscht" links + Button „Rückgängig" (Akzentfarbe) rechts.
  - Implementierung: `@State private var showUndo = false` + `@State private var undoTask: Task<Void, Never>?`.
    Beim Löschen: `showUndo = true`, vorher laufenden `undoTask?.cancel()`, dann
    ```swift
    undoTask = Task {
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        if !Task.isCancelled {
            await MainActor.run { showUndo = false; store.clearUndo() }
        }
    }
    ```
  - „Rückgängig"-Button: `undoTask?.cancel(); store.undoDeleteTask(); showUndo = false`.
  - Snackbar mit `.transition(.move(edge: .bottom).combined(with: .opacity))` + `withAnimation`.

Die bestehende `swipeActions` (List) beibehalten; nur die Aktionen mit Haptik + undoable-Delete erweitern. TaskEditorSheet/AddTaskSheet unverändert.

---

## PAKET B — Kalender (minutengenau + Drag&Drop)

Datei: `CalendarView.swift`. Setzt Paket-A-Modell voraus.

### B1 · 15-Minuten-Raster
- `hourH` bleibt Stundenhöhe (z.B. 46). Eine Minute = `hourH/60`. 15-Min-Slot = `hourH/4`.
- Event-Pillen positionieren über `startMinutes`: `offset(y: CGFloat(ev.startMinutes - 8*60) * (hourH/60))`.
- Event-Höhe: `CGFloat(ev.durationMinutes) * (hourH/60) - 4`.
- Sichtbarer Bereich weiterhin 8–20 Uhr (also Minuten 480…1200).
- Pillen zeigen `ev.startLabel`–`ev.endLabel` klein unter dem Titel (wie Mockup `.ev-time`).

### B2 · Tap-Verhalten
- **Tap auf leeren Slot**: Minute aus `location.y` berechnen, auf 15 runden:
  ```swift
  let rawMin = Int(location.y / (hourH/60)) + 8*60
  let snapped = (rawMin / 15) * 15
  ```
  → `AddEventSheet(day: d, startMinutes: max(480, min(1200, snapped)))`.
- **Tap auf Event-Pille**: `EventEditorSheet(event:)` öffnen.

### B3 · Drag & Drop (verschieben)
- Event-Pille bekommt `DragGesture`. Während Drag: Pille folgt dem Finger (visueller Offset,
  `@GestureState` oder `@State dragOffset`), Pille leicht hervorheben (Schatten + scale 1.03).
- Bei Drag-Ende:
  - Neue Startminute aus vertikalem Offset, auf 15 gerundet.
  - Neuer Tag aus horizontalem Offset: Spaltenbreite messen (GeometryReader über das Grid),
    `dayDelta = Int((horizontalOffset / columnWidth).rounded())`, neuer Tag = `ev.day + dayDelta`.
  - `store.moveEvent(ev, toDay: newDay, startMinutes: newStart)`.
  - Haptik `.medium` beim Drop.
- **Vereinfachung erlaubt**: Wenn horizontales Drag über Spalten zu komplex wird, mindestens
  vertikales Verschieben (Zeit) zuverlässig umsetzen UND im EventEditorSheet Buttons
  „Tag −1" / „Tag +1" anbieten (erfüllt „Termine einen Tag vor/zurück").

### B4 · EventEditorSheet (neu)
Wie AddEventSheet, aber bearbeitet bestehendes Event:
- Titel (TextField), Kategorie (Picker), Tag (Picker Mo–So),
  Startzeit + Dauer über Stepper in **15-Min-Schritten** (oder DatePicker hourAndMinute + Dauer-Stepper).
- Buttons: „Tag −1" / „Tag +1" (verschiebt `day`).
- „Sichern" → `store.updateCalendarEvent`, „Löschen" → `store.deleteCalendarEvent`.
- AddEventSheet entsprechend auf `startMinutes` umstellen (Stepper Dauer 15-Min, default 60).

---

## PAKET C — Voice (echtes Speech) + Notizen (Hashtags)

### C1 · QuickCapture.swift: echtes Speech-to-Text
Neuer `SpeechManager` (ObservableObject) mit `Speech` + `AVFoundation`:
```swift
import Speech
import AVFoundation

@MainActor
final class SpeechManager: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var authorized = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()

    func requestAuth() {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async { self.authorized = (status == .authorized) }
        }
    }
    func start() {
        guard !isRecording else { return }
        // AVAudioSession konfigurieren (.record/.measurement), Engine starten,
        // SFSpeechAudioBufferRecognitionRequest mit shouldReportPartialResults = true,
        // installTap auf inputNode → request.append(buffer),
        // task = recognizer.recognitionTask { result in self.transcript = result.bestTranscription.formattedString }
        // isRecording = true. Fehler still abfangen (do/catch), bei Fehler isRecording = false.
    }
    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        isRecording = false
    }
}
```
(Codex: vollständige, robuste Implementierung schreiben — obiges ist das Gerüst.)

**QuickCaptureSheet-Verhalten (neu):**
- Beim Erscheinen (`onAppear`): `requestAuth()` + sofort `start()` → Mikrofon nimmt direkt auf,
  Live-Transkript landet im `text`-Feld (Binding an `speech.transcript`).
- **Wave-Animation** während `isRecording` (9 animierte Balken, Akzentfarbe, wie Mockup `.voice-wave`).
- **Tippen ins Textfeld**: sobald das TextField den Fokus bekommt (`@FocusState`), `speech.stop()`
  und Wave/Mic ausblenden → User kann ungestört tippen.
- **Auto-Klassifizierung: ERSTMAL IMMER `.note`** (Notiz). Kategorie-Picker trotzdem sichtbar
  lassen (vorbelegt Notiz), damit man manuell ändern kann. Kommentar `// TODO: echte Klassifizierung`.
- „Sichern": `speech.stop()`, dann je nach Typ speichern (wie bisher), default Notiz.
- `onDisappear`: `speech.stop()`.

**Long-Press auf Mic-Button (in TodayView):** zusätzlich zum normalen Tap (öffnet Sheet)
ein `.onLongPressGesture` das eine **Hintergrund-Aufnahme OHNE Sheet** startet:
- Eigener `@StateObject SpeechManager` in TodayView (oder gemeinsam).
- Long-Press startet `start()`, Mic-Button färbt sich rot/pulsiert (visueller Recording-Indikator),
  loslassen stoppt und legt das Transkript als **Notiz** an (`store.addNote(transcript, body: transcript)`),
  Haptik `.medium`. Kein Popup.

**WICHTIG (Doku):** In `daily-swift/SPEC_V2.md` ist bekannt, dass Swift Playgrounds die Keys
`NSMicrophoneUsageDescription` + `NSSpeechRecognitionUsageDescription` braucht. Falls in Package.swift
über `.iOSApplication` ein `infoPlist`/`accentColor`-ähnlicher Mechanismus für Privacy-Strings
verfügbar ist, dort ergänzen; sonst NICHTS erfinden — stattdessen oben in QuickCapture.swift einen
Kommentar setzen, dass die zwei Permissions in Swift Playgrounds (App-Settings) zu aktivieren sind.

### C2 · NotesView.swift: Hashtag-Filter + zuletzt angesehen
- **Oben Hashtag-Leiste**: horizontaler ScrollView mit Chips aus `store.allTags`.
  Zusätzlich Chip „Archiv". Chips: `Color.bgElev`, ausgewählt `Color.accentSoft` + Akzenttext.
  `@State private var selectedTag: String? = nil`.
- **Anzeige-Logik**:
  - `selectedTag == nil` (kein Tag): nicht-archivierte Notizen, sortiert nach `lastViewed` **absteigend**
    (zuletzt angesehene zuerst). Section-Titel „Zuletzt angesehen".
  - `selectedTag == "__archive__"`: nur archivierte Notizen.
  - sonst: nicht-archivierte Notizen, deren `tags` den gewählten Tag enthalten.
- **NoteCard tap**: `store.markViewed(n)` + `selectedNote = n` (öffnet `NoteEditorSheet`).
- **Tags auf der Karte** anzeigen: kleine `#tag`-Chips unter dem Body (max 3), Akzentfarbe dezent.
- **Long-Press / contextMenu** auf NoteCard: „Archivieren"/„Aus Archiv" (`store.toggleArchive`) + „Löschen".
- NoteEditorSheet: nach Sichern werden Tags automatisch aus dem Text neu extrahiert (passiert in `store.updateNote`).
  Optional Hinweistext im Editor: „#hashtags im Text werden zum Sortieren genutzt".
- Das alte „Aktuell/Archiv"-Konzept entfällt zugunsten der Hashtag-Leiste (Archiv ist ein Chip).

---

## Was NICHT angefasst wird
- Theme.swift (Farben/Kategorien) bleibt.
- Navigation (TabView in RootView) bleibt — KEIN Swipe-Pager in diesem Schritt.
- DailyApp.swift bleibt.
- Keine Persistenz/Netzwerk/echte KI (außer Speech-Framework).
- Tab-Reihenfolge bleibt.

## Akzeptanz je Paket
- **A**: Startseite einspaltig in genannter Reihenfolge, Wetter+Outfit dünner, Timeline gleich;
  Aufgaben mit Haptik + 3-Sek-Undo-Snackbar.
- **B**: Kalender 15-Min-genau, Events tap-editierbar, vertikal verschiebbar per Drag,
  Tag ±1 möglich, AddEventSheet/EventEditorSheet minutengenau.
- **C**: Mic startet sofort + live-Transkript, Tippen stoppt Mic, Long-Press = Hintergrund→Notiz,
  Auto-Klassifizierung immer Notiz; Notizen mit Hashtag-Leiste + „zuletzt angesehen" + Archiv-Chip.
