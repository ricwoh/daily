# Daily – Status

**Stand: 2026-08-26 — Swift-Phase, Repo konsolidiert auf iOS-only**

## Was schon klar ist
- Vision steht (siehe ZIEL.md)
- Native iOS-App entschieden, keine Web/Telegram-Alternative
- Free Apple ID Workflow akzeptiert (Re-Sign alle 7 Tage am Mac, dauerhaft, kein Limit)
- Hardware vorhanden: MacBook (Familie), iPhone, iPad
- Altes `dailyplanner`-Projekt (Notion/Make/Netlify) wurde gelöscht
- **Kein 7-Tage-Sprint** — Zeit ist nicht der Treiber, App soll richtig durchdacht sein

## Aktueller Fokus: Discovery
Erst die App verstehen, bevor Code geschrieben wird:
1. Was soll sie machen? (Funktionen, Use Cases)
2. Wie soll sie funktionieren? (Flows, Interaktion)
3. Welche Infos sollen wann angezeigt werden?
4. Vergleichs-Apps anschauen (was machen andere Planer gut/schlecht?)
5. Codex + andere Agents fragen, Ideen gegeneinander stellen

## Heute erarbeitet (2026-05-14 Abend-Session)
- `KONZEPT.md` angelegt — Source of Truth für App-Vision
  - Kernphilosophie: jede Sekunde durchgeplant (Anti-Leerlauf, Anti-TikTok)
  - All-in-One: Kalender + To-Dos + Notizen + Dashboard
  - Navigation: Instagram-artige Gesten (← Notizen, → Kalender, ↑ To-Dos), Tab-Bar zusätzlich
  - KI plant vollautomatisch, Korrektur in 2-3 Klicks, KI lernt von Rico
  - Voice-Mic-Button (daumengroß) unten mittig, versteckt sich beim Scrollen
- Web-Mockup gebaut: http://178.104.134.51/daily-mockup/ (4 Screens visualisiert)
- Codex-Vergleichs-Apps geliefert: Structured, Sorted³, Reclaim AI, Motion, Daylio
  - Daily-Differenzierung: persönliches Lernsystem + Verhalten-basiert + privat + iOS-nativ

## Codex-Review-Fail
Codex konnte KONZEPT.md nicht lesen (bwrap-Sandbox-Fehler).
Morgen: Konzept-Inhalt direkt im Prompt mitschicken statt File-Path.

## Heute geklärt (2026-05-20 Session)
- **Mockup-Review** mit Feedback gemacht, drei Architektur-Entscheidungen:
  1. **Dashboard = voll, Kalender-Tab = Wochensicht** (keine Doppelung der Tages-Timeline)
  2. **Notizen wie Apple Notes** — eigener Wert, KI kann lesen/befragt werden, aber nicht primäres KI-Futter
  3. **Skript-First, KI als Ausnahme-Handler** — Routine-Skript baut Standard-Plan deterministisch, KI greift nur bei Abweichungen (Schule fällt aus, Block überzogen, etc.)
- KONZEPT.md entsprechend aktualisiert (Planungs-Logik, App-Struktur, Datenquellen-Sektion)
- **Gemini-Canvas-Prompt erstellt** — Rico will den Prototypen parallel in Gemini Canvas bauen lassen, um visuelles Gefühl zu bekommen, bevor wir weiter detaillieren. Prompt liegt vor (Chat-Output), nicht in Datei gespeichert.

## Aktueller Status (Stand 2026-05-20, später Abend)
- **Strategie-Entscheidung:** Web-App-First. Erst die UI komplett durchspielen und alles klickbar machen. Wenn UI/UX stimmt, wird in Swift portiert. KI-Sachen können schon in der Web-App eingebaut werden, Algorithmen kommen dort später.
- **Mockup v0.3 (interaktiv) gebaut** — keine vier Folien mehr, sondern echte Mini-App: Swipe-Pager, LocalStorage, alles klickbar, eigene SVG-Symbole (keine Emojis).
- **Page-Reihenfolge final:** Kalender (0) · **Heute (1, Start)** · Aufgaben (2) · Notizen (3). Swipe rechts vom Heute → Kalender.

