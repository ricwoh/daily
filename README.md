# Daily

Persönlicher Tagesplaner als native App für iPhone und iPad —
Kalender, To-Dos, Notizen und KI-Briefing in einer Oberfläche.
Komplett lokal, privat, nur für Rico. Kein Cloud-Sync, kein Multi-User.

Vision und Scope stehen in [`Anweisungen/ZIEL.md`](Anweisungen/ZIEL.md),
das ausführliche Produktkonzept in [`Anweisungen/KONZEPT.md`](Anweisungen/KONZEPT.md).

## Technik

| | |
|---|---|
| Plattform | iOS / iPadOS (nativ, **ausschließlich**) |
| Sprache | Swift + SwiftUI |
| Projektform | Swift Playgrounds App-Paket (`.swiftpm`) |
| Entwickeln | Swift Playgrounds am iPad, Xcode am MacBook |
| Verteilung | Nur persönlich, Free Apple ID (Re-Sign alle 7 Tage) |

## Aufbau des Repos

```
daily-swift/Daily.swiftpm/   Die App (Swift Playgrounds Package)
  Package.swift              Paket-Manifest (von Playgrounds gepflegt)
  DailyApp.swift             App-Einstieg
  RootView.swift             Tab-Navigation
  TodayView.swift            Dashboard: Wetter-Hero, Wochen-Swipe, Tagesplan
  CalendarView.swift         Kalender mit Drag & Drop, Wochen-/Monatsansicht
  TimeboxPrototypeView.swift Timebox-Prototyp (direkte Manipulation)
  TasksView.swift            To-Dos
  NotesView.swift            Notizen
  QuickCapture.swift         Sprach-Schnellerfassung
  Store.swift                Zentraler In-Memory-Datenspeicher
  Models.swift               Datentypen
  Theme.swift                Farben, Abstände, Typografie
  Resources/Assets.xcassets  App-Icon

Die Swift-Dateien liegen bewusst direkt neben Package.swift und nicht in
einem Sources/-Ordner: nur so listet Swift Playgrounds sie am iPad in der
Code-Seitenleiste auf.

Anweisungen/                 Projektdokumentation (siehe unten)
GIT-WORKFLOW.md              Wie wir mit Git und GitHub arbeiten
.github/workflows/swift.yml  CI: Syntax-Check bei jedem Push, iOS-Build bei PRs
```

## Die Dokumente in `Anweisungen/`

| Datei | Zweck |
|---|---|
| `ZIEL.md` | Vision und Abgrenzung — was die App ist und was nicht |
| `KONZEPT.md` | Produktkonzept: Screens, Flows, Interaktion |
| `STATUS.md` | Tagebuch: was ist passiert, wo stehen wir |
| `PLAN.md` | Ursprünglicher Umsetzungsplan |
| `IDEEN.md` | Rohes Brainstorming — Reifes wandert in GitHub Issues |

Konkrete Aufgaben und Bugs leben als **GitHub Issues**, nicht in diesen Dateien.

## App starten

**Am iPad:** Repo in Working Copy klonen, dann in der Dateien-App
`daily-swift/Daily.swiftpm` antippen — öffnet in Swift Playgrounds.

**Am MacBook:** `daily-swift/Daily.swiftpm` in Xcode öffnen, Ziel wählen, ausführen.

Der Git-Rhythmus (vor dem Arbeiten pullen, danach pushen) steht in
[`GIT-WORKFLOW.md`](GIT-WORKFLOW.md).
