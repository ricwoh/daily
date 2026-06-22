# Git-Workflow für Daily

Diese Datei erklärt, wie wir an der Daily-App zusammenarbeiten — verständlich,
ohne Vorwissen. Repo: **github.com/ricwoh/daily** (privat).

## Das Grundprinzip

**GitHub ist der zentrale Speicher in der Cloud** — die „Wahrheit".
Davon gibt es zwei Arbeitskopien:

- **Rechner (Linux)** — wo Claude + Codex arbeiten
- **iPad** — Working Copy + Swift Playgrounds

Zwei Vokabeln reichen im Alltag:

- **Pull** = neuesten Stand aus der Cloud *herunterladen*
- **Push** = eigene Änderungen in die Cloud *hochladen*

> **Goldene Regel:** *Vor* dem Arbeiten **pullen**, *nach* dem Arbeiten **pushen**.
> Wenn beide Seiten das einhalten, gibt es nie Konflikte.

## iPad einrichten (einmalig)

1. **Working Copy** öffnen → **`+`** → **Clone repository**
2. Working Copy mit GitHub verknüpfen, falls nötig:
   Zahnrad → *Repository Hosting* → *GitHub* → anmelden als `ricwoh`
3. Repo **`ricwoh/daily`** auswählen und klonen
4. App öffnen: **Dateien-App** → Speicherort *Working Copy* →
   `daily-swift/Daily.swiftpm` antippen → öffnet in Swift Playgrounds.
   Änderungen landen direkt im Repo.

## Täglicher Rhythmus

### Wenn Claude/Codex etwas geändert hat
1. Claude sagt: „gepusht"
2. Am iPad in Working Copy: **Pull** (Pfeil-nach-unten)
3. In Swift Playgrounds weiterarbeiten

### Wenn du am iPad gearbeitet hast
1. In Working Copy: **Commit** (Häkchen, kurze Nachricht schreiben)
2. Dann **Push** (Pfeil-nach-oben)
3. Claude Bescheid geben → Claude pullt auf dem Rechner

> **Wichtig:** Nicht gleichzeitig auf beiden Seiten dieselbe Datei ändern.
> Solange wir abwechseln, bleibt alles einfach.

## Mini-Glossar (für die Kommandozeile am Rechner)

| Befehl | Bedeutung |
|---|---|
| `git status` | Was habe ich geändert? |
| `git pull` | Neuesten Stand aus der Cloud holen |
| `git add -A` | Alle Änderungen zum Speichern vormerken |
| `git commit -m "Text"` | Vorgemerkte Änderungen als Schnappschuss sichern |
| `git push` | Schnappschüsse in die Cloud hochladen |
| `git log --oneline` | Liste aller bisherigen Schnappschüsse |

In Working Copy am iPad brauchst du keine Befehle — dort sind das Knöpfe
(Pull / Commit / Push).

## Was tun bei einem Konflikt?

Passiert nur, wenn beide Seiten dieselbe Stelle gleichzeitig geändert haben.
Kein Drama — einfach Claude Bescheid geben, dann lösen wir das gemeinsam auf.

---

## Git-Konzepte kurz erklärt

**Was ein Branch ist**
Eine parallele Zeitlinie deines Projekts. Alle Dateien sind dabei, aber Änderungen auf diesem Branch berühren keinen anderen.

**main**
Der Haupt-Branch — der saubere, funktionierende Stand des Projekts. Hierauf landet alles, was fertig und getestet ist.

**origin/main**
Die Spiegelung von main auf GitHub. Wird aktualisiert wenn du pushst oder pullst — zeigt dir „so sieht GitHub gerade aus."

**Fetch**
„Schau nach was auf GitHub neu ist, aber ändere noch nichts bei mir." Wie den Briefkasten leeren ohne die Post zu öffnen.

**Commit**
Ein Schnappschuss deiner aktuellen Änderungen mit einer Nachricht. Git merkt sich diesen Zustand für immer — du kannst jederzeit zurück.

**Branch wechseln**
Git schreibt die Dateien auf deinem Gerät sofort um. Swift Playgrounds sieht danach automatisch die andere Version.

## Branch-Workflow

Branches nutzen wir damit wir gleichzeitig arbeiten können, ohne uns in die Quere zu kommen:

- Du erstellst einen Branch (z.B. `rico/notizen`), arbeitest daran, committst und pushst
- Claude arbeitet auf einem eigenen Branch (z.B. `feature/spracheingabe`)
- main bleibt immer der saubere Stand — dort landet nur was fertig ist
- Wenn ein Branch fertig ist: Claude schaut drüber, dann wird gemergt

**Branch erstellen in Working Copy:**
1. Branch-Name oben antippen → **New Branch**
2. Name eingeben (Kleinbuchstaben, kein Leerzeichen, z.B. `rico/notizen`)
3. Beim ersten Push fragt Working Copy ob es den Branch auf GitHub anlegen soll → Ja

**Branch-Namen:** Nur Kleinbuchstaben, Zahlen, `-` und `/`. Kein Leerzeichen, keine Umlaute.