## Mockup v0.3 — Feedback-Runde 2026-05-20 umgesetzt
**Heute**
- Wetter als horizontaler Mini-Pager: heute + 6 Folgetage swipebar, Outfit-Vorschlag folgt dem ausgewählten Tag, eigene SVG-Wetter-Icons (Sonne, Wolke, Regen, partly).
- Flexible To-Dos: Swipe nach links = löschen (Threshold 100 px gegen Verswipen).
- Tagesplan: Tap aufs Modul = Editor (Titel/Zeit/Kategorie, kein Löschen mehr per Tap). Long-Press (~450 ms) = Wackel-Edit-Modus mit erweitertem Abstand, Minus-Eck zum Löschen, Drag zum Neu-Anordnen. Orange "Fertig"-Bar oben zum Beenden.

**Aufgaben**
- Plus → Modal mit Titel, Wann (heute/diese-woche/nächste-woche/flexibel), Priorität (normal/wichtig).
- Swipe links = löschen, Swipe rechts = wichtig markieren (Ausrufezeichen-Marker links am Cell).
- Sortierung: wichtige zuerst, dann offene, dann erledigte.

**Notizen**
- Long-Press öffnet Action-Sheet (Bearbeiten / Archivieren / Löschen).
- Toolbar oben: Aktuell · Archiv.
- Sortierung nach `useCount` (jede Bearbeitung zählt). `häufig`-Badge ab >8 Nutzungen.

**Kalender**
- Tap auf leeren Slot in der Wochensicht = neuer Termin (Modal mit Tag/Zeit/Dauer/Kategorie).
- "Abos"-Button in Nav-Bar öffnet Abonnement-Verwaltung (Apple-Kal, ICS-URL hinzufügen). Aktive Abos erscheinen in der Wochensicht mit gestricheltem Rand.

## Mockup v0.3.1 — Feinschliff 2026-05-20 spät
- **Page-Swipe** nur noch in der 32-px-Edge-Zone (links/rechts) — innen kann horizontal frei gewischt werden, ohne Page-Wechsel zu triggern (Lösung für Konflikt mit Aufgaben-Swipe).
- **Wochen-Swipe** in der Wochensicht: horizontal in der Grid wechselt die Woche (mit Slide-Animation).
- **Monatsansicht** funktional: 6×7-Raster, Tap auf einen Tag springt zur Woche dieses Tages, Monats-Swipe für Vor/Zurück.
- **Tagesplan-Blöcke** kompakter: kleineres Padding, kleinere Schrift, Edit-Modus verändert die Größe nicht mehr — nur Wackeln + Mini-Margin.
- "Heute"-Button im Kalender springt jetzt zum aktuellen Datum + Wochensicht.

## Erste Schritte nächste Session (vermutlich am MacBook)
1. STATUS.md + KONZEPT.md lesen.
2. Mockup v0.3.1 ausprobieren — Edge-Swipe, Wochen-Wechsel, Monatsansicht, kompakte Blöcke.
3. **Übergang zu Swift planen.** Aktueller HTML-Mockup ist die UI-Referenz, sollte 1:1 portiert werden (Layout, Interaktion). Erste Swift-Setup-Schritte: Xcode installieren, Apple-ID einrichten, leeres SwiftUI-Projekt anlegen, Tab-Pager + Heute-Screen als erste Komponenten.
4. Wenn Rico noch Lust auf Web-App-Iteration hat: KI-Features integrieren (Voice→Kategorie automatisch, Tagesplan-Vorschläge, Notizen-Q&A).

## Strategie ab jetzt
- Phase 1 (laufend): Web-App, vollständig interaktiv, UI/UX-Test.
- Phase 2: KI-Features schon in der Web-App integrieren wo sinnvoll (Voice→Kategorie, Tagesplanung).
- Phase 3: Portierung nach SwiftUI für native iOS-App.

## Noch offen
- **Routine-Editor**: wie wird der Wochenplan editiert (Settings-Screen? Drag-Resize-Editor?)
- **Abweichungs-Eingabe**: wie meldet Rico "Schule fällt aus" (Voice? Toggle? Override-Eintrag?)
- **Skript-Laufzeit**: nachts (Background) oder lazy beim Öffnen?
- Codex-Review mit aktuellem Konzept inline (Stärken/Risiken/Swift-Realismus)
- Wetter-API entscheiden (Apple WeatherKit? Open-Meteo?)
- KI-Backend entscheiden (OpenAI / Claude / on-device)
- Datenmodell skizzieren (SwiftData)
- Erst DANN: Xcode + Apple ID am Mac einrichten

## Hardware-Status
- MacBook: zugänglich (Familie), kann öfter genutzt werden – kein Engpass
- iPhone: vorhanden, zum Testen per Kabel
- iPad: vorhanden, zum Testen
- Linux-Server (Hetzner): NICHT für iOS-Dev geeignet – wird nicht genutzt

