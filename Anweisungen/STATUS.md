# Daily – Status

**Stand: 2026-08-09 — Flutter-Skelett gebaut, Architektur-Fragen offen**

## Session 2026-08-09
- Flutter-Toolchain auf Arch Linux eingerichtet (fvm, Android Studio, Zed mit Dart-LSP)
- Neuer Ordner `daily-flutter/` im Repo: reduziertes Grundgerüst (Provider-Store, 4 Tabs Heute/Kalender/Aufgaben/Notizen), bewusst KEIN 1:1-Port der komplexen Swift-Kalender-Drag&Drop-Logik — Rico will das Design ohnehin in Figma neu machen
- Aktuell nur In-Memory, KEINE lokale Persistenz — Daten gehen beim Neustart verloren (Absicht für dieses Skelett)
- Noch offen: Android SDK Setup (Android Studio Wizard), iPad-Test am Mac, `daily-flutter` noch nicht committed
- Architektur-Ideen besprochen (Sync ohne Account nach Brave-Vorbild über Hetzner-Relay, KI-Backend via dünnem API-Vermittler, Per-OS-UI erst nach Redesign) — **noch keine finale Entscheidung**, nächste Session dazu
- Android-Setup nachgezogen: `android-udev`-Paket installiert, User zu `adbusers`-Gruppe hinzugefügt, `ANDROID_HOME` in `.bashrc` gesetzt — SDK selbst ist komplett (Lizenz akzeptiert, platform-tools da)
- **Offen: Testgerät Samsung Galaxy S8 wird von `adb` nicht erkannt.** USB-Kabel überträgt nachweislich Daten (KDE-MTP-Handshake kommt zustande, auch wenn er selbst mit Fehler abbricht — das ist Dolphin/Solid, nicht adb). Debugging-Autorisierung wurde mehrfach zurückgesetzt ("Autorisierungen widerrufen"), Popup erscheint aber nicht zuverlässig auf dem Handy. Nächste Schritte beim nächsten Versuch: (1) Handy komplett neu starten, (2) `adb devices` direkt nach Reboot+Einstecken prüfen bevor irgendein MTP-Popup dazwischenkommt, (3) falls weiter nichts: `adb tcpip` casehalber recherchieren oder alternative USB-Buchse/Hub am PC testen. Linux-Desktop-Test lief einwandfrei, das Android-Problem ist rein Hardware/Verbindungs-Ebene, kein Flutter-Problem.

## Frühere Discovery-Phase (Stand 2026-05-20)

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

## Wichtige Constraints
- Rico ist Swift-Anfänger (kennt Python/Git-Basics)
- 7-Tage MVP-Sprint ist ambitioniert, MVP klein halten
- Daten bleiben lokal (Privacy-First)
