# Daily – Konzept (Discovery-Stand 2026-05-20)

Lebendiges Dokument. Wird mit jeder Discovery-Runde erweitert.

## Kernphilosophie
**Jede Sekunde durchgeplant.** Vom Aufstehen bis Schlafengehen.
Chillen, Sport, Aufgaben, Schule, Beruf — alles sind Blöcke im Tagesplan.
Ziel: nie der Moment "ich hab Langeweile, ich öffne TikTok".

## Dashboard (Hauptbildschirm beim App-Öffnen)
- **Wetter** prominent oben
- **Kleidungsempfehlung** basierend auf Wetter ("heute Jacke + Mütze")
- **Heute-Plan**: kompletter Tagesablauf, To-Dos mit Uhrzeit
- **1-2 flexible Tages-To-Dos**: auswählen + abhaken (Tag bleibt anpassbar)
- **Direkt-Bearbeitung im Dashboard**: Aufgaben tauschen ohne Detail-Screen

## Tagesplan-Visualisierung
- **Modulare Termin-Boxen**
  - Drag (verschieben)
  - Resize (Dauer ändern)
  - Neu anordnen per Geste

## Navigation (Gesten-First, Tab-Bar evtl. optional)
- **Instagram-Vorbild**: App-Start zeigt sofort Dashboard ("Daily Feed")
- **Haupt-Gesten** (vom Dashboard aus):
  - **Swipe links** → Notizen
  - **Swipe rechts** → Kalender
  - **Swipe nach oben** (wie Safari-Tab neu laden) → To-Dos
  - Alternative für To-Dos: ggf. doppelt nach links swipen (noch offen)
- Tab-Bar unten wahrscheinlich auch, aber Reihenfolge offen
- Unsicher: ob To-Dos + Notizen ggf. zusammengelegt werden
- Prinzip: **kein Rumklicken, kein Rumfriemeln** — ein Swipe = am Ziel

## Schnellerfassung (Voice-First)
- **Mikrofon-Button**:
  - Nur auf Dashboard-Seite, unten mittig
  - Schlicht, **daumengroß** (ca. 1,5–2 cm Durchmesser)
  - **Versteckt sich beim Scrollen nach unten**, hovert wieder rein beim Hoch-Scrollen (raus/rein nach unten)
- **Reinsprechen** → Transkription → Kategorie wählen (To-Do / Termin / Notiz / …)
- **Swipe links auf Mic** = Audio-Modus
- **Swipe rechts auf Mic** = Tipp-Modus
- Use Case: "Ich muss noch T-Shirts kaufen" → landet als To-Do
- Erscheint am gleichen oder nächsten Tag im Dashboard

## Funktionen-Übersicht (Stand jetzt)
| Bereich | Pflicht | Bonus |
|---|---|---|
| Dashboard mit Wetter+Plan | ✅ | |
| Kleidungsempfehlung | ✅ | |
| Modulare Drag-Resize-Boxen | ✅ | |
| Voice-Eingabe + Transkription | ✅ | |
| Tipp-Eingabe (Swipe rechts) | ✅ | |
| To-Dos mit Uhrzeit | ✅ | |
| Eigener Kalender | ✅ | |
| iOS-Kalender lesen | ❓ | wahrscheinlich |
| KI-Tagesplan-Generator | ❓ | offen |
| Notizen-Bereich | ❓ | offen |
| Abend-Reflexion | | später |
| Wöchentliche Sicht | | später |

## App-Struktur: All-in-One mit Swipe-Navigation
Eine App, drei Bereiche unter einem Dach (Instagram-artige Swipe-Navigation):
- **Dashboard** (Heute, voll: Wetter + Outfit + komplette Tages-Timeline + flexible To-Dos)
- **Kalender** (eigener, **Wochensicht** als Hauptmodus — Tagessicht ist das Dashboard)
- **To-Dos** (Inbox-Pool, Voice-Eingänge, Wochen-Sicht)
- **Notizen** (eigener Bereich, im Stil Apple Notes)

Wechsel zwischen Bereichen muss **intuitiv + schnell** sein (Swipe / Tab-Bar).

iOS-Kalender lesen: **nicht in V1** — wurde bewusst nicht gewählt.

### Aufgabentrennung Dashboard ↔ Kalender (entschieden 2026-05-20)
- **Dashboard** = heute, volle Timeline, Quick-Edit, Mic-Button.
- **Kalender-Tab** = Wochensicht (5-7 Tage parallel), Drag/Resize, größere Planungs-Eingriffe.
- Keine Doppelung der Tages-Timeline.

## Datenquellen für Plan-Erzeugung
Skript + KI nutzen vier Quellen:
1. **Wochen-Routine** (Schema: Schule Mo-Fr 8-12, Sport Di+Do 17h, Schlaf 23h, …) — Hauptquelle fürs Skript
2. **Eigener Kalender** (Termine, fix oder modular)
3. **To-Dos** (Inbox-Pool, oft per Voice eingesprochen) — füllen freie Slots
4. **Notizen** — **nicht** primäres Futter, aber KI kann darauf zugreifen wenn User danach fragt ("erinnere mich, was ich über X notiert habe")

### Rolle der Notizen
- Eigenständiger Wert für Rico (wie Apple Notes — schöner Notizblock)
- KI kann **lesen und auf Anfrage zitieren** ("zeig mir, was ich zu Deep Work notiert hatte")
- KI **füttert sich nicht aktiv** aus Notizen für die Tagesplanung