## Swift-Prototyp läuft (2026-06-06)
- **Erster lauffähiger SwiftUI-Prototyp** in `daily-swift/DailyApp.swift` — single-file, in-memory, im **Swift Playground (App)** direkt auf dem iPad getestet, KEIN Xcode/Mac nötig.
- **Zielgerät ist jetzt iPad** (nicht iPhone) → iPad-Layout: Seitenleiste (NavigationSplitView), Heute zweispaltig, Notizen als Karten-Raster, Kalender-Wochensicht volle Breite.
- Alle 4 Screens laufen, getestet: Aufgabe hinzufügen/löschen (Swipe)/Wichtig-Sortierung funktioniert.
- Noch nicht: Persistenz (Daten weg beim Neustart, Absicht), Detail-Editoren (Tap auf Aufgabe/Notiz öffnet noch nichts), Drag/Resize der Blöcke, echte Voice-Eingabe.
- Workflow bewährt: Datei-Inhalt ins Playground kopieren → ▶ → bei Fehler Screenshot (landet via Sync in daily-swift/).

## Multi-File-Umbau + Aufräumen (2026-06-21 bis 2026-06-23)
- **App von Single-File auf Multi-File-Struktur umgebaut** mit Feature-Ausbau:
  `daily-swift/Daily.swiftpm/Sources/` mit 10 Dateien (~1.500 Zeilen):
  DailyApp, RootView, TodayView, TasksView, NotesView, CalendarView,
  QuickCapture, Models, Store, Theme.
- Repo aufgeräumt: alte Single-File-Version, Specs, Web-Mockups und
  App-Screenshots entfernt — der Swift-Code ist jetzt die einzige Quelle.
- App-Icon auf Sonne geändert.
- GIT-WORKFLOW.md um Git-Konzepte und Branch-Workflow erweitert.

## Stand 2026-07-07
- **GitHub-Actions-CI eingerichtet** (`.github/workflows/swift.yml`):
  Syntax-Check auf Linux bei jedem Push, voller iOS-Build auf macOS bei
  Pull Requests auf main. (Ursprüngliche Template-Version wäre fehlgeschlagen —
  `swift build` im Repo-Root, wo kein Package liegt; repariert.)
- GIT-WORKFLOW.md um Abschnitt **"GitHub richtig nutzen"** erweitert:
  3-Stufen-Plan für Issues, Pull Requests und Project-Board.
- PLAN.md (7-Tage-MVP-Sprint) ist durch die tatsächliche Strategie
  (Web-First → Swift-Portierung, kein Sprint) überholt — Aufgabenplanung
  läuft künftig über GitHub Issues.

## Konsolidierung + Flutter-Aus (2026-08-26)
- **Entscheidung: Daily wird ausschließlich nativ für iOS/iPadOS gebaut.**
  Der Cross-Platform-Ausflug ist beendet — `daily-flutter/` wurde komplett aus
  dem Repo entfernt (Code bleibt über die Git-Historie auffindbar).
  Damit entfallen auch die offenen Android-Themen (Galaxy-S8-/adb-Problem,
  Android-SDK-Setup) — sie sind für das Projekt nicht mehr relevant.
- **Beide offenen Feature-Branches nach `main` gemergt:**
  - `feature/wetter-hero` — Wetter-Hero-Header + Wochendashboard per Swipe (#4, #5)
  - `feature/kalender-drag-drop` — Drag & Drop, Wochen-/Monatsansicht,
    Timebox-Prototyp mit direkter Manipulation (#6)
  - Merge-Konflikt in `TodayView.swift` bewusst zugunsten von main aufgelöst:
    die Long-Press-Sprachaufnahme am Mic-Button bleibt draußen (war Ursache des
    Gesten-Konflikts aus #7), der Wetter-Wochen-Swipe kam dazu.
- **`main` ist ab jetzt wieder der einzige aktuelle Stand** — die gemergten
  Feature-Branches sind lokal und auf GitHub gelöscht, ebenso der verwaiste
  Cloud-Agent-Branch `cursor/setup-cloud-env-ad8f`.
- **README.md angelegt** — Einstieg, Repo-Aufbau, wo welche Datei liegt.
  Vorher hatte das Repo auf GitHub keine Startseite.

## Nächste Schritte
1. **Persistenz** — der Store ist noch komplett in-memory, Daten sind nach
   App-Neustart weg. Wichtigster nächster Schritt (JSON-Datei im
   Documents-Ordner oder SwiftData).
2. Die offenen GitHub-Issues abarbeiten: #2 (KI-Klassifizierung für
   Voice-Capture), #4/#5 (Wetter — Teile sind mit dem Merge erledigt, Issues
   prüfen und ggf. schließen), #6 (Kalender — dito), #7 (Spracheingabe/
   Transkription funktioniert nicht).
