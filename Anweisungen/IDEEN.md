# Daily – Ideen-Sammlung

Roher Brainstorming-Ordner. Nicht alles muss umgesetzt werden – wir priorisieren morgen.

## Kern-Funktionen (wahrscheinlich MVP)
- [ ] Tagesansicht: heute, was steht an?
- [ ] To-Do-Liste mit Datum + Priorität
- [ ] Eigene Kalender-Einträge anlegen
- [ ] iOS-Kalender lesen (EventKit, read-only erstmal) — **Variante A: Lesen für Briefing verdrahtet (PR)**
- [ ] Notizen-Bereich (eigene, nicht Apple-Notizen)
- [x] KI-Briefing: "Was steht heute an?" – **v0 Skript-Template lokal** (Prosa optional on-device)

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
- Tägliches Briefing am Morgen: Plan, Prioritäten, Wetter, Termine — **v0 Skript gebaut; Cloud bewusst später**
- Abend-Reflexion: Was wurde geschafft, was fehlt morgen?
- Slot-Vorschläge: "Du hast Lücke 14-16h, soll ich Aufgabe X dort einplanen?"
- Natural-Language-Eingabe: "Morgen 10 Uhr Zahnarzt" → richtig parsen
- Wöchentlicher Rückblick

## Bewusst ausgeschlossen (Stand Variante A)
- ❌ Desertant **Voz** für Live-Capture
- ❌ Cloud-LLM im Capture-Hot-Path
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

## Schnellerfassung als kurzes Gespräch (Stand 2026-08-27)

Rico beim Testen: Spracherkennung läuft zuverlässig, aber das Erfassen soll
sich mehr wie ein Dialog anfühlen — Vorbild ChatGPT-Sprachmodus und Todoist.

### Live-Vorschau — GEBAUT
Beim Sprechen steht oben im Sheet, was daraus wird: Typ, Titel, Datum/Uhrzeit.
Man sieht sofort "so wird's aussehen" und kann vor dem Sichern korrigieren.

### Rückfrage bei echter Mehrdeutigkeit — Idee
Nur wenn die App wirklich nicht entscheiden kann, eine kurze Auswahl anbieten
statt still zu raten:
- "nächsten Dienstag" → zwei Datumsvorschläge zum Antippen
- schlecht verstandenes Wort → zwei, drei Alternativen ("Eier" / "Eyer" / …),
  dazu die Alternativen, die die Spracherkennung ohnehin mitliefert
  (`SFSpeechRecognitionResult.transcriptions` jenseits von `bestTranscription`)
Wichtig laut Rico: Rückfragen nur, wenn sie **wirklich nötig** sind — nicht
bei jedem Satz, sonst nervt es mehr als es hilft.

### Gesprochene Rückmeldung — Idee
Wenn das iPad ohnehin laut ist: die Rückfrage vorlesen lassen
("Meinst du Eier?"), damit man freihändig antworten kann. Über `AVSpeechSynthesizer`,
kostet nichts extra. **Muss abschaltbar sein** — als Schalter in den
Einstellungen, Standard vermutlich aus.

### Mehrere Einträge aus einem Redefluss — GEBAUT (regelbasiert)
Einmal alles reinsprechen, die App legt daraus mehrere Aufgaben, Termine und
Notizen auf einmal an. Getrennt wird an Satzzeichen (falls die Spracherkennung
welche liefert) und sonst an eindeutigen Einleitungen: "Notiz an mich",
"ich bin verabredet", "außerdem", "und dann", "erinnere mich", "Termin mit" …

Bewusst NICHT getrennt wird an Allerweltswörtern wie "noch" — das steht viel zu
oft mitten im Satz und würde alles zerhacken.