### Lernendes Profil
- Onboarding setzt Basis (Schlafzeiten, Wochenroutine, wichtige Termine)
- Button "Hilf der KI dich besser kennenzulernen" → KI stellt Fragen → speichert ins Gedächtnis
- Wächst aus Korrekturen + expliziten Antworten

## Planungs-Logik (entschieden 2026-05-20)
**Skript-First, KI als Ausnahme-Handler.**

### Skript (Routine-Maschine)
- Standard-Wochenplan als Regel-Schema (z.B. Mo-Fr 8-12 Schule, Di+Do 17h Sport, Schlaf 23h)
- Läuft deterministisch, baut nachts (oder beim ersten Öffnen) den Tagesplan aus:
  - Wochenroutine
  - Fixe Kalender-Einträge
  - Pool offener To-Dos in freien Slots
- Solange alles normal läuft: **keine KI nötig**, kein LLM-Call.

### KI (greift nur bei Abweichungen)
- "Schule fällt morgen aus" → KI plant die freien Stunden um
- "Du hast Block überzogen" → KI schiebt nachfolgende Blöcke
- "Neuer Spontan-Termin reingekommen, wo einpassen?" → KI findet Slot
- "To-Do-Pool zu groß, was Priorität?" → KI gewichtet
- **Im Hintergrund.** Kein UI-Badge "🤖 KI war hier".

### Beim App-Öffnen
- **Tag steht fertig.** Kein "Plan generieren"-Button, kein Warten.
- Manuelle Korrektur jederzeit möglich, 2-3 Klicks reichen.

### KI lernt
- Aus Korrekturen ("verschiebt Sport immer auf morgens")
- Aus expliziten Anweisungen ("plan mir morgens immer 30 min Lernen")
- Implementierung (vorläufig): Kontext-Profil im LLM-Prompt, wächst aus Korrekturen+Anweisungen (kein Fine-Tuning)

## Interaktions-Regeln (entschieden 2026-05-20, Feedback-Runde)

### Tagesplan-Blöcke (Heute)
- **Tap** = Editor öffnen (Titel/Zeit/Kategorie). KEIN Löschen per Tap.
- **Long-Press** = Wackel-Edit-Modus (wie Apple Home-Screen).
  - Im Edit-Modus: Abstand zwischen Blöcken wird erweitert (visueller Hinweis).
  - Minus-Eck oben links pro Block zum Löschen.
  - Drag verschiebt den Block (Reihenfolge ändern).
  - "Fertig"-Bar oben zum Beenden.

### Aufgaben (Pool und Heute)
- **Tap** = Editor (Titel/Wann/Priorität).
- **Swipe nach links** (über Threshold ~100 px) = löschen.
- **Swipe nach rechts** = "wichtig" markieren / entmarkieren. Wichtige Aufgaben werden links mit Akzent-Strich + Ausrufezeichen markiert und zuerst sortiert.
- **Neue Aufgabe**: Modal fragt Wann (heute/diese-woche/nächste-woche/flexibel) und Priorität (normal/wichtig).

### Notizen
- **Tap** = Editor (Titel + Body). Jeder Tap erhöht `useCount`.
- **Long-Press** = Action-Sheet (Bearbeiten / Archivieren / Löschen).
- Zwei Ordner: **Aktuell** (häufig genutzt) und **Archiv** (selten).
- Sortierung innerhalb des Ordners: nach `useCount` absteigend. Notizen mit `useCount > 8` bekommen "häufig"-Badge.

### Wetter
- Mini-Pager auf der Heute-Seite: heute + 6 Folgetage horizontal swipebar.
- Outfit-Vorschlag wechselt mit dem ausgewählten Tag.
- KEINE Tage in der Vergangenheit.

### Kalender (Wochensicht)
- Orientierung an Proton Calendar: schlicht, direkt-eintragbar.
- **Tap auf leeren Slot** in einer Tages-Spalte = neuer Termin (Modal mit Tag/Zeit/Dauer/Kategorie).
- **Tap auf Termin** = Detail/Edit.
- **Externe Kalender abonnieren** (ICS-URL): per "Abos"-Button in der Nav-Bar. Eingeblendete Termine bekommen einen gestrichelten linken Rand zur Unterscheidung.

## Offene Fragen (nächste Discovery-Runde)
- **Routine-Editor**: wie pflegt Rico den Wochenplan? Eigener Settings-Screen? Editor mit Drag-Resize wie Kalender?
- **Abweichungs-Trigger**: wie meldet Rico "Schule fällt aus"? Per Voice, per Kalender-Override, per Toggle in Wochensicht?
- **Skript-Laufzeit**: läuft das Skript nachts (background task) oder lazy beim ersten Öffnen?
- **Wetter-API** (Apple WeatherKit? Open-Meteo?)
- **KI-Backend** (OpenAI / Claude / on-device)
- **Voice→Kategorie**: wie wird die Voice-Transkription erkannt → richtige Kategorie (To-Do/Termin/Notiz)? Manuell-Picker im Mockup vorhanden, aber automatisch ist offen.
- **Onboarding-Flow** für Routine + KI-Lernprofil
- **Filter-Funktion** auf Aufgaben-Tab (UI vorhanden, Logik fehlt)
- **Monats-/Tagesansicht** im Kalender-Tab (Segment-Control vorhanden, nur Wochensicht funktional)