3. Weiter offen: Detail-Editoren, Routine-Editor, Abweichungs-Eingabe.
4. Entscheidungen: Wetter-API (Apple WeatherKit vs. Open-Meteo), KI-Backend
   (OpenAI / Claude / on-device).
5. **Zu besprechen:** Umfang des `Anweisungen/`-Ordners — die Dateien
   überschneiden sich teils mit den GitHub-Issues. Klären, was dort bleibt
   (Vision/Konzept/Tagebuch) und was nach GitHub wandert.

## Persistenz eingebaut (2026-08-27)
- **Die App vergisst nichts mehr.** Aufgaben, Notizen, Termine und der Tagesplan
  landen als JSON-Datei (`daily-data.json`) im Documents-Ordner der App und
  werden beim Start wieder geladen. Neue Datei: `Persistence.swift`.
- Die Datei liegt im privaten App-Bereich auf dem Gerät, **nicht** im
  Projektordner: ein Pull in Working Copy überschreibt also nur Code, nie Daten
  — und private Daten landen umgekehrt nie auf GitHub.
- Gespeichert wird gebündelt eine halbe Sekunde nach der letzten Änderung
  (sonst würde das Ziehen eines Kalenderblocks dutzendfach pro Sekunde
  schreiben) und sofort, sobald die App in den Hintergrund geht.
- Beispieldaten erscheinen nur noch beim allerersten Start.
- `id` in den Modellen war `let` — damit hätte Swift beim Laden stillschweigend
  **neue** IDs vergeben. Jetzt `var`, sonst wäre der geplante Geräte-Abgleich
  von vornherein kaputt gewesen.
- Wetter wird bewusst nicht gespeichert: Platzhalter bis zur Wetter-API.
- Eine unlesbare Datei wird nicht gelöscht, sondern als
  `daily-data-defekt-<zeit>.json` beiseitegelegt.

## Geräte-Abgleich: Richtung entschieden (2026-08-27)
Drei Varianten besprochen und in `IDEEN.md` festgehalten. Kurzfassung:
- **Heimnetzwerk/Bluetooth (Multipeer Connectivity) wird gebaut** — kostenlos,
  kein Entwicklerprogramm, Daten bleiben auf den eigenen Geräten.
- **Eigener Server als Briefkasten** — Idee für später; der Hetzner-Server, der
  hier als "wird nicht genutzt" steht, wäre dafür genau richtig.
- **iCloud** — blockiert: kostenlose Apple ID darf iCloud nicht aktivieren, und
  Swift Playgrounds bietet es gar nicht erst an.
- Konflikte ohne KI: verschiedene Einträge werden beide übernommen, beim selben
  Eintrag gewinnt der neuere und der ältere bleibt als Kopie stehen.

## Nächste Schritte (aktualisiert 2026-08-27)
1. Persistenz am iPad testen: etwas anlegen, App komplett schließen, neu öffnen.
2. Am iPad prüfen, ob Swift Playgrounds die Berechtigung "lokales Netzwerk"
   anbietet (Voraussetzung für den Geräte-Abgleich).