Grenze der Methode: wer ohne solche Einleitungen durchspricht, bekommt weiter
einen einzigen Eintrag. Genau hier wäre ein kleines Sprachmodell klar besser,
weil es die Absichten am Sinn erkennt statt an Signalwörtern. Apple liefert
seit iOS 26 ein Modell direkt auf dem Gerät mit (kostenlos, offline) — braucht
aber ein Apple-Intelligence-fähiges Gerät. Wäre der nächste Ausbauschritt.

### Kurzbefehl von außerhalb der App — Idee für später
Erfassen per iOS-Kurzbefehl, ohne die App zu öffnen. Dann aber ohne
Live-Vorschau — deshalb soll der Weg in der App der bequemere bleiben.

## Verstehen ohne KI — Apples Sprachwerkzeuge (2026-08-27)

Rico: "Wie hat man's damals gemacht, bevor's KI gab? Irgendwie muss man doch
auch Schlauigkeit ohne KI hinbekommen." — Ja, und Apple liefert die mit.
Beides läuft offline, auf jedem Gerät, **ab iOS 12**, ohne Apple Intelligence.

### Eingebaut
- **`NSDataDetector`** versteht Datums- und Zeitangaben in normalem Deutsch.
  Bestimmt jetzt den Tag eines Termins. Die Uhrzeit setzen weiter unsere
  eigenen Regeln, weil die auf "halb 3" und "um 8 abends" geprüft sind.
- **`NLTagger`** sagt für jedes Wort die Wortart. Damit zählen auch Verben,
  die auf keiner handgepflegten Liste stehen — sowohl beim Erkennen einer
  Aufgabe als auch beim Trennen am Typwechsel.
- Neue Faustregel für Aufgaben: Verb in Grundform **und kein gebeugtes
  Hilfsverb** im Satz. "Milch besorgen" ist eine Aufgabe, "Das Buch war gut"
  nicht — obwohl beide ein Verb enthalten.

### Grundsatzentscheidung (Rico)
Die App muss **ab iOS 18 auf alten Geräten** laufen. Ein Sprachmodell kommt
höchstens als Zugabe dazu, die sich einschaltet, wenn das Gerät sie hergibt —
nie als Voraussetzung. Später ist ein kompletter Umstieg auf iOS 26 denkbar,
aber erst wenn genug Geräte so weit sind.

### Apple Intelligence als Zugabe — GEBAUT (2026-08-27), Test steht aus
`FoundationModels` (iOS 26, Apple-Intelligence-Gerät) wäre für das Zerlegen
eines Redeflusses in Absichten deutlich besser als Regeln — genau der Fall,
an dem die Regeln heute scheitern. Ricos iPad Air M2 könnte es.
Umgesetzt in `SmartCapture.swift`, dreifach abgesichert, damit iOS 18 nicht
bricht: `#if canImport(FoundationModels)` fängt alte SDKs, `@available(iOS 26)`
alte Systeme, die `availability`-Prüfung abgeschaltete oder zu alte Geräte.
Greift eines davon, liefert SmartCapture nil und die Regeln übernehmen.

Ablauf im Sheet: Regeln antworten sofort, damit nie ein leeres Feld dasteht.
Nach 0,9 s Pause schaut das Gerätemodell nochmal drüber und ersetzt das
Ergebnis, falls es etwas liefert. Jede Textänderung verwirft die laufende
Anfrage. Eine Fußzeile zeigt beim Testen, welcher Weg gegriffen hat.

Noch offen: **Lässt Swift Playgrounds `import FoundationModels` zu?** Das ist
die eigentliche Unbekannte — die CI baut mit Xcode, nicht mit Playgrounds.

### Was auch die besten Regeln nicht retten
Im Test vom 2026-08-27 hieß "Dienstag" viermal "im Dienst" — die
Spracherkennung selbst hatte es verstümmelt. Kein nachgelagerter Algorithmus
kann das reparieren. Hier hülfe nur, die Alternativvorschläge der
Spracherkennung anzubieten (siehe "Rückfrage bei echter Mehrdeutigkeit").
