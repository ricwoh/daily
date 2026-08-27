# Daily – Ideen-Sammlung

Roher Brainstorming-Ordner. Nicht alles muss umgesetzt werden – wir priorisieren morgen.

## Kern-Funktionen (wahrscheinlich MVP)
- [ ] Tagesansicht: heute, was steht an?
- [ ] To-Do-Liste mit Datum + Priorität
- [ ] Eigene Kalender-Einträge anlegen
- [ ] iOS-Kalender lesen (EventKit, read-only erstmal)
- [ ] Notizen-Bereich (eigene, nicht Apple-Notizen)
- [ ] KI-Briefing: "Was steht heute an?" – generiert Zusammenfassung

## Erweiterungen (nach MVP)
- [ ] Schreibzugriff auf iOS-Kalender
- [ ] iOS-Erinnerungen lesen + schreiben
- [ ] Wöchentliche Zusammenfassung
- [ ] Wiederkehrende Aufgaben
- [ ] Push-Notifications (braucht ggf. bezahlten Account)
- [ ] Spracheingabe (Whisper/Apple Diktat) für To-Dos
- [ ] Health-Daten anbinden (Schlaf, Schritte als Kontext für Briefing)
- [ ] Wetter im Briefing
- [ ] iPad-optimierte Ansicht (Split-View)

## KI-Ideen
- Tägliches Briefing am Morgen: Plan, Prioritäten, Wetter, Termine
- Abend-Reflexion: Was wurde geschafft, was fehlt morgen?
- Slot-Vorschläge: "Du hast Lücke 14-16h, soll ich Aufgabe X dort einplanen?"
- Natural-Language-Eingabe: "Morgen 10 Uhr Zahnarzt" → richtig parsen
- Wöchentlicher Rückblick

## Bewusst ausgeschlossen
- ❌ Cloud-Sync mit Notion/Google Calendar (Komplexität, Privacy)
- ❌ Apple-Notizen-Integration (technisch nicht möglich)
- ❌ Multi-User / Teilen
- ❌ Make/Zapier-Integrationen
- ❌ Web-Frontend

## Offene Design-Fragen (morgen besprechen)
- KI lokal (Apple Intelligence) oder Cloud (OpenAI/Claude API)?
- Datenmodell: SwiftData (modern) vs. CoreData (etabliert)?
- Wie sieht der Onboarding-Flow aus?
- Dunkler/heller Modus oder beide?
- Welche Akzentfarbe?

## Geräte-Abgleich iPhone ↔ iPad (Stand 2026-08-27)

Drei Wege, um Aufgaben/Notizen/Termine zwischen den Geräten aktuell zu halten.
Entschieden: **Variante 1 zuerst**, die anderen bleiben als Idee liegen.

### 1. Heimnetzwerk / Bluetooth — WIRD GEBAUT
Beide Geräte in Reichweite, Abgleich per Knopfdruck (Apple-Baukasten
*Multipeer Connectivity*: findet Geräte über WLAN oder Bluetooth automatisch).

- Kostenlos, kein Apple-Entwicklerprogramm nötig
- Daten verlassen nie die eigenen Geräte — passt zu "lokal" aus ZIEL.md
- Beide Apps müssen gleichzeitig offen sein
- Offen: ob Swift Playgrounds die Berechtigung "lokales Netzwerk" anbietet
  (2-Minuten-Prüfung am iPad)
- Rico: "reicht wahrscheinlich in 99 % der Fälle, das Handy ist ja eh dabei"

### 2. Eigener Server als Briefkasten — Idee für später
Gerät A legt Änderungen auf dem Hetzner-Server ab, Gerät B holt sie beim
nächsten App-Start. Funktioniert über beliebige Entfernung und ohne dass
beide gleichzeitig online sind.

- Der Server, der in STATUS.md als "wird nicht genutzt" steht, wäre dafür ideal
- Kostenlos nutzbar, läuft in Swift Playgrounds (nur normaler Internetzugriff)
- Vorteil gegenüber iCloud: auch Nicht-Apple-Geräte könnten mitmachen
- Kursänderung gegenüber ZIEL.md ("Daten bleiben lokal") — Daten sollten
  verschlüsselt abgelegt werden, dann liegt beim Server nur Buchstabensalat
- Kein Aufwecken schlafender Geräte ohne bezahlten Account: abgeglichen wird
  beim Öffnen der App

### 3. iCloud — Idee, aktuell blockiert
Wäre die bequemste Lösung, scheitert aber zweifach:

- Kostenlose Apple ID darf iCloud nicht aktivieren (braucht 99 USD/Jahr)
- Swift Playgrounds bietet iCloud gar nicht erst an → Umzug nach Xcode nötig
- Erst wieder interessant, wenn die App täglich genutzt wird und der
  bezahlte Account ohnehin ansteht

### Was passiert bei einem Konflikt?
Kein KI-Zusammenführen. Verschiedene Einträge werden einfach beide übernommen
(wie bei Git, wenn unterschiedliche Dateien geändert wurden). Nur wenn
derselbe Eintrag auf beiden Geräten geändert wurde: neuere Version gewinnt,
ältere bleibt als Kopie daneben stehen. Es geht nichts verloren.
Ein kleines lokales KI-Modell (Apple Intelligence) könnte diese eine Stelle
später übernehmen — braucht aber ein neues Gerät und lohnt vorerst nicht.
