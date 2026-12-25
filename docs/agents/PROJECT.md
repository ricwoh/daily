# Aufbau und Entscheidungen

## Aufbau (`daily-swift/Daily.swiftpm/`)

| Bereich | Dateien |
|---|---|
| Einstieg, Tabs | `DailyApp`, `RootView`, `Theme` |
| Daten | `Models`, `Store`, `Persistence` |
| Ansichten | `TodayView`, `CalendarView`, `TimeboxPrototypeView`, `TasksView`, `NotesView` |
| Schnellerfassung | `QuickCapture`, `CaptureClassifier`, `LanguageTools`, `SmartCapture` |
| Briefing, Mitteilungen | `Briefing`, `BriefingCard`, `Notifications` |
| Apple-Kalender | `SystemCalendar` |
| Notiz-Tags | `TagCompletion`, `TagSuggestions` |

## Entscheidungen

- **Nur nativ für iOS/iPadOS.** Web-Prototyp und Flutter-Versuch sind entfernt.
- **Regeln zuerst, KI als Zugabe.** Erfassung und Briefing funktionieren ohne Modell und
  offline. Apple Intelligence formuliert oder zerlegt nur, wenn das Gerät es kann
  (`canImport`, `@available`, Verfügbarkeitsprüfung). Nennt das Modell eine Uhrzeit, die nicht
  in den Fakten steht, wird seine Antwort verworfen.
- **Briefing und Notizen:** Nur `#heute` (Inhalt) und `#briefing` (Tonfall) fließen ein.
- **Kein sichtbares „KI war hier“** in der Oberfläche.
- **Speichern** als `daily-data.json` im Documents-Ordner der App. Eine unlesbare Datei wird
  beiseitegelegt, nicht gelöscht. Wetter wird nicht gespeichert.
- **Apple-Daten** werden bei jedem Öffnen frisch gelesen, nie gespeichert oder verändert.
- **Mitteilungen** plant das Gerät selbst; iOS erlaubt höchstens 64 geplante je App.
- **Spracherkennung bleibt Apple Speech** (Deutsch, zeigt Text schon beim Sprechen).
  Desertant Voz verworfen: kein Live-Text, großer Download, Nutzungs-Telemetrie.
- **Geräte-Abgleich (geparkt):** Falls, dann zuerst direkt zwischen den Geräten
  (Multipeer Connectivity). Konflikt: neuerer Eintrag gewinnt, älterer bleibt als Kopie.
  iCloud geht mit kostenloser Apple-ID nicht.

## Stolperfallen

- Mikrofon und Spracherkennung sind **zwei getrennte Erlaubnisse**; beide vor dem Start der
  Aufnahme anfragen, sonst läuft sie stumm.
- Der Mikrofon-Knopf hat nur eine Geste. Zusätzlicher Long-Press hat den Tipp verschluckt.
- `id` in gespeicherten Modellen muss `var` sein, sonst vergibt das Laden neue IDs.
- Kalendertermine haben nur einen Wochentag (`day`, 0 = Montag), kein Datum.
- Die Info.plist wird im Workflow nachgepatcht (Vollzugriff-Texte für Kalender und
  Erinnerungen); in Swift Playgrounds fehlt dieser Schritt.
- Die CI baut mit Xcode. Ob Swift Playgrounds dasselbe übersetzt, zeigt nur das iPad.

## Geparkte Ideen

- Schnellerfassung: Rückfrage nur bei echter Mehrdeutigkeit (auch mit den Alternativen der
  Spracherkennung), Rückfrage vorlesen (abschaltbar), iOS-Kurzbefehl.
- Routine-Editor, Eingabe von Abweichungen, Abend- und Wochenrückblick, Kalender-Abos (ICS).

## Nicht übernommene Versuche (Zweige auf GitHub)

- `cursor/nocturne-daily-design-c688`: neues Design (PR #14, geschlossen).
- `cursor/variant-a-script-first-9049`: Morgenbriefing per Skript und Zerlegen langer
  Aufnahmen in einzelne Karten (PR #16, geschlossen).