3. Geräte-Abgleich über Multipeer Connectivity bauen.
4. Issues #4, #5, #6 prüfen und schließen — die Features sind im Code drin.
5. Weiter offen: echte Kalenderdaten statt `day: 0-6`, Detail-Editoren,
   Routine-Editor, Wetter-API, KI-Klassifizierung (#2).

## Spracheingabe wird eingeordnet (2026-08-27, Issue #2)
- Bisher landete jede Schnellerfassung als Notiz (`// TODO: echte Klassifizierung`).
  Jetzt entscheidet `CaptureClassifier.swift` aus dem Text selbst, ob daraus
  Aufgabe, Termin oder Notiz wird — und liest bei Terminen Tag, Uhrzeit und
  Dauer gleich mit heraus.
- Regeln statt KI: läuft sofort, ohne Internet, ohne API-Schlüssel. Falls das
  später ein Sprachmodell übernehmen soll, ist `classify()` die einzige Stelle,
  die getauscht werden muss. Damit ist die offene Entscheidung "KI-Backend"
  für dieses Feature erst mal vom Tisch.
- Die Einordnung läuft bei jeder Textänderung, nicht mehr beim Öffnen (vorher
  gab es zu dem Zeitpunkt noch gar keinen Text). Ein Fingertipp auf die
  Kategorie schaltet die Automatik für diese Eingabe ab.
- Aufgaben bekommen den erkannten Zeitpunkt statt hart "heute".
- Geprüft: 14 Beispielsätze, alle richtig eingeordnet. Da hier kein Swift läuft,
  wurde die Regel-Logik dafür in Python nachgebaut — das prüft die Regeln,
  nicht den Swift-Code. Der echte Test ist das Ausprobieren am iPad.

## Abgleich zwischen Geräten: geparkt (2026-08-27)
Rico: zu viele offene Punkte gleichzeitig, erst mal ruhen lassen. Die drei
Varianten stehen ausgearbeitet in IDEEN.md. Persistenz wurde am iPad bestätigt
(Notiz angelegt, App geschlossen, wieder geöffnet — Notiz noch da).
Fokus liegt jetzt auf der App selbst: UI-Funktionen und Spracheingabe.

## Variante A — Skript-Briefing (2026-09-12)
- Branch/PR: Morgenbriefing **v0 als reines Skript** (Store + EventKit + Wetter-Platzhalter → deutscher Template-Text). Kein API-Key, kein Cloud.
- Optional v1: Foundation Models formuliert Bullets nur **async** um, Fallback bleibt Template.
- Capture-Hot-Path unverändert lokal: Apple Speech (On-Device-Flag + Alternativ-Lesarten), Regeln + SmartCapture optional/async — Speichern wartet nie aufs Modell.
- Bewusst **nicht** drin: Desertant Voz, Cloud-LLM im Capture.
- Hinweis: Nocturne-PR #14 ändert `TodayView` stark — Variante A basiert auf `main`; Briefing-Logik steckt in eigenen Dateien (`MorningBriefing.swift`, `EventKitBridge.swift`), damit Merge später sauber bleibt.
- **Pause-Wipe / Commit-Store (Retest):** Transkript akkumuliert über Pausen (`finalizedPrefix` + Partial). Splitter nur inhaltlich. Fertige Draft-Karten landen im **Commit-Store** (stabile ID + Rohtext); UI liest fertige Karten nur daher — nie aus SFSpeech-Buffer. Refiner async pro Segment. Kein Silence-Commit. Morgenbriefing ausgeblendet.

### Context-Boxes (2026-09-13)
- Architektur: **Splitter → BoxRouter (open/extend/retarget) → sticky Boxes → Refiner/AI-Routing async**.
- Typen sind **provisorisch** (schwache Signale): keine harten Regeln „Uhrzeit ⇒ Termin“ / „kaufen ⇒ To-Do“. Notiz mit Uhrzeit bleibt Notiz; To-Do darf „morgen …“.
- Bias: bei Themenwechsel **lieber neue Box**; Rückkehr („noch was zum Termin…“) hängt an **früherer** Box.
- Deterministischer Check: `python3 daily-swift/tools/test_capture_split.py` (Segment + Box-Szenarien).
- Retest iPad: Termin+Detail → 1 Karte; Termin+Todo → 2; wake/Saskia/Chores → ~4; Filler weg; Speichern multi-item.

### Multi-Item-Capture — Soll-Beispiele (Splitter)
Deterministischer Check: `python3 daily-swift/tools/test_capture_split.py`

| Gesprochen / Text | Erwartete Segmente |
|---|---|
| „Bananen kaufen und dann morgen mit Saskia um 13 Uhr in den Park“ | 1) To-Do „Bananen kaufen“ 2) Termin „…Saskia…13 Uhr…Park“ |
| „Bananen kaufen außerdem morgen mit Saskia um 13 Uhr…“ | 2 Segmente (Cue „außerdem“) |
| „Bananen kaufen morgen mit Saskia um 13 Uhr in den Park“ | 2 Segmente (Typwechsel Aufgabe→Termin, auch ohne „und dann“) |
| „Milch holen und dann Arzttermin morgen um 10 Uhr“ | To-Do + Termin |
| „Arzttermin morgen um 10 Uhr“ | 1 Termin (kein Fehl-Split) |

Retest iPad: eine Mic-Session, beide Karten sticky, Speichern legt **beide** an.

## Wichtige Constraints
- Rico ist Swift-Anfänger (kennt Python/Git-Basics)
- Daten bleiben lokal (Privacy-First)
- Entwicklung/Test direkt auf dem iPad (Swift Playgrounds + Working Copy), kein Xcode nötig
- **Hot-Path ohne Denkpause:** Mic, Speichern und UI-Update warten nie auf Modell oder Netz.
